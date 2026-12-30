import Foundation

public enum EngineLocation: Equatable, Sendable {
    case managed(URL)
    case userLocal(URL)
    case missing

    public var binDirectory: URL? {
        switch self {
        case .managed(let u), .userLocal(let u): return u
        case .missing: return nil
        }
    }

    public var isReady: Bool { binDirectory != nil }

    public var displayLabel: String {
        switch self {
        case .managed: return "Bundled MLX Engine (Ready)"
        case .userLocal: return "Local mflux Engine (Ready)"
        case .missing: return "MLX Engine Not Installed"
        }
    }
}

public enum EngineError: LocalizedError, Sendable {
    case engineMissing
    case uvMissing
    case executableMissing(String)
    case cancelled
    case processFailed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .engineMissing: return "MLX engine is not installed yet. Click 'Install MLX Engine' in Queue & Models."
        case .uvMissing: return "Bundled uv runtime was not found inside the application bundle."
        case .executableMissing(let name): return "Required mflux executable missing: \(name). Update the MLX Engine in Queue & Models."
        case .cancelled: return "Cancelled by user."
        case .processFailed(let code, let detail): return "Engine exited with code \(code): \(detail)"
        }
    }
}

public struct StepProgressParser: Sendable {
    /// Parses tqdm step lines like `50%|█████| 8/16 [00:56<00:56, 7.1s/it]` or HF download lines.
    public static func parseProgress(from line: String) -> Double? {
        if let range = line.range(of: #"\b(\d+)\s*/\s*(\d+)\s*\["#, options: .regularExpression) {
            let token = String(line[range]).replacingOccurrences(of: "[", with: "")
            let parts = token.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, let cur = Double(parts[0]), let total = Double(parts[1]), total > 0 {
                return min(1.0, max(0.0, cur / total))
            }
        }
        if let range = line.range(of: #"(\d{1,3})%\|"#, options: .regularExpression) {
            let digits = String(line[range]).filter(\.isNumber)
            if let pct = Double(digits) {
                return min(1.0, max(0.0, pct / 100.0))
            }
        }
        return nil
    }
}

