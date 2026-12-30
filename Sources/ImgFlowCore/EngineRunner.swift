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
    private var activeProcess: Process?
    private var isCancelRequested = false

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

    /// Locates the Python interpreter powering the installed `mflux` CLI by reading its shebang (works for both bundled managed installs and `~/.local/bin`).
    public static func locatePythonExecutable() -> URL? {
        let fm = FileManager.default
        guard let binDir = locateEngine().binDirectory else { return nil }
        let scriptURL = binDir.appendingPathComponent("mflux-generate-flux3")
        if let content = try? String(contentsOf: scriptURL, encoding: .utf8),
           let firstLine = content.split(separator: "\n", maxSplits: 1).first,
           firstLine.hasPrefix("#!") {
            let candidate = String(firstLine.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if fm.isExecutableFile(atPath: candidate) {
                return URL(fileURLWithPath: candidate)
            }
        }
        let managedPy = managedEngineRoot().appendingPathComponent("tools/mflux/bin/python")
        if fm.isExecutableFile(atPath: managedPy.path) { return managedPy }
        let localPy = fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/uv/tools/mflux/bin/python")
        if fm.isExecutableFile(atPath: localPy.path) { return localPy }
        return nil
    }

    /// Generates a self-contained Python script that uses mflux's own `PrequantizedResolution` to download the exact quantized weights into `HF_HOME`.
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
        from huggingface_hub import snapshot_download
        from mflux.models.common.config.model_config import ModelConfig
        from mflux.models.common.resolution.prequantized_resolution import PrequantizedResolution

        model_key = \(String(reflecting: modelKey))
        cfg = ModelConfig.from_name(model_key)
        \(resolutionBlock)

        print(f"Downloading {model_key} from {repo}...", flush=True)
        path = snapshot_download(repo_id=repo, allow_patterns=patterns)
        print(f"Downloaded cleanly to {path}", flush=True)
        """
    }

    /// Pre-downloads a model into `cacheRoot` using mflux's exact pre-quantized Hugging Face resolver.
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
        try await runStreamingProcess(
            executable: py,
            arguments: ["-u", "-c", script],
            environment: makeEnv(cacheRoot: cacheRoot, hfToken: hfToken),
            onLine: onLine,
            onProgress: onProgress
        )
    }

    /// Verifies that the installed MLX engine boots and imports Apple MLX cleanly (0 GPU load).
    public func verifyEngineHealth() async throws {
        guard let py = Self.locatePythonExecutable() else {
            throw EngineError.engineMissing
        }
        try await runStreamingProcess(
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
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let lines = out.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        return lines.first
    }

    public func cancelCurrent() {
        isCancelRequested = true
        if let p = activeProcess, p.isRunning {
            p.terminate()
        }
    }

    /// Installs or upgrades `mflux` into `~/Library/Application Support/ImgFlow Studio/engine` using the bundled `uv` binary.
    /// Zero Homebrew, zero Python, zero Terminal required on shared Macs.
    public func installOrUpdateEngine(
        onLog: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        guard let uv = Self.bundledUVExecutable() else {
            throw EngineError.uvMissing
        }
        let root = Self.managedEngineRoot()
        let binDir = root.appendingPathComponent("bin", isDirectory: true)
        let toolDir = root.appendingPathComponent("tools", isDirectory: true)
        let pythonDir = root.appendingPathComponent("python", isDirectory: true)
        let cacheDir = root.appendingPathComponent("uv-cache", isDirectory: true)
        let fm = FileManager.default
        for d in [root, binDir, toolDir, pythonDir, cacheDir] {
            try fm.createDirectory(at: d, withIntermediateDirectories: true)
        }

        var env = ProcessInfo.processInfo.environment
        env["UV_TOOL_BIN_DIR"] = binDir.path
        env["UV_TOOL_DIR"] = toolDir.path
        env["UV_PYTHON_INSTALL_DIR"] = pythonDir.path
        env["UV_CACHE_DIR"] = cacheDir.path

        onLog("Installing self-contained Python 3.12 + MLX + mflux runtime into \(root.path)...")
        try await runStreamingProcess(
            executable: uv,
            arguments: ["tool", "install", "--upgrade", "--python", "3.12", "mflux"],
            environment: env,
            onLine: { line in onLog(line) },
            onProgress: { _ in }
        )
        return binDir
    }

    /// Builds exact capability-filtered arguments for `mflux-generate-*`.
    /// Supports single-process multi-seed batching (`seeds.count > 1` with `outputTemplate` containing `{seed}`),
    /// modern `--lora path scale` stacking, img2img, `--low-ram`, and `--stepwise-image-output-dir`.
    public func buildGenerateArguments(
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
            for lora in request.loras where lora.isEnabled && !lora.path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                args += ["--lora", lora.path, String(format: "%.2f", lora.scale)]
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
    public func buildEditArguments(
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
            for lora in request.loras where lora.isEnabled && !lora.path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                args += ["--lora", lora.path, String(format: "%.2f", lora.scale)]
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
        try await runStreamingProcess(
            executable: exe,
            arguments: arguments,
            environment: makeEnv(cacheRoot: cacheRoot, hfToken: hfToken),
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
        try await runStreamingProcess(
            executable: exe,
            arguments: arguments,
            environment: makeEnv(cacheRoot: cacheRoot, hfToken: hfToken),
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
        try await runStreamingProcess(
            executable: exe,
            arguments: args,
            environment: makeEnv(cacheRoot: cacheRoot, hfToken: hfToken),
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

    private func makeEnv(cacheRoot: URL, hfToken: String?) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["HF_HOME"] = cacheRoot.path
        env["PYTHONUNBUFFERED"] = "1"
        if let token = hfToken, !token.isEmpty {
            env["HF_TOKEN"] = token
        }
        return env
    }

    private func runStreamingProcess(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        stepwiseDir: URL? = nil,
        onStepImage: (@Sendable (URL) -> Void)? = nil,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        isCancelRequested = false
        let proc = Process()
        proc.executableURL = executable
        proc.arguments = arguments
        proc.environment = environment

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        activeProcess = proc

        // Optional lightweight watcher for live step-by-step preview PNGs.
        var stepWatcher: Task<Void, Never>?
        if let stepDir = stepwiseDir, let onStepImage {
            stepWatcher = Task.detached(priority: .utility) {
                var lastPath: String = ""
                let fm = FileManager.default
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(350))
                    guard let files = try? fm.contentsOfDirectory(
                        at: stepDir,
                        includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                        options: [.skipsHiddenFiles]
                    ) else { continue }
                    let newest = files
                        .filter { $0.pathExtension.lowercased() == "png" && !$0.lastPathComponent.contains("composite") }
                        .compactMap { url -> (URL, Date, Int)? in
                            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                            guard let size = vals?.fileSize, size > 1024 else { return nil }
                            return (url, vals?.contentModificationDate ?? .distantPast, size)
                        }
                        .sorted { $0.1 > $1.1 }
                        .first
                    if let hit = newest, hit.0.path != lastPath {
                        lastPath = hit.0.path
                        onStepImage(hit.0)
                    }
                }
            }
        }
        defer { stepWatcher?.cancel() }

        final class LineAccumulator: @unchecked Sendable {
            private let lock = NSLock()
            var lastLines: [String] = []
            func append(_ line: String) {
                lock.lock()
                lastLines.append(line)
                if lastLines.count > 16 { lastLines.removeFirst() }
                lock.unlock()
            }
            func tailSummary() -> String {
                lock.lock()
                defer { lock.unlock() }
                return lastLines.suffix(4).joined(separator: " | ")
            }
        }
        let acc = LineAccumulator()

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            let rawLines = chunk.replacingOccurrences(of: "\r", with: "\n").split(separator: "\n", omittingEmptySubsequences: true)
            for sub in rawLines {
                let line = String(sub).trimmingCharacters(in: .whitespaces)
                guard !line.isEmpty else { continue }
                acc.append(line)
                onLine(line)
                if let p = StepProgressParser.parseProgress(from: line) {
                    onProgress(p)
                }
            }
        }

        let exitCode: Int32 = try await withCheckedThrowingContinuation { cont in
            proc.terminationHandler = { finished in
                pipe.fileHandleForReading.readabilityHandler = nil
                cont.resume(returning: finished.terminationStatus)
            }
            do {
                try proc.run()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                cont.resume(throwing: error)
            }
        }

        activeProcess = nil
        if isCancelRequested {
            throw EngineError.cancelled
        }
        if exitCode != 0 {
            throw EngineError.processFailed(exitCode, acc.tailSummary())
        }
    }
}
