import Foundation

public enum VideoEngineLocation: Equatable, Sendable {
    case managed(URL)
    case missing

    public var binDirectory: URL? {
        switch self {
        case .managed(let u): return u
        case .missing: return nil
        }
    }

    public var isReady: Bool { binDirectory != nil }

    public var displayLabel: String {
        switch self {
        case .managed: return "MLX Video Engine (Ready)"
        case .missing: return "MLX Video Engine Not Installed"
        }
    }
}

public enum VideoEngineError: LocalizedError, Sendable {
    case engineMissing
    case uvMissing
    case modelDirectoryResolutionFailed(String)
    case cancelled
    case processFailed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .engineMissing: return "MLX Video Engine is not installed yet. Click 'Install Video Engine' in Video Studio or Queue & Models."
        case .uvMissing: return "Bundled uv runtime was not found inside the application bundle."
        case .modelDirectoryResolutionFailed(let detail): return "Could not download or locate video model weights: \(detail)"
        case .cancelled: return "Video generation cancelled by user."
        case .processFailed(let code, let detail): return "Video engine exited with code \(code): \(detail)"
        }
    }
}

public actor VideoRunner {
    private var activeProcessIDs: Set<UUID> = []

    public static let packageSpec = "mlx-video @ https://github.com/Blaizzy/mlx-video/archive/refs/heads/main.tar.gz"

    public init() {}

    public static func managedVideoEngineRoot() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ImgFlow Studio/video-engine", isDirectory: true)
    }

    public static func locateVideoEngine() -> VideoEngineLocation {
        let fm = FileManager.default
        let binDir = managedVideoEngineRoot().appendingPathComponent("bin", isDirectory: true)
        if fm.isExecutableFile(atPath: binDir.appendingPathComponent("mlx_video.ltx_2.generate").path) &&
           fm.isExecutableFile(atPath: binDir.appendingPathComponent("mlx_video.wan_2.generate").path) {
            return .managed(binDir)
        }
        return .missing
    }

    public static func locateVideoPython() -> URL? {
        StreamingProcessRunner.resolveToolPython(
            managedRoot: managedVideoEngineRoot(),
            toolName: "mlx-video",
            binDir: locateVideoEngine().binDirectory,
            scriptName: "mlx_video.ltx_2.generate"
        )
    }

    public func cancelCurrent() {
        for id in activeProcessIDs {
            ProcessRegistry.shared.terminate(id: id)
        }
    }

    /// Installs `Blaizzy/mlx-video` via HTTPS tarball using the bundled `uv` binary (zero git, zero Homebrew, zero Ollama).
    public func installOrUpdateVideoEngine(
        onLog: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        guard let uv = EngineRunner.bundledUVExecutable() else {
            throw VideoEngineError.uvMissing
        }
        let root = Self.managedVideoEngineRoot()
        let (binDir, env) = try StreamingProcessRunner.uvToolEnvironment(root: root)

        onLog("Installing self-contained MLX Video Engine (LTX-2 + Wan 2.2) into \(root.path)...")
        try await runManaged(
            executable: uv,
            arguments: ["tool", "install", "--upgrade", "--python", "3.12", Self.packageSpec],
            environment: env,
            onLine: onLog,
            onProgress: { _ in }
        )
        return binDir
    }

    public func verifyVideoEngineHealth() async throws {
        guard let py = Self.locateVideoPython() else {
            throw VideoEngineError.engineMissing
        }
        try await runManaged(
            executable: py,
            arguments: ["-c", "import mlx.core as mx, mlx_video; print('MLX Video OK:', mx.default_device())"],
            environment: ProcessInfo.processInfo.environment,
            onLine: { _ in },
            onProgress: { _ in }
        )
    }

    /// Pre-downloads a video model repo into `cacheRoot` (`HF_HOME`) using `sys.argv[1]` (safe against any string chars) and returns its snapshot directory.
    public func downloadVideoModel(
        repoID: String,
        cacheRoot: URL,
        hfToken: String?,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard let py = Self.locateVideoPython() else {
            throw VideoEngineError.engineMissing
        }
        try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)

        let script = """
        import sys
        from huggingface_hub import snapshot_download
        repo = sys.argv[1]
        print(f"Syncing video weights from {repo}...", flush=True)
        path = snapshot_download(repo_id=repo, allow_patterns=["*.safetensors", "*.json", "*.model", "*.txt", "*.tiktoken"])
        print("RESOLVED_SNAPSHOT_DIR=" + path, flush=True)
        """

        final class SnapshotCapture: @unchecked Sendable {
            private let lock = NSLock()
            var path: String?
            func set(_ p: String) { lock.lock(); path = p; lock.unlock() }
            func get() -> String? { lock.lock(); defer { lock.unlock() }; return path }
        }
        let capture = SnapshotCapture()

        try await runManaged(
            executable: py,
            arguments: ["-u", "-c", script, repoID],
            environment: StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken),
            onLine: { line in
                if line.hasPrefix("RESOLVED_SNAPSHOT_DIR=") {
                    capture.set(String(line.dropFirst("RESOLVED_SNAPSHOT_DIR=".count)))
                }
                onLine(line)
            },
            onProgress: onProgress
        )

        guard let resolved = capture.get(), !resolved.isEmpty else {
            throw VideoEngineError.modelDirectoryResolutionFailed(repoID)
        }
        return URL(fileURLWithPath: resolved, isDirectory: true)
    }

    /// Builds exact verified CLI arguments for `mlx_video.ltx_2.generate`.
    public nonisolated func buildLTX2Arguments(request: VideoRequest, seed: Int, outputPath: URL) -> [String] {
        let (w, h) = request.model.alignedDimensions(width: request.width, height: request.height)
        let frames = request.model.alignedFrameCount(request.numFrames)
        let pipeline = request.model == .ltx2Distilled ? LTX2Pipeline.distilled : request.ltxPipeline
        let repo = (request.customModelRepo?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? request.model.defaultHuggingFaceRepo

        var args = [
            "--prompt", request.prompt,
            "--pipeline", pipeline.rawValue,
            "--model-repo", repo,
            "--width", String(w),
            "--height", String(h),
            "--num-frames", String(frames),
            "--fps", String(request.fps),
            "--seed", String(seed),
            "--tiling", request.tiling.rawValue,
            "--output-path", outputPath.path,
        ]

        if pipeline != .distilled {
            args += ["--steps", String(request.steps), "--cfg-scale", String(format: "%.2f", request.cfgScale)]
            let neg = request.negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !neg.isEmpty {
                args += ["--negative-prompt", neg]
            }
        }
        if request.enableAudio {
            args.append("--audio")
        }
        if request.enhancePrompt {
            args.append("--enhance-prompt")
        }
        if let img = request.startImage {
            args += ["--image", img.path, "--image-strength", String(format: "%.2f", request.startImageStrength)]
        }
        if let endImg = request.endImage {
            args += ["--end-image", endImg.path, "--end-image-strength", String(format: "%.2f", request.endImageStrength)]
        }
        if let lora = request.loraPath?.trimmingCharacters(in: .whitespacesAndNewlines), !lora.isEmpty {
            args += ["--lora-path", lora, "--lora-strength", String(format: "%.2f", request.loraStrength)]
        }
        return args
    }

    /// Builds exact verified CLI arguments for `mlx_video.wan_2.generate`.
    public nonisolated func buildWan2Arguments(request: VideoRequest, modelDir: URL, seed: Int, outputPath: URL) -> [String] {
        let (w, h) = request.model.alignedDimensions(width: request.width, height: request.height)
        let frames = request.model.alignedFrameCount(request.numFrames)

        var args = [
            "--model-dir", modelDir.path,
            "--prompt", request.prompt,
            "--width", String(w),
            "--height", String(h),
            "--num-frames", String(frames),
            "--steps", String(request.steps),
            "--guide-scale", String(format: "%.2f", request.cfgScale),
            "--scheduler", request.wanScheduler.rawValue,
            "--seed", String(seed),
            "--tiling", request.tiling.rawValue,
            "--output-path", outputPath.path,
        ]

        if let img = request.startImage {
            args += ["--image", img.path]
        }
        let neg = request.negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !neg.isEmpty {
            args += ["--negative-prompt", neg]
        }
        if request.trimFirstFrames > 0 {
            args += ["--trim-first-frames", String(request.trimFirstFrames)]
        }
        if let lora = request.loraPath?.trimmingCharacters(in: .whitespacesAndNewlines), !lora.isEmpty {
            args += ["--lora", lora, String(format: "%.2f", request.loraStrength)]
        }
        return args
    }

    public func runVideoGeneration(
        request: VideoRequest,
        seed: Int,
        outputPath: URL,
        cacheRoot: URL,
        hfToken: String?,
        onStage: @escaping @Sendable (String) -> Void,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let binDir = Self.locateVideoEngine().binDirectory else {
            throw VideoEngineError.engineMissing
        }
        let env = StreamingProcessRunner.makeEnvironment(cacheRoot: cacheRoot, hfToken: hfToken)

        switch request.model.family {
        case .ltx2:
            let exe = binDir.appendingPathComponent("mlx_video.ltx_2.generate")
            let args = buildLTX2Arguments(request: request, seed: seed, outputPath: outputPath)
            onStage("\(request.model.shortName)\(request.enableAudio ? " + Audio" : "")")
            try await runManaged(
                executable: exe,
                arguments: args,
                environment: env,
                onLine: onLine,
                onProgress: onProgress
            )

        case .wan2:
            let repo = (request.customModelRepo?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                ?? request.model.defaultHuggingFaceRepo
            onStage("Resolving \(request.model.shortName) weights…")
            let modelDir: URL
            if FileManager.default.fileExists(atPath: repo) {
                modelDir = URL(fileURLWithPath: repo, isDirectory: true)
            } else {
                modelDir = try await downloadVideoModel(
                    repoID: repo,
                    cacheRoot: cacheRoot,
                    hfToken: hfToken,
                    onLine: onLine,
                    onProgress: { p in onProgress(p * 0.15) }
                )
            }

            if Task.isCancelled { throw VideoEngineError.cancelled }

            let exe = binDir.appendingPathComponent("mlx_video.wan_2.generate")
            let args = buildWan2Arguments(request: request, modelDir: modelDir, seed: seed, outputPath: outputPath)
            onStage("Generating \(request.model.shortName) video…")
            try await runManaged(
                executable: exe,
                arguments: args,
                environment: env,
                onLine: onLine,
                onProgress: { p in onProgress(0.15 + p * 0.85) }
            )
        }
    }

    private func runManaged(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        do {
            try await StreamingProcessRunner.run(
                executable: executable,
                arguments: arguments,
                environment: environment,
                onLine: onLine,
                onProgress: onProgress,
                onRegisterProcess: { id in
                    Task { await self.trackProcess(id) }
                }
            )
        } catch StreamingProcessError.cancelled {
            throw VideoEngineError.cancelled
        } catch StreamingProcessError.exited(let code, let detail) {
            throw VideoEngineError.processFailed(code, detail)
        }
    }

    private func trackProcess(_ id: UUID) {
        activeProcessIDs.insert(id)
    }
}