public actor EngineRunner {
    private var activeProcessIDs: Set<UUID> = []

    public init() {}

    public static func managedEngineRoot() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ImgFlow Studio/engine", isDirectory: true)
    }

    public static func locateEngine() -> EngineLocation {
        let fm = FileManager.default
        let managedBin = managedEngineRoot().appendingPathComponent("bin", isDirectory: true)
        if fm.isExecutableFile(atPath: managedBin.appendingPathComponent("mflux-generate-flux3").path) {
            return .managed(managedBin)
        }
        let userLocalBin = fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin", isDirectory: true)
        if fm.isExecutableFile(atPath: userLocalBin.appendingPathComponent("mflux-generate-flux3").path) {
            return .userLocal(userLocalBin)
        }
        return .missing
    }

    /// Resolves the actual Python interpreter behind the installed `mflux` tool (handles `uv`'s `#!/bin/sh` trampoline in paths with spaces).
    public static func locatePythonExecutable() -> URL? {
        StreamingProcessRunner.resolveToolPython(
            managedRoot: managedEngineRoot(),
            toolName: "mflux",
            binDir: locateEngine().binDirectory,
            scriptName: "mflux-generate-flux3"
        )
    }

    public static func bundledUVExecutable() -> URL? {
        let fm = FileManager.default
        if let res = Bundle.main.resourceURL {
            let bundled = res.appendingPathComponent("bin/uv")
            if fm.isExecutableFile(atPath: bundled.path) {
                return bundled
            }
        }
        for fallback in ["/opt/homebrew/bin/uv", "/usr/local/bin/uv", "\(fm.homeDirectoryForCurrentUser.path)/.local/bin/uv"] {
            if fm.isExecutableFile(atPath: fallback) {
                return URL(fileURLWithPath: fallback)
            }
        }
        return nil
    }

    /// Generates a safe Python script using `sys.argv[1]` (no string interpolation injection) to download exact pre-quantized weights into `HF_HOME`.
    public static func buildModelDownloadScript(modelKey: String, quantize: QuantizationLevel) -> String {
        let qArg = quantize == .bf16 ? "None" : quantize.rawValue
        let resolutionBlock: String
        switch modelKey {
        case "seedvr2-7b":
            resolutionBlock = """
            repo = cfg.model_name
            patterns = ["ema_vae_fp16.safetensors", "seedvr2_ema_7b_fp16.safetensors"]
            """
        case "seedvr2-3b":
            resolutionBlock = """
            repo = cfg.model_name
            patterns = ["ema_vae_fp16.safetensors", "seedvr2_ema_3b_fp16.safetensors"]
            """
        default:
            resolutionBlock = """
            repo = PrequantizedResolution.weights_root(cfg, model_path=None, quantize=\(qArg))
            patterns = None
            """
        }
        return """
        import sys
        from huggingface_hub import snapshot_download
        from mflux.models.common.config.model_config import ModelConfig
        from mflux.models.common.resolution.prequantized_resolution import PrequantizedResolution

        model_key = sys.argv[1]
        cfg = ModelConfig.from_name(model_key)
        \(resolutionBlock)

        print(f"Downloading {model_key} from {repo}...", flush=True)
        path = snapshot_download(repo_id=repo, allow_patterns=patterns)
        print(f"Downloaded cleanly to {path}", flush=True)
        """
    }

    public func downloadModel(
        modelKey: String,
        quantize: QuantizationLevel,
        cacheRoot: URL,
        hfToken: String?,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let py = Self.locatePythonExecutable() else {
            throw EngineError.engineMissing
        }
        try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        let script = Self.buildModelDownloadScript(modelKey: modelKey, quantize: quantize)
        try await runManaged(
            executable: py,
            arguments: ["-u", "-c", script, modelKey],
            environment: StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken),
            onLine: onLine,
            onProgress: onProgress
        )
    }

    public func verifyEngineHealth() async throws {
        guard let py = Self.locatePythonExecutable() else {
            throw EngineError.engineMissing
        }
        try await runManaged(
            executable: py,
            arguments: ["-c", "import mlx.core as mx; import mflux; print('MLX OK:', mx.default_device())"],
            environment: ProcessInfo.processInfo.environment,
            onLine: { _ in },
            onProgress: { _ in }
        )
    }

    /// Checks whether another `mflux` process outside this app is actively using the Apple Silicon GPU.
    public static func detectExternalMFluxProcess() -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-fl", "mflux-generate|mflux-upscale"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let out = String(decoding: data, as: UTF8.self)
        return out.split(separator: "\n").map(String.init).first { !$0.isEmpty }
    }

    public func cancelCurrent() {
        for id in activeProcessIDs {
            ProcessRegistry.shared.terminate(id: id)
        }
    }

    public func installOrUpdateEngine(
        onLog: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        guard let uv = Self.bundledUVExecutable() else {
            throw EngineError.uvMissing
        }
        let root = Self.managedEngineRoot()
        let (binDir, env) = try StreamingProcessRunner.uvToolEnvironment(root: root)
        onLog("Installing self-contained Python 3.12 + MLX + mflux runtime into \(root.path)...")
        try await runManaged(
            executable: uv,
            arguments: ["tool", "install", "--upgrade", "--python", "3.12", "mflux"],
            environment: env,
            onLine: onLog,
            onProgress: { _ in }
        )
        return binDir
    }

    /// Builds exact capability-filtered arguments for `mflux-generate-*`.
    public nonisolated func buildGenerateArguments(
        request: GenerationRequest,
        width: Int,
        height: Int,
        seeds: [Int],
        outputTemplate: String,
        stepwiseDir: URL? = nil
    ) -> [String] {
        var args = [
            "--model", request.model.rawValue,
            "--quantize", request.quantize.rawValue,
            "--width", String(width),
            "--height", String(height),
            "--steps", String(request.steps),
            "--seed",
        ] + seeds.map(String.init) + [
            "--prompt", request.prompt,
            "--output", outputTemplate,
        ]

        let neg = request.negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if request.model.supportsNegativePrompt, !neg.isEmpty {
            args += ["--negative-prompt", neg]
        }
        if request.model.supportsGuidance {
            args += ["--guidance", String(format: "%.2f", request.guidance)]
        }
        if request.model.supportsLoRA {
            for lora in request.loras where lora.isEnabled {
                let cleanPath = lora.path.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanPath.isEmpty {
                    args += ["--lora", cleanPath, String(format: "%.2f", lora.scale)]
                }
            }
        }
        if request.model.supportsImg2Img, let initImg = request.initImage {
            args += ["--image-path", initImg.path, "--image-strength", String(format: "%.2f", request.initImageStrength)]
        }
        if request.lowRAM {
            args.append("--low-ram")
            if request.model.supportsVAETiling {
                args.append("--vae-tiling")
            }
        }
        if let stepDir = stepwiseDir {
            args += ["--stepwise-image-output-dir", stepDir.path]
        }
        return args
    }

    /// Builds exact capability-filtered arguments for `mflux-generate-*-edit`.
    public nonisolated func buildEditArguments(
        request: EditRequest,
        width: Int,
        height: Int,
        seed: Int,
        outputPath: URL,
        stepwiseDir: URL? = nil
    ) -> [String] {
        var args = [
            "--model", request.model.rawValue,
            "--quantize", request.quantize.rawValue,
            "--width", String(width),
            "--height", String(height),
            "--steps", String(request.steps),
            "--seed", String(seed),
            "--image-paths",
        ] + request.referenceImages.map(\.path) + [
            "--prompt", request.prompt,
            "--output", outputPath.path,
        ]

        if request.model.supportsEditGuidance {
            args += ["--guidance", String(format: "%.2f", request.guidance)]
        }
        if request.model.supportsLoRA {
            for lora in request.loras where lora.isEnabled {
                let cleanPath = lora.path.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanPath.isEmpty {
                    args += ["--lora", cleanPath, String(format: "%.2f", lora.scale)]
                }
            }
        }
        if request.lowRAM {
            args.append("--low-ram")
        }
        if let stepDir = stepwiseDir {
            args += ["--stepwise-image-output-dir", stepDir.path]
        }
        return args
    }

    /// Builds exact capability-verified arguments for `mflux-generate-fibo2-edit` or `mflux-generate-fill`.
    public nonisolated func buildInpaintArguments(
        request: InpaintRequest,
        width: Int,
        height: Int,
        seed: Int,
        outputPath: URL
    ) -> [String] {
        var args = [
            "--model", request.model.rawValue,
            "--quantize", request.quantize.rawValue,
            "--width", String(width),
            "--height", String(height),
            "--steps", String(request.steps),
            "--guidance", String(format: "%.2f", request.guidance),
            "--seed", String(seed),
            "--prompt", request.prompt,
            "--output", outputPath.path,
        ]
        switch request.model {
        case .fibo2EditTurbo:
            args += ["--image-paths", request.sourceImage.path, "--mask-path", request.maskImage.path]
        case .fluxDevFill:
            args += ["--image-path", request.sourceImage.path, "--masked-image-path", request.maskImage.path]
        }
        if request.lowRAM {
            args.append("--low-ram")
            if request.model == .fluxDevFill {
                args.append("--vae-tiling")
            }
        }
        return args
    }

    public func runInpaint(
        model: InpaintModel,
        arguments: [String],
        cacheRoot: URL,
        hfToken: String?,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let exe = try resolveExecutable(named: model.executableName)
        try await runManaged(
            executable: exe,
            arguments: arguments,
            environment: StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken),
            onLine: onLine,
            onProgress: onProgress
        )
    }

    public func runGenerate(
        model: GenerationModel,
        arguments: [String],
        cacheRoot: URL,
        hfToken: String?,
        stepwiseDir: URL? = nil,
        onStepImage: (@Sendable (URL) -> Void)? = nil,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let exe = try resolveExecutable(named: model.generateExecutable)
        try await runManaged(
            executable: exe,
            arguments: arguments,
            environment: StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken),
            stepwiseDir: stepwiseDir,
            onStepImage: onStepImage,
            onLine: onLine,
            onProgress: onProgress
        )
    }

    public func runEdit(
        model: GenerationModel,
        arguments: [String],
        cacheRoot: URL,
        hfToken: String?,
        stepwiseDir: URL? = nil,
        onStepImage: (@Sendable (URL) -> Void)? = nil,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let editName = model.editExecutable else {
            throw EngineError.executableMissing("\(model.displayName) does not support reference editing")
        }
        let exe = try resolveExecutable(named: editName)
        try await runManaged(
            executable: exe,
            arguments: arguments,
            environment: StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken),
            stepwiseDir: stepwiseDir,
            onStepImage: onStepImage,
            onLine: onLine,
            onProgress: onProgress
        )
    }

    public func runSeedVR2Upscale(
        upscaler: UpscalerModel,
        quantize: QuantizationLevel,
        inputImage: URL,
        targetShortSide: Int,
        softness: Double,
        seed: Int,
        lowRAM: Bool = false,
        outputPath: URL,
        cacheRoot: URL,
        hfToken: String?,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let exe = try resolveExecutable(named: "mflux-upscale-seedvr2")
        var args = [
            "--model", upscaler.rawValue,
            "--quantize", quantize.rawValue,
            "--image-path", inputImage.path,
            "--resolution", String(targetShortSide),
            "--seed", String(seed),
            "--output", outputPath.path,
        ]
        if softness > 0.001 {
            args += ["--softness", String(format: "%.2f", softness)]
        }
        if lowRAM {
            args += ["--low-ram", "--vae-tiling"]
        }
        try await runManaged(
            executable: exe,
            arguments: args,
            environment: StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken),
            onLine: onLine,
            onProgress: onProgress
        )
    }

    private func resolveExecutable(named name: String) throws -> URL {
        guard let binDir = Self.locateEngine().binDirectory else {
            throw EngineError.engineMissing
        }
        let url = binDir.appendingPathComponent(name)
        guard FileManager.default.isExecutableFile(atPath: url.path) else {
            throw EngineError.executableMissing(name)
        }
        return url
    }

    private func runManaged(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        stepwiseDir: URL? = nil,
        onStepImage: (@Sendable (URL) -> Void)? = nil,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var trackedID: UUID?
        defer {
            if let id = trackedID { activeProcessIDs.remove(id) }
        }
        do {
            try await StreamingProcessRunner.run(
                executable: executable,
                arguments: arguments,
                environment: environment,
                stepwiseDir: stepwiseDir,
                onStepImage: onStepImage,
                onLine: onLine,
                onProgress: onProgress,
                onRegisterProcess: { id in
                    Task { await self.trackProcess(id) }
                }
            )
        } catch StreamingProcessError.cancelled {
            throw EngineError.cancelled
        } catch StreamingProcessError.exited(let code, let detail) {
            throw EngineError.processFailed(code, detail)
        }
        trackedID = nil
    }

    private func trackProcess(_ id: UUID) {
        activeProcessIDs.insert(id)
    }
}
