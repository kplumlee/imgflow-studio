import Foundation
import SwiftUI
import AppKit
import ImgFlowCore

public enum StudioTab: String, CaseIterable, Identifiable, Sendable {
    case generate = "Generate"
    case edit = "Edit & Compose"
    case upscale = "Upscale (SeedVR2)"
    case wallpaper = "24H Wallpaper"
    case gallery = "Gallery"
    case queueAndModels = "Queue & Models"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .generate: return "sparkles"
        case .edit: return "wand.and.stars"
        case .upscale: return "arrow.up.left.and.arrow.down.right"
        case .wallpaper: return "sun.and.horizon"
        case .gallery: return "photo.on.rectangle.angled"
        case .queueAndModels: return "cpu"
        }
    }
}

@MainActor
@Observable
final class AppState {
    // Navigation
    var selectedTab: StudioTab = .generate

    // Engine & Models
    var engineLocation: EngineLocation = EngineRunner.locateEngine()
    var externalMFluxWarning: String? = nil
    var isInstallingEngine = false
    var engineInstallLog: [String] = []
    var cachedModels: [CachedModelStatus] = []
    var totalCacheSizeBytes: Int64 = 0

    // Paths & Settings (persisted)
    var cacheDirectory: URL {
        didSet { UserDefaults.standard.set(cacheDirectory.path, forKey: "cacheDirectory") }
    }
    var outputDirectory: URL {
        didSet { UserDefaults.standard.set(outputDirectory.path, forKey: "outputDirectory") }
    }
    var wallpaperDirectory: URL {
        didSet { UserDefaults.standard.set(wallpaperDirectory.path, forKey: "wallpaperDirectory") }
    }
    var stillsDirectory: URL {
        didSet { UserDefaults.standard.set(stillsDirectory.path, forKey: "stillsDirectory") }
    }
    var hfTokenInput: String = ""
    var hfTokenSaved = false

    // Shared Editor States (for cross-tab handoff like Gallery -> Edit / Upscale / Reuse Prompt)
    var genPrompt: String = ""
    var genNegativePrompt: String = ""
    var genModel: GenerationModel = .flux3Klein
    var genPreset: AspectPreset = .wide16x9
    var genCustomWidth: Int = 2048
    var genCustomHeight: Int = 1152
    var genQuantize: QuantizationLevel = .q8
    var genSteps: Int = 16
    var genGuidance: Double = 1.0
    var genSeedText: String = ""
    var genLockSeed: Bool = false
    var genBatchCount: Int = 1
    var genLoraPath: String = ""
    var genLoraScale: Double = 0.8
    var genUseSeedVR2: Bool = true
    var genUpscalerModel: UpscalerModel = .seedvr2_7b
    var genSeedVR2Res: Int = 1472
    var genSeedVR2Softness: Double = 0.0
    var genFormat: OutputImageFormat = .png
    var genJpegQuality: Double = 0.94
    var latestGeneratedURLs: [URL] = []

    // Edit tab state
    var editReferenceImages: [URL] = []
    var editPrompt: String = ""
    var editNegativePrompt: String = ""
    var editModel: GenerationModel = .flux3Klein
    var editPreset: AspectPreset = .wide16x9
    var editCustomWidth: Int = 2048
    var editCustomHeight: Int = 1152
    var editQuantize: QuantizationLevel = .q8
    var editSteps: Int = 16
    var editSeedText: String = ""
    var editUseSeedVR2: Bool = true
    var editUpscalerModel: UpscalerModel = .seedvr2_7b
    var editSeedVR2Res: Int = 1472
    var editSeedVR2Softness: Double = 0.0
    var editFormat: OutputImageFormat = .png
    var latestEditedURL: URL? = nil

    // Upscale tab state
    var upscaleInputURL: URL? = nil
    var upscaleModel: UpscalerModel = .seedvr2_7b
    var upscaleQuantize: QuantizationLevel = .q8
    var upscaleShortSide: Int = 1472
    var upscaleSoftness: Double = 0.0
    var upscaleExactFit: Bool = false
    var upscaleExactWidth: Int = 5120
    var upscaleExactHeight: Int = 1440
    var upscaleFormat: OutputImageFormat = .png
    var latestUpscaledURL: URL? = nil

