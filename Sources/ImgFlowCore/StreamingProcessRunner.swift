import Foundation

/// Shared, thread-safe streaming subprocess runner with proper UTF-8 line buffering,
/// EOF draining, Task cancellation bridging, SIGKILL escalation, and synchronous app-quit cleanup.
public final class ProcessRegistry: @unchecked Sendable {
    public static let shared = ProcessRegistry()
    private let lock = NSLock()
    private var processes: [UUID: Process] = [:]

    private init() {}

    func register(_ proc: Process) -> UUID {
        let id = UUID()
        lock.lock()
        processes[id] = proc
        lock.unlock()
        return id
    }

    func unregister(_ id: UUID) {
        lock.lock()
        processes.removeValue(forKey: id)
        lock.unlock()
    }

    func terminate(id: UUID) {
        lock.lock()
        let proc = processes[id]
        lock.unlock()
        Self.terminateWithEscalation(proc)
    }

    /// Synchronously terminates every active ImgFlow Studio child process (called on app quit).
    public func terminateAllNow() {
        lock.lock()
        let active = Array(processes.values)
        processes.removeAll()
        lock.unlock()
        for proc in active where proc.isRunning {
            proc.terminate()
        }
        // Brief grace period before SIGKILL so GPU/Python processes never outlive the app.
        let deadline = Date().addingTimeInterval(0.35)
        while Date() < deadline && active.contains(where: \.isRunning) {
            Thread.sleep(forTimeInterval: 0.03)
        }
        for proc in active where proc.isRunning {
            kill(proc.processIdentifier, SIGKILL)
        }
    }

    static func terminateWithEscalation(_ proc: Process?) {
        guard let proc, proc.isRunning else { return }
        proc.terminate()
        let pid = proc.processIdentifier
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2.0) {
            if proc.isRunning {
                kill(pid, SIGKILL)
            }
        }
    }
}

enum StreamingProcessError: Error, Sendable {
    case cancelled
    case exited(Int32, String)
}