    // Wallpaper tab state
    var wpSceneName: String = ""
    var wpBaseDescription: String = ""
    var wpStyleTemplate: WallpaperStyleTemplate = .naturalLandscape
    var wpModel: GenerationModel = .flux3Klein
    var wpQuantize: QuantizationLevel = .q8
    var wpSteps: Int = 16
    var wpTargetWidth: Int = 5120
    var wpTargetHeight: Int = 1440
    var wpPhaseCount: WallpaperPhaseCount = .four
    var wpDawnMood: String = WallpaperStyleTemplate.naturalLandscape.defaultDawn
    var wpSunsetMood: String = WallpaperStyleTemplate.naturalLandscape.defaultSunset
    var wpNightMood: String = WallpaperStyleTemplate.naturalLandscape.defaultNight
    var wpUseSeedVR2: Bool = true
    var wpUpscalerModel: UpscalerModel = .seedvr2_7b
    var wpSeedText: String = ""
    var wpApplyImmediately: Bool = false
    var wpSyncSystemSettings: Bool = true
    var latestWallpaperHEIC: URL? = nil
    var latestWallpaperStills: [URL] = []

    // Queue & Status
    var jobs: [StudioJob] = []
    var isProcessingQueue = false
    var statusBanner: String? = nil

    // Gallery
    var galleryItems: [GalleryItem] = []
    var isScanningGallery = false

    private let runner = EngineRunner()
    private let processor = ImageProcessor()
    private let modelStore = ModelStore()

    init() {
        let fm = FileManager.default
        let pics = fm.homeDirectoryForCurrentUser.appendingPathComponent("Pictures", isDirectory: true)

        if let savedCache = UserDefaults.standard.string(forKey: "cacheDirectory") {
            self.cacheDirectory = URL(fileURLWithPath: savedCache, isDirectory: true)
        } else {
            self.cacheDirectory = ModelStore.defaultCacheDirectory()
        }

        if let savedOut = UserDefaults.standard.string(forKey: "outputDirectory") {
            self.outputDirectory = URL(fileURLWithPath: savedOut, isDirectory: true)
        } else {
            self.outputDirectory = pics.appendingPathComponent("AI Generated", isDirectory: true)
        }

        if let savedWP = UserDefaults.standard.string(forKey: "wallpaperDirectory") {
            self.wallpaperDirectory = URL(fileURLWithPath: savedWP, isDirectory: true)
        } else {
            self.wallpaperDirectory = pics.appendingPathComponent("24H Wallpapers", isDirectory: true)
        }

        if let savedStills = UserDefaults.standard.string(forKey: "stillsDirectory") {
            self.stillsDirectory = URL(fileURLWithPath: savedStills, isDirectory: true)
        } else {
            self.stillsDirectory = pics.appendingPathComponent("24H Wallpapers Stills", isDirectory: true)
        }

        // Auto-detect main display pixel size for Wallpaper Studio
        let detected = DisplayResolutionHelper.mainDisplayPixelSize()
        self.wpTargetWidth = detected.width
        self.wpTargetHeight = detected.height

        if let token = modelStore.loadHFToken(), !token.isEmpty {
            self.hfTokenInput = token
            self.hfTokenSaved = true
        }

        refreshEnvironment()
        refreshGallery()
    }

    var activeJob: StudioJob? {
        jobs.first {
            if case .running = $0.status { return true }
            return false
        }
    }

    var queuedCount: Int {
        jobs.filter {
            if case .queued = $0.status { return true }
            if case .running = $0.status { return true }
            return false
        }.count
    }

    func refreshEnvironment() {
        engineLocation = EngineRunner.locateEngine()
        externalMFluxWarning = isProcessingQueue ? nil : EngineRunner.detectExternalMFluxProcess()
        let root = cacheDirectory
        let store = modelStore
        Task.detached(priority: .utility) {
            let models = store.scanInstalledModels(in: root)
            let bytes = store.totalCacheSize(in: root)
            await MainActor.run {
                self.cachedModels = models
                self.totalCacheSizeBytes = bytes
            }
        }
    }

    func saveHFToken() {
        do {
            try modelStore.saveHFToken(hfTokenInput)
            hfTokenSaved = !hfTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            showBanner(hfTokenSaved ? "Hugging Face token saved securely in Keychain." : "Hugging Face token cleared.")
        } catch {
            showBanner("Failed to save Keychain token: \(error.localizedDescription)")
        }
    }

    func installOrUpdateEngine() {
        guard !isInstallingEngine else { return }
        isInstallingEngine = true
        engineInstallLog = ["Starting self-contained MLX + mflux runtime setup..."]
        let runner = self.runner
        Task {
            do {
                let bin = try await runner.installOrUpdateEngine { line in
                    Task { @MainActor in
                        self.engineInstallLog.append(line)
                        if self.engineInstallLog.count > 200 {
                            self.engineInstallLog.removeFirst()
                        }
                    }
                }
                self.engineInstallLog.append("Installed cleanly at \(bin.path)")
                self.isInstallingEngine = false
                self.refreshEnvironment()
                self.showBanner("MLX Engine installed and ready.")
            } catch {
                self.engineInstallLog.append("ERROR: \(error.localizedDescription)")
                self.isInstallingEngine = false
                self.showBanner("Engine setup failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Enqueue Actions

    func enqueueGenerate() {
        let trimmed = genPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let req = GenerationRequest(
            prompt: trimmed,
            negativePrompt: genNegativePrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            model: genModel,
            preset: genPreset,
            customWidth: genCustomWidth,
            customHeight: genCustomHeight,
            quantize: genQuantize,
            steps: genSteps,
            guidance: genGuidance,
            seed: Int(genSeedText.trimmingCharacters(in: .whitespaces)),
            batchCount: genBatchCount,
            loraPath: genLoraPath.isEmpty ? nil : genLoraPath,
            loraScale: genLoraScale,
            useSeedVR2: genUseSeedVR2,
            upscalerModel: genUpscalerModel,
            seedVR2Resolution: genSeedVR2Res,
            seedVR2Softness: genSeedVR2Softness,
            outputFormat: genFormat,
            jpegQuality: genJpegQuality,
            outputDirectory: outputDirectory
        )
        enqueueJob(.generate(req))
    }

    func enqueueEdit() {
        let trimmed = editPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !editReferenceImages.isEmpty else { return }
        let req = EditRequest(
            referenceImages: Array(editReferenceImages.prefix(10)),
            prompt: trimmed,
            negativePrompt: editNegativePrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            model: editModel.supportsEdit ? editModel : .flux3Klein,
            preset: editPreset,
            customWidth: editCustomWidth,
            customHeight: editCustomHeight,
            quantize: editQuantize,
            steps: editSteps,
            seed: Int(editSeedText.trimmingCharacters(in: .whitespaces)),
            useSeedVR2: editUseSeedVR2,
            upscalerModel: editUpscalerModel,
            seedVR2Resolution: editSeedVR2Res,
            seedVR2Softness: editSeedVR2Softness,
            outputFormat: editFormat,
            outputDirectory: outputDirectory
        )
        enqueueJob(.edit(req))
    }

    func enqueueUpscale() {
        guard let input = upscaleInputURL else { return }
        let req = UpscaleRequest(
            inputImage: input,
            upscalerModel: upscaleModel,
            quantize: upscaleQuantize,
            targetShortSide: upscaleShortSide,
            softness: upscaleSoftness,
            exactWidth: upscaleExactFit ? upscaleExactWidth : nil,
            exactHeight: upscaleExactFit ? upscaleExactHeight : nil,
            seed: nil,
            outputFormat: upscaleFormat,
            outputDirectory: outputDirectory
        )
        enqueueJob(.upscale(req))
    }

    func enqueueWallpaper() {
        let name = wpSceneName.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc = wpBaseDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !desc.isEmpty else { return }
        let req = WallpaperRequest(
            sceneName: name,
            baseDescription: desc,
            model: wpModel.supportsEdit ? wpModel : .flux3Klein,
            quantize: wpQuantize,
            steps: wpSteps,
            targetWidth: wpTargetWidth,
            targetHeight: wpTargetHeight,
            phaseCount: wpPhaseCount,
            dawnMood: wpDawnMood,
            sunsetMood: wpSunsetMood,
            nightMood: wpNightMood,
            useSeedVR2: wpUseSeedVR2,
            upscalerModel: wpUpscalerModel,
            seed: Int(wpSeedText.trimmingCharacters(in: .whitespaces)),
            wallpaperDirectory: wallpaperDirectory,
            stillsDirectory: stillsDirectory,
            applyImmediately: wpApplyImmediately,
            syncToSystemSettings: wpSyncSystemSettings
        )
        enqueueJob(.wallpaper(req))
    }

    private func enqueueJob(_ kind: StudioJobKind) {
        let job = StudioJob(kind: kind)
        jobs.insert(job, at: 0)
        processQueueIfNeeded()
    }

    func cancelActiveJob() {
        let runner = self.runner
        Task { await runner.cancelCurrent() }
    }

    func removeQueuedJob(id: UUID) {
        jobs.removeAll { $0.id == id && $0.status == .queued }
    }

    func clearFinishedJobs() {
        jobs.removeAll { $0.status.isTerminal }
    }

    // MARK: - Cross-Tab Workflows

    func sendToEdit(_ url: URL) {
        if !editReferenceImages.contains(url) {
            editReferenceImages.append(url)
        }
        selectedTab = .edit
    }

    func sendToUpscale(_ url: URL) {
        upscaleInputURL = url
        latestUpscaledURL = nil
        selectedTab = .upscale
    }

    func reuseMetadata(from item: GalleryItem) {
        if let p = item.embeddedPrompt, !p.isEmpty {
            genPrompt = p
        }
        if let s = item.embeddedSeed {
            genSeedText = String(s)
            genLockSeed = true
        }
        selectedTab = .generate
        showBanner("Loaded prompt & seed into Generate.")
    }

    func applyDesktop(_ url: URL) {
        let proc = processor
        Task.detached(priority: .userInitiated) {
            do {
                try proc.applyDesktopWallpaper(url: url)
                await MainActor.run {
                    self.showBanner("Applied \(url.lastPathComponent) to desktop.")
                }
            } catch {
                await MainActor.run {
                    self.showBanner("Failed to apply wallpaper: \(error.localizedDescription)")
                }
            }
        }
    }

    func syncSystemWallpapers(reopen: Bool = false) {
        let proc = processor
        let dir = wallpaperDirectory
        Task.detached(priority: .userInitiated) {
            do {
                let res = try proc.syncWallpapersToSystemSettings(wallpaperDir: dir, reopenSettings: reopen)
                await MainActor.run {
                    self.showBanner("Synced \(res.total) wallpapers into System Settings (\(res.added) newly added).")
                }
            } catch {
                await MainActor.run {
                    self.showBanner("Sync error: \(error.localizedDescription)")
                }
            }
        }
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func copyImageToClipboard(_ url: URL) {
        if let img = NSImage(contentsOf: url) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([img])
            showBanner("Copied image to clipboard.")
        }
    }

    func showBanner(_ message: String) {
        statusBanner = message
        Task {
            try? await Task.sleep(for: .seconds(5))
            if self.statusBanner == message {
                self.statusBanner = nil
            }
        }
    }

    // MARK: - Gallery Scanner

    func refreshGallery() {
        guard !isScanningGallery else { return }
        isScanningGallery = true
        let outDir = outputDirectory
        let wpDir = wallpaperDirectory
        let proc = processor

        Task.detached(priority: .utility) {
            var collected: [GalleryItem] = []
            let fm = FileManager.default
            let exts: Set<String> = ["png", "jpg", "jpeg", "heic"]

            func scan(_ dir: URL, category: GalleryCategory) {
                guard let files = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) else { return }
                for f in files where exts.contains(f.pathExtension.lowercased()) {
                    guard let vals = try? f.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]),
                          vals.isRegularFile == true else { continue }
                    let info = proc.inspectImage(at: f)
                    collected.append(GalleryItem(
                        url: f,
                        title: f.deletingPathExtension().lastPathComponent,
                        category: category,
                        modifiedAt: vals.contentModificationDate ?? .distantPast,
                        fileSizeBytes: Int64(vals.fileSize ?? 0),
                        pixelWidth: info.width,
                        pixelHeight: info.height,
                        frameCount: info.frameCount,
                        isDynamicHEIC: info.isDynamicHEIC,
                        embeddedPrompt: info.metadata.prompt,
                        embeddedSeed: info.metadata.seed,
                        embeddedModel: info.metadata.model
                    ))
                }
            }

            scan(outDir, category: .generated)
            scan(wpDir, category: .wallpapers)
            collected.sort { $0.modifiedAt > $1.modifiedAt }

            await MainActor.run {
                self.galleryItems = collected
                self.isScanningGallery = false
            }
        }
    }

    // MARK: - Serial GPU Queue Executor

    private func processQueueIfNeeded() {
        guard !isProcessingQueue else { return }
        guard let nextIdx = jobs.lastIndex(where: { $0.status == .queued }) else { return }
        isProcessingQueue = true
        let jobID = jobs[nextIdx].id
        let kind = jobs[nextIdx].kind
        let cacheRoot = cacheDirectory
        let hfToken = hfTokenInput.isEmpty ? nil : hfTokenInput

        Task {
            await executeJob(id: jobID, kind: kind, cacheRoot: cacheRoot, hfToken: hfToken)
            self.isProcessingQueue = false
            self.refreshGallery()
            self.refreshEnvironment()
            self.processQueueIfNeeded()
        }
    }

    private func updateJob(id: UUID, stage: String, progress: Double) {
        if let idx = jobs.firstIndex(where: { $0.id == id }) {
            jobs[idx].status = .running(stage: stage, progress: progress)
        }
    }

    private func appendJobLog(id: UUID, line: String) {
        if let idx = jobs.firstIndex(where: { $0.id == id }) {
            jobs[idx].logTail.append(line)
            if jobs[idx].logTail.count > 80 {
                jobs[idx].logTail.removeFirst()
            }
        }
    }

    private func executeJob(id: UUID, kind: StudioJobKind, cacheRoot: URL, hfToken: String?) async {
        do {
            let outputs: [URL]
            switch kind {
            case .generate(let req):
                outputs = try await runGenerateJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                latestGeneratedURLs = outputs
            case .edit(let req):
                outputs = try await runEditJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                latestEditedURL = outputs.first
            case .upscale(let req):
                outputs = try await runUpscaleJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                latestUpscaledURL = outputs.first
            case .wallpaper(let req):
                let (heic, stills) = try await runWallpaperJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                outputs = [heic]
                latestWallpaperHEIC = heic
                latestWallpaperStills = stills
            }
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .completed(outputs)
            }
            showBanner("Completed: \(kind.title)")
        } catch EngineError.cancelled {
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .cancelled
            }
            showBanner("Cancelled: \(kind.title)")
        } catch {
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .failed(error.localizedDescription)
            }
            showBanner("Failed: \(error.localizedDescription)")
        }
    }

    private func runGenerateJob(id: UUID, req: GenerationRequest, cacheRoot: URL, hfToken: String?) async throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_gen_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let (baseW, baseH) = req.preset == .custom
            ? AspectPreset.alignedBaseSize(targetWidth: req.customWidth, targetHeight: req.customHeight)
            : req.preset.baseGenerationSize
        let (finalW, finalH) = req.preset == .custom
            ? (req.customWidth, req.customHeight)
            : req.preset.targetUpscaledSize

        let baseSeed = req.seed ?? Int.random(in: 1000...999_999)
        let slug = slugify(req.prompt)
        var outputs: [URL] = []

        for b in 0..<max(1, req.batchCount) {
            let curSeed = baseSeed + b
            let rawURL = tempDir.appendingPathComponent("raw_\(b).png")
            let args = await runner.buildGenerateArguments(request: req, width: baseW, height: baseH, seed: curSeed, outputPath: rawURL)
            let batchLabel = req.batchCount > 1 ? " (\(b + 1)/\(req.batchCount))" : ""
            updateJob(id: id, stage: "\(req.model.shortName)\(batchLabel)", progress: 0.02)

            try await runner.runGenerate(
                model: req.model,
                arguments: args,
                cacheRoot: cacheRoot,
                hfToken: hfToken,
                onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                onProgress: { p in
                    let totalFrac = req.useSeedVR2 ? (p * 0.72) : p
                    let combined = (Double(b) + totalFrac) / Double(max(1, req.batchCount))
                    Task { @MainActor in self.updateJob(id: id, stage: "\(req.model.shortName)\(batchLabel)", progress: combined) }
                }
            )

            let finalURL = req.outputDirectory.appendingPathComponent("\(slug)_\(curSeed).\(req.outputFormat.rawValue)")
            if req.useSeedVR2 {
                let upURL = tempDir.appendingPathComponent("up_\(b).png")
                let baseStage = "SeedVR2\(batchLabel)"
                updateJob(id: id, stage: baseStage, progress: (Double(b) + 0.75) / Double(max(1, req.batchCount)))
                try await runner.runSeedVR2Upscale(
                    upscaler: req.upscalerModel,
                    quantize: req.quantize,
                    inputImage: rawURL,
                    targetShortSide: req.seedVR2Resolution,
                    softness: req.seedVR2Softness,
                    seed: curSeed,
                    outputPath: upURL,
                    cacheRoot: cacheRoot,
                    hfToken: hfToken,
                    onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                    onProgress: { p in
                        let combined = (Double(b) + 0.72 + p * 0.25) / Double(max(1, req.batchCount))
                        Task { @MainActor in self.updateJob(id: id, stage: baseStage, progress: combined) }
                    }
                )
                try processor.resizeAndExport(
                    source: upURL,
                    destination: finalURL,
                    targetWidth: finalW,
                    targetHeight: finalH,
                    format: req.outputFormat,
                    quality: req.jpegQuality,
                    preserveMetadataFrom: rawURL
                )
            } else {
                try processor.convertImage(source: rawURL, destination: finalURL, format: req.outputFormat, quality: req.jpegQuality)
            }
            outputs.append(finalURL)
        }
        return outputs
    }

    private func runEditJob(id: UUID, req: EditRequest, cacheRoot: URL, hfToken: String?) async throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_edit_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let (baseW, baseH) = req.preset == .custom
            ? AspectPreset.alignedBaseSize(targetWidth: req.customWidth, targetHeight: req.customHeight)
            : req.preset.baseGenerationSize
        let (finalW, finalH) = req.preset == .custom
            ? (req.customWidth, req.customHeight)
            : req.preset.targetUpscaledSize

        let seed = req.seed ?? Int.random(in: 1000...999_999)
        let rawURL = tempDir.appendingPathComponent("edited.png")
        var args = [
            "--model", req.model.rawValue,
            "--quantize", String(req.quantize.rawValue),
            "--width", String(baseW),
            "--height", String(baseH),
            "--steps", String(req.steps),
            "--seed", String(seed),
            "--image-paths",
        ] + req.referenceImages.map(\.path) + [
            "--prompt", req.prompt,
            "--output", rawURL.path,
        ]
        if !req.negativePrompt.isEmpty {
            args += ["--negative-prompt", req.negativePrompt]
        }

        updateJob(id: id, stage: "\(req.model.shortName) Edit", progress: 0.05)
        try await runner.runEdit(
            model: req.model,
            arguments: args,
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
            onProgress: { p in
                let frac = req.useSeedVR2 ? p * 0.72 : p
                Task { @MainActor in self.updateJob(id: id, stage: "\(req.model.shortName) Edit", progress: frac) }
            }
        )

        let stem = req.referenceImages.first?.deletingPathExtension().lastPathComponent ?? "edit"
        let finalURL = req.outputDirectory.appendingPathComponent("\(slugify(stem))_edit_\(seed).\(req.outputFormat.rawValue)")

        if req.useSeedVR2 {
            let upURL = tempDir.appendingPathComponent("edited_up.png")
            updateJob(id: id, stage: "SeedVR2 Upscale", progress: 0.76)
            try await runner.runSeedVR2Upscale(
                upscaler: req.upscalerModel,
                quantize: req.quantize,
                inputImage: rawURL,
                targetShortSide: req.seedVR2Resolution,
                softness: req.seedVR2Softness,
                seed: seed,
                outputPath: upURL,
                cacheRoot: cacheRoot,
                hfToken: hfToken,
                onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                onProgress: { p in
                    Task { @MainActor in self.updateJob(id: id, stage: "SeedVR2 Upscale", progress: 0.72 + p * 0.26) }
                }
            )
            try processor.resizeAndExport(
                source: upURL,
                destination: finalURL,
                targetWidth: finalW,
                targetHeight: finalH,
                format: req.outputFormat,
                preserveMetadataFrom: rawURL
            )
        } else {
            try processor.convertImage(source: rawURL, destination: finalURL, format: req.outputFormat)
        }
        return [finalURL]
    }

    private func runUpscaleJob(id: UUID, req: UpscaleRequest, cacheRoot: URL, hfToken: String?) async throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_up_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let seed = req.seed ?? Int.random(in: 1000...999_999)
        let rawUp = tempDir.appendingPathComponent("seedvr2.png")
        updateJob(id: id, stage: "SeedVR2 Diffusion Upscale", progress: 0.1)

        try await runner.runSeedVR2Upscale(
            upscaler: req.upscalerModel,
            quantize: req.quantize,
            inputImage: req.inputImage,
            targetShortSide: req.targetShortSide,
            softness: req.softness,
            seed: seed,
            outputPath: rawUp,
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
            onProgress: { p in
                Task { @MainActor in self.updateJob(id: id, stage: "SeedVR2 Diffusion Upscale", progress: 0.1 + p * 0.85) }
            }
        )

        let stem = req.inputImage.deletingPathExtension().lastPathComponent
        let finalURL = req.outputDirectory.appendingPathComponent("\(slugify(stem))_upscaled_\(seed).\(req.outputFormat.rawValue)")
        if let ew = req.exactWidth, let eh = req.exactHeight {
            try processor.resizeAndExport(source: rawUp, destination: finalURL, targetWidth: ew, targetHeight: eh, format: req.outputFormat, preserveMetadataFrom: req.inputImage)
        } else {
            try processor.convertImage(source: rawUp, destination: finalURL, format: req.outputFormat)
        }
        return [finalURL]
    }

    private func runWallpaperJob(id: UUID, req: WallpaperRequest, cacheRoot: URL, hfToken: String?) async throws -> (URL, [URL]) {
        let fm = FileManager.default
        try fm.createDirectory(at: req.wallpaperDirectory, withIntermediateDirectories: true)
        let sceneStillsDir = req.stillsDirectory.appendingPathComponent(req.sceneName, isDirectory: true)
        try fm.createDirectory(at: sceneStillsDir, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_wp_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let (baseW, baseH) = AspectPreset.alignedBaseSize(targetWidth: req.targetWidth, targetHeight: req.targetHeight, maxPixels: 917_504)
        let seed = req.seed ?? Int.random(in: 1000...999_999)
        let shortSide = max(1080, min(req.targetWidth, req.targetHeight) + 32)

        let phases: [WallpaperPhaseSpec] = req.phaseCount == .six
            ? [
                WallpaperPhaseSpec(label: "01 Dawn", timeFraction: 0.23, isDayBase: false, moodPrompt: req.dawnMood),
                WallpaperPhaseSpec(label: "02 Morning", timeFraction: 0.33, isDayBase: false, moodPrompt: "fresh golden morning sunlight at a low angle casting crisp long warm shadows, clear pale azure sky"),
                WallpaperPhaseSpec(label: "03 Day", timeFraction: 0.48, isDayBase: true, moodPrompt: ""),
                WallpaperPhaseSpec(label: "04 GoldenHour", timeFraction: 0.70, isDayBase: false, moodPrompt: req.sunsetMood),
                WallpaperPhaseSpec(label: "05 Twilight", timeFraction: 0.80, isDayBase: false, moodPrompt: "deep twilight blue hour after sunset, lingering magenta-amber band on the far horizon fading into deep cobalt sky with first stars"),
                WallpaperPhaseSpec(label: "06 Night", timeFraction: 0.90, isDayBase: false, moodPrompt: req.nightMood),
            ]
            : [
                WallpaperPhaseSpec(label: "01 Dawn", timeFraction: 0.25, isDayBase: false, moodPrompt: req.dawnMood),
                WallpaperPhaseSpec(label: "02 Day", timeFraction: 0.4375, isDayBase: true, moodPrompt: ""),
                WallpaperPhaseSpec(label: "03 Sunset", timeFraction: 0.75, isDayBase: false, moodPrompt: req.sunsetMood),
                WallpaperPhaseSpec(label: "04 Night", timeFraction: 0.875, isDayBase: false, moodPrompt: req.nightMood),
            ]

        let totalStepsCount = Double(phases.count * (req.useSeedVR2 ? 2 : 1) + 1)
        var completedUnits = 0.0

        // 1. Base Day frame
        let dayRaw = tempDir.appendingPathComponent("day_raw.png")
        let aspectLabel = req.targetWidth >= req.targetHeight * 3 ? "Ultra-wide 32:9 panoramic" : "Wide panoramic"
        let dayPrompt = "\(aspectLabel) medium-format photograph of \(req.baseDescription) in crisp bright midday natural sunlight, razor sharp detail, National Geographic / IMAX photorealism, zero text, zero watermark"

        updateJob(id: id, stage: "Generating Day base (\(req.model.shortName))", progress: 0.02)
        let dayUnits = completedUnits
        try await runner.runGenerate(
            model: req.model,
            arguments: [
                "--model", req.model.rawValue,
                "--quantize", String(req.quantize.rawValue),
                "--width", String(baseW), "--height", String(baseH),
                "--steps", String(req.steps),
                "--seed", String(seed + 1),
                "--prompt", dayPrompt,
                "--output", dayRaw.path,
            ],
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
            onProgress: { p in
                let prog = (dayUnits + p) / totalStepsCount
                Task { @MainActor in self.updateJob(id: id, stage: "Generating Day base", progress: prog) }
            }
        )
        completedUnits += 1.0

        var packedFrames: [(url: URL, timeFraction: Double)] = []
        var stillURLs: [URL] = []
        var lightIdx = 1
        let darkIdx = phases.count - 1

        for (i, phase) in phases.enumerated() {
            let phaseRaw: URL
            if phase.isDayBase {
                lightIdx = i
                phaseRaw = dayRaw
            } else {
                phaseRaw = tempDir.appendingPathComponent("phase_\(i)_raw.png")
                let editPrompt = "The exact same \(aspectLabel.lowercased()) photograph of \(req.baseDescription) with every landmark, terrain contour, structure, and horizon line in the exact same pixel position, transformed into \(phase.moodPrompt), ultra-photorealistic photography, zero text, zero watermark"
                let stage = "Editing \(phase.label)"
                updateJob(id: id, stage: stage, progress: completedUnits / totalStepsCount)
                let editUnits = completedUnits
                try await runner.runEdit(
                    model: req.model,
                    arguments: [
                        "--model", req.model.rawValue,
                        "--quantize", String(req.quantize.rawValue),
                        "--width", String(baseW), "--height", String(baseH),
                        "--steps", String(req.steps),
                        "--seed", String(seed + 10 + i),
                        "--image-paths", dayRaw.path,
                        "--prompt", editPrompt,
                        "--output", phaseRaw.path,
                    ],
                    cacheRoot: cacheRoot,
                    hfToken: hfToken,
                    onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                    onProgress: { p in
                        let prog = (editUnits + p) / totalStepsCount
                        Task { @MainActor in self.updateJob(id: id, stage: stage, progress: prog) }
                    }
                )
                completedUnits += 1.0
            }

            let stillURL = sceneStillsDir.appendingPathComponent("\(req.sceneName) - \(phase.label).jpg")
            if req.useSeedVR2 {
                let upURL = tempDir.appendingPathComponent("phase_\(i)_up.png")
                let stage = "SeedVR2 Upscaling \(phase.label)"
                updateJob(id: id, stage: stage, progress: completedUnits / totalStepsCount)
                let upUnits = completedUnits
                try await runner.runSeedVR2Upscale(
                    upscaler: req.upscalerModel,
                    quantize: req.quantize,
                    inputImage: phaseRaw,
                    targetShortSide: shortSide,
                    softness: 0.0,
                    seed: seed + 100 + i,
                    outputPath: upURL,
                    cacheRoot: cacheRoot,
                    hfToken: hfToken,
                    onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                    onProgress: { p in
                        let prog = (upUnits + p) / totalStepsCount
                        Task { @MainActor in self.updateJob(id: id, stage: stage, progress: prog) }
                    }
                )
                try processor.resizeAndExport(source: upURL, destination: stillURL, targetWidth: req.targetWidth, targetHeight: req.targetHeight, format: .jpeg, quality: 0.93, preserveMetadataFrom: phaseRaw)
                completedUnits += 1.0
            } else {
                try processor.resizeAndExport(source: phaseRaw, destination: stillURL, targetWidth: req.targetWidth, targetHeight: req.targetHeight, format: .jpeg, quality: 0.93, preserveMetadataFrom: phaseRaw)
            }
            stillURLs.append(stillURL)
            packedFrames.append((url: stillURL, timeFraction: phase.timeFraction))
        }

        // Pack native macOS apple_desktop:h24 Dynamic HEIC
        updateJob(id: id, stage: "Packing native macOS Dynamic .heic", progress: 0.96)
        let heicURL = req.wallpaperDirectory.appendingPathComponent("\(req.sceneName).heic")
        try processor.buildDynamicHEIC(frames: packedFrames, lightIndex: lightIdx, darkIndex: darkIdx, outputURL: heicURL)

        if req.syncToSystemSettings {
            _ = try? processor.syncWallpapersToSystemSettings(wallpaperDir: req.wallpaperDirectory, reopenSettings: false)
        }
        if req.applyImmediately {
            try? processor.applyDesktopWallpaper(url: heicURL)
        }
        return (heicURL, stillURLs)
    }

    private func slugify(_ text: String) -> String {
        let allowed = text.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }
        let joined = allowed.split(separator: " ").joined(separator: "_")
        return String(joined.prefix(40)).isEmpty ? "imgflow" : String(joined.prefix(40))
    }
}