/// Shared subprocess streaming & uv/python discovery utilities for both `EngineRunner` and `VideoRunner`.
enum StreamingProcessRunner {
    static func makeEnvironment(cacheRoot: URL, hfToken: String?) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["HF_HOME"] = cacheRoot.path
        env["PYTHONUNBUFFERED"] = "1"
        if let token = hfToken?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            env["HF_TOKEN"] = token
        }
        return env
    }

    /// Resolves the actual Python executable behind a `uv tool` install, handling `#!/bin/sh` polyglot trampolines
    /// that `uv` emits whenever the install path contains spaces (such as `~/Library/Application Support/ImgFlow Studio`).
    static func resolveToolPython(
        managedRoot: URL,
        toolName: String,
        binDir: URL?,
        scriptName: String
    ) -> URL? {
        let fm = FileManager.default
        let managedPy = managedRoot.appendingPathComponent("tools/\(toolName)/bin/python")
        if fm.isExecutableFile(atPath: managedPy.path) {
            return managedPy
        }
        if let binDir {
            let scriptURL = binDir.appendingPathComponent(scriptName)
            if let py = parsePythonFromWrapperScript(at: scriptURL), fm.isExecutableFile(atPath: py.path) {
                return py
            }
        }
        let localPy = fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/uv/tools/\(toolName)/bin/python")
        if fm.isExecutableFile(atPath: localPy.path) {
            return localPy
        }
        return nil
    }

    /// Parses either a direct `#!/path/to/python3` shebang OR a `uv` space-safe `#!/bin/sh` + `'''exec' '/path/to/python'` trampoline.
    static func parsePythonFromWrapperScript(at url: URL) -> URL? {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let lines = content.split(separator: "\n", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
        guard let first = lines.first, first.hasPrefix("#!") else { return nil }
        let shebangPath = String(first.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        let firstURL = URL(fileURLWithPath: shebangPath)
        if firstURL.lastPathComponent.lowercased().hasPrefix("python") {
            return firstURL
        }
        // Space-safe uv trampoline: line 2 looks like `'''exec' '/Users/.../bin/python' "$0" "$@"`
        for line in lines.dropFirst() {
            if let range = line.range(of: #"exec'\s+'([^']+)'"#, options: .regularExpression) {
                let matched = String(line[range])
                if let firstQuote = matched.range(of: " '"), let lastQuote = matched.lastIndex(of: "'"), firstQuote.upperBound < lastQuote {
                    let extracted = String(matched[firstQuote.upperBound..<lastQuote])
                    let candidate = URL(fileURLWithPath: extracted)
                    if candidate.lastPathComponent.lowercased().hasPrefix("python") {
                        return candidate
                    }
                }
            }
        }
        return nil
    }

    static func uvToolEnvironment(root: URL) throws -> (binDir: URL, env: [String: String]) {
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
        return (binDir, env)
    }

    /// Runs a subprocess with raw-byte line buffering, EOF drain on termination, and structured cancellation.
    static func run(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        stepwiseDir: URL? = nil,
        onStepImage: (@Sendable (URL) -> Void)? = nil,
        onLine: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (Double) -> Void,
        onRegisterProcess: (@Sendable (UUID) -> Void)? = nil
    ) async throws {
        if Task.isCancelled { throw StreamingProcessError.cancelled }

        let proc = Process()
        proc.executableURL = executable
        proc.arguments = arguments
        proc.environment = environment

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        let regID = ProcessRegistry.shared.register(proc)
        onRegisterProcess?(regID)

        final class StreamBuffer: @unchecked Sendable {
            private let lock = NSLock()
            private var pending = Data()
            private var lastLines: [String] = []
            private var cancelled = false

            func markCancelled() {
                lock.lock(); cancelled = true; lock.unlock()
            }
            var wasCancelled: Bool {
                lock.lock(); defer { lock.unlock() }; return cancelled
            }

            func consume(_ chunk: Data, flushRemainder: Bool = false) -> [String] {
                lock.lock()
                defer { lock.unlock() }
                if !chunk.isEmpty { pending.append(chunk) }
                var emitted: [String] = []
                while let sepIdx = pending.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
                    let slice = pending.prefix(upTo: sepIdx)
                    pending.removeSubrange(...sepIdx)
                    let text = String(decoding: slice, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                    if !text.isEmpty {
                        emitted.append(text)
                        record(text)
                    }
                }
                if flushRemainder && !pending.isEmpty {
                    let text = String(decoding: pending, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                    pending.removeAll()
                    if !text.isEmpty {
                        emitted.append(text)
                        record(text)
                    }
                }
                return emitted
            }

            private func record(_ line: String) {
                lastLines.append(line)
                if lastLines.count > 16 { lastLines.removeFirst() }
            }

            func tailSummary() -> String {
                lock.lock()
                defer { lock.unlock() }
                return lastLines.suffix(4).joined(separator: " | ")
            }
        }

        let buffer = StreamBuffer()

        @Sendable func dispatchLines(_ lines: [String]) {
            for line in lines {
                onLine(line)
                if let p = StepProgressParser.parseProgress(from: line) {
                    onProgress(p)
                }
            }
        }

        var stepWatcher: Task<Void, Never>?
        if let stepDir = stepwiseDir, let onStepImage {
            stepWatcher = Task.detached(priority: .utility) {
                var lastPath = ""
                let fm = FileManager.default
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(350))
                    guard !Task.isCancelled else { break }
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
        defer {
            stepWatcher?.cancel()
            ProcessRegistry.shared.unregister(regID)
        }

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                // Stop EOF spin immediately once the write end closes.
                handle.readabilityHandler = nil
                return
            }
            dispatchLines(buffer.consume(data))
        }

        let exitCode: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                proc.terminationHandler = { finished in
                    let reader = pipe.fileHandleForReading
                    reader.readabilityHandler = nil
                    let remainder = reader.readDataToEndOfFile()
                    dispatchLines(buffer.consume(remainder, flushRemainder: true))
                    cont.resume(returning: finished.terminationStatus)
                }
                do {
                    try proc.run()
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    cont.resume(throwing: error)
                }
            }
        } onCancel: {
            buffer.markCancelled()
            ProcessRegistry.shared.terminate(id: regID)
        }

        if buffer.wasCancelled || Task.isCancelled {
            throw StreamingProcessError.cancelled
        }
        if exitCode != 0 {
            throw StreamingProcessError.exited(exitCode, buffer.tailSummary())
        }
    }
}
