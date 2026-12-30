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
    // Navigation & Overlays
    var selectedTab: StudioTab = .generate
    var showOnboarding: Bool = false
    var lightboxURLs: [URL] = []
    var lightboxIndex: Int = 0
    var showLightbox: Bool = false
    var exportSheetURL: URL? = nil

    // Hardware & Environment
    let hardware: SystemHardwareInfo = SystemHardwareInfo.current()
    var engineLocation: EngineLocation = EngineRunner.locateEngine()
    var externalMFluxWarning: String? = nil
    var isInstallingEngine = false
    var engineInstallLog: [String] = []
    var downloadingModelKey: String? = nil
    var modelDownloadProgress: Double = 0.0
    var setupStepIndex: Int = 0 // 0=idle, 1=engine, 2=starter model, 3=verify, 4=complete
    var setupStatusMessage: String = ""
    var cachedModels: [CachedModelStatus] = []
    var totalCacheSizeBytes: Int64 = 0
    var freeDiskBytes: Int64? = nil

    // Persisted Preferences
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
    var lowRAMMode: Bool {
        didSet { UserDefaults.standard.set(lowRAMMode, forKey: "lowRAMMode") }
    }
    var playCompletionSound: Bool {
        didSet { UserDefaults.standard.set(playCompletionSound, forKey: "playCompletionSound") }
    }
    var hfTokenInput: String = ""
    var hfTokenSaved = false

    // Saved Prompt Presets
    var savedPresets: [SavedPromptPreset] = []

    // Generate tab state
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
    var genBatchCount: Int = 1
    var genLoRAs: [LoRASpec] = []
    var genInitImage: URL? = nil
    var genInitStrength: Double = 0.65
    var genLiveStepPreview: Bool = false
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
    var editModel: GenerationModel = .flux3Klein
    var editPreset: AspectPreset = .wide16x9
    var editCustomWidth: Int = 2048
    var editCustomHeight: Int = 1152
    var editQuantize: QuantizationLevel = .q8
    var editSteps: Int = 16
    var editGuidance: Double = 4.0
    var editSeedText: String = ""
    var editLoRAs: [LoRASpec] = []
    var editLiveStepPreview: Bool = false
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

    // Queue & Live Step Preview
    var jobs: [StudioJob] = []
    var isProcessingQueue = false
    var liveStepPreviewURL: URL? = nil
    var statusBanner: String? = nil

    // Gallery
    var galleryItems: [GalleryItem] = []
    var isScanningGallery = false

    private let runner = EngineRunner()
    private let setupRunner = EngineRunner()
    private let processor = ImageProcessor()
    private let modelStore = ModelStore()
    private let libraryStore = StudioLibraryStore()

    init() {
        let fm = FileManager.default
        let pics = fm.homeDirectoryForCurrentUser.appendingPathComponent("Pictures", isDirectory: true)
        let hw = SystemHardwareInfo.current()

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

        if UserDefaults.standard.object(forKey: "lowRAMMode") != nil {
            self.lowRAMMode = UserDefaults.standard.bool(forKey: "lowRAMMode")
        } else {
            self.lowRAMMode = hw.recommendedLowRAM
        }

        if UserDefaults.standard.object(forKey: "playCompletionSound") != nil {
            self.playCompletionSound = UserDefaults.standard.bool(forKey: "playCompletionSound")
        } else {
            self.playCompletionSound = true
        }

        let defaultQ = hw.defaultQuantization()
        self.genQuantize = defaultQ
        self.editQuantize = defaultQ
        self.upscaleQuantize = defaultQ
        self.wpQuantize = defaultQ
        if hw.memoryGB < 32 {
            self.genUpscalerModel = .seedvr2_3b
            self.editUpscalerModel = .seedvr2_3b
            self.upscaleModel = .seedvr2_3b
            self.wpUpscalerModel = .seedvr2_3b
        }

        let detected = DisplayResolutionHelper.mainDisplayPixelSize()
        self.wpTargetWidth = detected.width
        self.wpTargetHeight = detected.height

        if let token = modelStore.loadHFToken(), !token.isEmpty {
            self.hfTokenInput = token
            self.hfTokenSaved = true
        }

        self.savedPresets = libraryStore.loadPresets()
        self.jobs = libraryStore.loadHistory()
        self.showOnboarding = !engineLocation.isReady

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

    func isModelInstalled(_ model: GenerationModel) -> Bool {
        cachedModels.first(where: { $0.modelKey == model.rawValue })?.isInstalled ?? false
    }

    func openLightbox(urls: [URL], startAt index: Int = 0) {
        guard !urls.isEmpty else { return }
        lightboxURLs = urls
        lightboxIndex = min(max(0, index), urls.count - 1)
        showLightbox = true
    }

    func refreshEnvironment() {
        engineLocation = EngineRunner.locateEngine()
        externalMFluxWarning = isProcessingQueue ? nil : EngineRunner.detectExternalMFluxProcess()
        let root = cacheDirectory
        let store = modelStore
        Task.detached(priority: .utility) {
            let models = store.scanInstalledModels(in: root)
            let bytes = store.totalCacheSize(in: root)
            let free = store.freeDiskSpaceBytes(at: root)
            await MainActor.run {
                self.cachedModels = models
                self.totalCacheSizeBytes = bytes
                self.freeDiskBytes = free
            }
        }
    }

    func deleteCachedModel(_ status: CachedModelStatus) {
        guard let path = status.cachePath else { return }
        let root = cacheDirectory
        let store = modelStore
        Task.detached(priority: .userInitiated) {
            do {
                try store.deleteCachedModel(at: path, inside: root)
                await MainActor.run {
                    self.showBanner("Removed \(status.name) from cache (\(status.formattedSize) freed).")
                    self.refreshEnvironment()
                }
            } catch {
                await MainActor.run {
                    self.showBanner("Failed to delete cache: \(error.localizedDescription)")
                }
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
        let runner = self.setupRunner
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

    /// True 1-click zero-Terminal onboarding: installs Python + MLX + mflux via bundled uv,
    /// downloads a RAM-matched starter AI model (and optional SeedVR2 upscaler), and runs an MLX health check.
    func runFullAutomaticSetup(starterModel: GenerationModel, alsoDownloadUpscaler: Bool) {
        guard !isInstallingEngine, downloadingModelKey == nil else { return }
        isInstallingEngine = true
        setupStepIndex = 1
        setupStatusMessage = "Installing self-contained Python 3.12 + Apple MLX engine…"
        engineInstallLog = ["Step 1/3: Checking / installing local MLX engine via bundled uv…"]
        let runner = self.setupRunner
        let cacheRoot = self.cacheDirectory
        let token = self.hfTokenInput.isEmpty ? nil : self.hfTokenInput
        let quant = self.hardware.defaultQuantization()
        let upscaler: UpscalerModel = self.hardware.memoryGB >= 32 ? .seedvr2_7b : .seedvr2_3b

        Task {
            do {
                // Step 1: Install engine if not already installed
                if !EngineRunner.locateEngine().isReady {
                    let bin = try await runner.installOrUpdateEngine { line in
                        Task { @MainActor in
                            self.engineInstallLog.append(line)
                            if self.engineInstallLog.count > 200 { self.engineInstallLog.removeFirst() }
                        }
                    }
                    self.engineInstallLog.append("Engine installed at \(bin.path)")
                } else {
                    self.engineInstallLog.append("MLX Engine already ready.")
                }
                self.engineLocation = EngineRunner.locateEngine()

                // Step 2: Download starter model
                self.setupStepIndex = 2
                self.downloadingModelKey = starterModel.rawValue
                self.modelDownloadProgress = 0.02
                self.setupStatusMessage = "Downloading \(starterModel.shortName) (\(quant.shortLabel))…"
                self.engineInstallLog.append("Step 2/3: Downloading \(starterModel.displayName)…")
                try await runner.downloadModel(
                    modelKey: starterModel.rawValue,
                    quantize: quant,
                    cacheRoot: cacheRoot,
                    hfToken: token,
                    onLine: { line in
                        Task { @MainActor in
                            self.engineInstallLog.append(line)
                            if self.engineInstallLog.count > 200 { self.engineInstallLog.removeFirst() }
                        }
                    },
                    onProgress: { p in
                        Task { @MainActor in self.modelDownloadProgress = p }
                    }
                )

                if alsoDownloadUpscaler {
                    self.downloadingModelKey = upscaler.rawValue
                    self.modelDownloadProgress = 0.02
                    self.setupStatusMessage = "Downloading \(upscaler.displayName)…"
                    self.engineInstallLog.append("Downloading super-resolution upscaler \(upscaler.rawValue)…")
                    try await runner.downloadModel(
                        modelKey: upscaler.rawValue,
                        quantize: quant,
                        cacheRoot: cacheRoot,
                        hfToken: token,
                        onLine: { line in
                            Task { @MainActor in
                                self.engineInstallLog.append(line)
                                if self.engineInstallLog.count > 200 { self.engineInstallLog.removeFirst() }
                            }
                        },
                        onProgress: { p in
                            Task { @MainActor in self.modelDownloadProgress = p }
                        }
                    )
                }

                // Step 3: Verify MLX runtime boots cleanly
                self.downloadingModelKey = nil
                self.setupStepIndex = 3
                self.setupStatusMessage = "Verifying Apple Silicon MLX runtime…"
                self.engineInstallLog.append("Step 3/3: Running MLX runtime self-check…")
                try await runner.verifyEngineHealth()

                self.genModel = starterModel
                self.genSteps = starterModel.defaultSteps
                self.genGuidance = starterModel.defaultGuidance
                self.genUseSeedVR2 = alsoDownloadUpscaler
                self.editUseSeedVR2 = alsoDownloadUpscaler
                self.wpUseSeedVR2 = alsoDownloadUpscaler
                self.setupStepIndex = 4
                self.setupStatusMessage = "All set! Everything is installed and verified."
                self.engineInstallLog.append("✓ Setup complete. Ready to generate locally.")
                self.isInstallingEngine = false
                self.refreshEnvironment()
                self.showBanner("Setup complete! ImgFlow Studio is ready.")
            } catch EngineError.cancelled {
                self.downloadingModelKey = nil
                self.isInstallingEngine = false
                self.setupStepIndex = 0
                self.setupStatusMessage = "Setup cancelled."
                self.showBanner("Setup cancelled.")
            } catch {
                self.downloadingModelKey = nil
                self.isInstallingEngine = false
                self.setupStepIndex = 0
                self.setupStatusMessage = "Setup failed: \(error.localizedDescription)"
                self.engineInstallLog.append("ERROR: \(error.localizedDescription)")
                self.showBanner("Setup failed: \(error.localizedDescription)")
            }
        }
    }

    func downloadModel(modelKey: String, displayName: String) {
        guard downloadingModelKey == nil, !isInstallingEngine else { return }
        downloadingModelKey = modelKey
        modelDownloadProgress = 0.02
        engineInstallLog = ["Downloading \(displayName)…"]
        let runner = self.setupRunner
        let cacheRoot = self.cacheDirectory
        let token = self.hfTokenInput.isEmpty ? nil : self.hfTokenInput
        let quant = self.genQuantize

        Task {
            do {
                try await runner.downloadModel(
                    modelKey: modelKey,
                    quantize: quant,
                    cacheRoot: cacheRoot,
                    hfToken: token,
                    onLine: { line in
                        Task { @MainActor in
                            self.engineInstallLog.append(line)
                            if self.engineInstallLog.count > 200 { self.engineInstallLog.removeFirst() }
                        }
                    },
                    onProgress: { p in
                        Task { @MainActor in self.modelDownloadProgress = p }
                    }
                )
                self.downloadingModelKey = nil
                self.modelDownloadProgress = 1.0
                self.refreshEnvironment()
                self.showBanner("Downloaded \(displayName) cleanly.")
            } catch EngineError.cancelled {
                self.downloadingModelKey = nil
                self.showBanner("Cancelled download for \(displayName).")
            } catch {
                self.downloadingModelKey = nil
                self.showBanner("Download failed: \(error.localizedDescription)")
            }
        }
    }

    func cancelModelDownload() {
        let runner = self.setupRunner
        Task { await runner.cancelCurrent() }
    }

    // MARK: - Prompt Presets & Modifiers

    func applyStyleModifier(_ mod: PromptStyleModifier) {
        let trimmed = genPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.localizedCaseInsensitiveContains(mod.suffix) { return }
        genPrompt = trimmed.isEmpty ? mod.suffix : "\(trimmed), \(mod.suffix)"
    }

    func applyStarterRecipe(_ recipe: StarterRecipe) {
        genPrompt = recipe.prompt
        genModel = recipe.model
        genSteps = recipe.model.defaultSteps
        genGuidance = recipe.model.defaultGuidance
        genPreset = recipe.preset
        genSeedVR2Res = recipe.preset.seedVR2ShortSide
        showBanner("Loaded starter recipe: \(recipe.title)")
    }

    func saveCurrentPromptPreset(named name: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPrompt = genPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanPrompt.isEmpty else { return }
        let preset = SavedPromptPreset(
            name: cleanName,
            prompt: cleanPrompt,
            negativePrompt: genNegativePrompt,
            model: genModel,
            preset: genPreset,
            steps: genSteps,
            guidance: genGuidance
        )
        savedPresets.insert(preset, at: 0)
        try? libraryStore.savePresets(savedPresets)
        showBanner("Saved prompt preset '\(cleanName)'.")
    }

    func applySavedPreset(_ preset: SavedPromptPreset) {
        genPrompt = preset.prompt
        genNegativePrompt = preset.negativePrompt
        genModel = preset.model
        genPreset = preset.preset
        genSteps = preset.steps
        genGuidance = preset.guidance
        showBanner("Applied preset '\(preset.name)'.")
    }

    func deleteSavedPreset(_ preset: SavedPromptPreset) {
        savedPresets.removeAll { $0.id == preset.id }
        try? libraryStore.savePresets(savedPresets)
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
            loras: genLoRAs,
            initImage: genModel.supportsImg2Img ? genInitImage : nil,
            initImageStrength: genInitStrength,
            lowRAM: lowRAMMode,
            liveStepPreview: genLiveStepPreview,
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
            model: editModel.supportsEdit ? editModel : .flux3Klein,
            preset: editPreset,
            customWidth: editCustomWidth,
            customHeight: editCustomHeight,
            quantize: editQuantize,
            steps: editSteps,
            guidance: editGuidance,
            seed: Int(editSeedText.trimmingCharacters(in: .whitespaces)),
            loras: editLoRAs,
            lowRAM: lowRAMMode,
            liveStepPreview: editLiveStepPreview,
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
            lowRAM: lowRAMMode,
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
            lowRAM: lowRAMMode,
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
        try? libraryStore.saveHistory(jobs)
    }

    // MARK: - Instant Neural Engine Tools & Cross-Tab Workflows

    func removeBackground(from sourceURL: URL) {
        let proc = processor
        let outDir = outputDirectory
        showBanner("Isolating foreground with Apple Vision…")
        Task.detached(priority: .userInitiated) {
            do {
                let stem = sourceURL.deletingPathExtension().lastPathComponent
                let dest = outDir.appendingPathComponent("\(stem)_nobg.png")
                try proc.removeBackground(source: sourceURL, destination: dest)
                await MainActor.run {
                    self.latestGeneratedURLs = [dest]
                    self.refreshGallery()
                    self.showBanner("Saved transparent cutout: \(dest.lastPathComponent)")
                }
            } catch {
                await MainActor.run {
                    self.showBanner("Background removal failed: \(error.localizedDescription)")
                }
            }
        }
    }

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
        let meta = item.metadata
        if let p = meta.prompt, !p.isEmpty { genPrompt = p }
        if let neg = meta.negativePrompt { genNegativePrompt = neg }
        if let s = meta.seed { genSeedText = String(s) }
        if let m = GenerationModel.fromMetadataString(meta.model) {
            genModel = m
        }
        if let steps = meta.steps, steps >= 2, steps <= 50 {
            genSteps = steps
        }
        if let g = meta.guidance, g >= 1.0, g <= 12.0 {
            genGuidance = g
        }
        selectedTab = .generate
        showBanner("Restored full recipe (prompt, seed, model, steps) into Generate.")
    }

    func trashGalleryItem(_ item: GalleryItem) {
        NSWorkspace.shared.recycle([item.url]) { _, error in
            Task { @MainActor in
                if let error {
                    self.showBanner("Could not move to Trash: \(error.localizedDescription)")
                } else {
                    self.galleryItems.removeAll { $0.id == item.id }
                    self.showBanner("Moved \(item.title) to Trash.")
                }
            }
        }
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
            try? await Task.sleep(for: .seconds(4.5))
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
            let exts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff"]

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
                        metadata: info.metadata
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
            self.liveStepPreviewURL = nil
            self.isProcessingQueue = false
            try? self.libraryStore.saveHistory(self.jobs)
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
            if jobs[idx].logTail.count > 100 {
                jobs[idx].logTail.removeFirst()
            }
        }
    }

    private func executeJob(id: UUID, kind: StudioJobKind, cacheRoot: URL, hfToken: String?) async {
        let start = Date()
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
                jobs[idx].durationSeconds = Date().timeIntervalSince(start)
            }
            if playCompletionSound {
                NSSound(named: NSSound.Name("Glass"))?.play()
            }
            showBanner("Completed: \(kind.title)")
        } catch EngineError.cancelled {
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .cancelled
                jobs[idx].durationSeconds = Date().timeIntervalSince(start)
            }
            showBanner("Cancelled: \(kind.title)")
        } catch {
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .failed(error.localizedDescription)
                jobs[idx].durationSeconds = Date().timeIntervalSince(start)
            }
            showBanner("Failed: \(error.localizedDescription)")
        }
    }

    /// Uses single-process multi-seed batching (`--seed s1 s2 ... --output raw_{seed}.png`) so multi-GB model weights load only ONCE per batch.
    private func runGenerateJob(id: UUID, req: GenerationRequest, cacheRoot: URL, hfToken: String?) async throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_gen_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let stepDir: URL? = req.liveStepPreview ? tempDir.appendingPathComponent("steps", isDirectory: true) : nil
        if let stepDir { try fm.createDirectory(at: stepDir, withIntermediateDirectories: true) }

        let (baseW, baseH) = req.preset == .custom
            ? AspectPreset.alignedBaseSize(targetWidth: req.customWidth, targetHeight: req.customHeight)
            : req.preset.baseGenerationSize
        let (finalW, finalH) = req.preset == .custom
            ? (req.customWidth, req.customHeight)
            : req.preset.targetUpscaledSize

        let count = max(1, req.batchCount)
        let baseSeed = req.seed ?? Int.random(in: 1000...999_999)
        let seeds = (0..<count).map { baseSeed + $0 }
        let outputTemplate = count > 1
            ? tempDir.appendingPathComponent("raw_{seed}.png").path
            : tempDir.appendingPathComponent("raw_\(baseSeed).png").path

        let args = await runner.buildGenerateArguments(
            request: req,
            width: baseW,
            height: baseH,
            seeds: seeds,
            outputTemplate: outputTemplate,
            stepwiseDir: stepDir
        )
        let batchSuffix = count > 1 ? " (\(count) images)" : ""
        updateJob(id: id, stage: "\(req.model.shortName)\(batchSuffix)", progress: 0.02)

        let genWeight = req.useSeedVR2 ? 0.68 : 0.96
        var stepHandler: (@Sendable (URL) -> Void)?
        if stepDir != nil {
            stepHandler = { url in
                Task { @MainActor in self.liveStepPreviewURL = url }
            }
        }
        try await runner.runGenerate(
            model: req.model,
            arguments: args,
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            stepwiseDir: stepDir,
            onStepImage: stepHandler,
            onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
            onProgress: { p in
                Task { @MainActor in self.updateJob(id: id, stage: "\(req.model.shortName)\(batchSuffix)", progress: 0.02 + p * genWeight) }
            }
        )

        let slug = slugify(req.prompt)
        var outputs: [URL] = []
        for (idx, curSeed) in seeds.enumerated() {
            let rawURL = tempDir.appendingPathComponent("raw_\(curSeed).png")
            guard fm.fileExists(atPath: rawURL.path) else { continue }
            let finalURL = req.outputDirectory.appendingPathComponent("\(slug)_\(curSeed).\(req.outputFormat.rawValue)")

            if req.useSeedVR2 {
                let upURL = tempDir.appendingPathComponent("up_\(curSeed).png")
                let label = count > 1 ? "SeedVR2 (\(idx + 1)/\(count))" : "SeedVR2 Upscale"
                let baseFrac = 0.70 + (Double(idx) / Double(count)) * 0.28
                updateJob(id: id, stage: label, progress: baseFrac)
                try await runner.runSeedVR2Upscale(
                    upscaler: req.upscalerModel,
                    quantize: req.quantize,
                    inputImage: rawURL,
                    targetShortSide: req.seedVR2Resolution,
                    softness: req.seedVR2Softness,
                    seed: curSeed,
                    lowRAM: req.lowRAM,
                    outputPath: upURL,
                    cacheRoot: cacheRoot,
                    hfToken: hfToken,
                    onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                    onProgress: { p in
                        let prog = baseFrac + (p / Double(count)) * 0.28
                        Task { @MainActor in self.updateJob(id: id, stage: label, progress: min(0.99, prog)) }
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

        let stepDir: URL? = req.liveStepPreview ? tempDir.appendingPathComponent("steps", isDirectory: true) : nil
        if let stepDir { try fm.createDirectory(at: stepDir, withIntermediateDirectories: true) }

        let (baseW, baseH) = req.preset == .custom
            ? AspectPreset.alignedBaseSize(targetWidth: req.customWidth, targetHeight: req.customHeight)
            : req.preset.baseGenerationSize
        let (finalW, finalH) = req.preset == .custom
            ? (req.customWidth, req.customHeight)
            : req.preset.targetUpscaledSize

        let seed = req.seed ?? Int.random(in: 1000...999_999)
        let rawURL = tempDir.appendingPathComponent("edited.png")
        let args = await runner.buildEditArguments(
            request: req,
            width: baseW,
            height: baseH,
            seed: seed,
            outputPath: rawURL,
            stepwiseDir: stepDir
        )

        updateJob(id: id, stage: "\(req.model.shortName) Edit", progress: 0.05)
        var editStepHandler: (@Sendable (URL) -> Void)?
        if stepDir != nil {
            editStepHandler = { url in
                Task { @MainActor in self.liveStepPreviewURL = url }
            }
        }
        try await runner.runEdit(
            model: req.model,
            arguments: args,
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            stepwiseDir: stepDir,
            onStepImage: editStepHandler,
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
                lowRAM: req.lowRAM,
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
            lowRAM: req.lowRAM,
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

        let dayRaw = tempDir.appendingPathComponent("day_raw.png")
        let aspectLabel = req.targetWidth >= req.targetHeight * 3 ? "Ultra-wide 32:9 panoramic" : "Wide panoramic"
        let dayPrompt = "\(aspectLabel) medium-format photograph of \(req.baseDescription) in crisp bright midday natural sunlight, razor sharp detail, National Geographic / IMAX photorealism, zero text, zero watermark"

        updateJob(id: id, stage: "Generating Day base (\(req.model.shortName))", progress: 0.02)
        var dayArgs = [
            "--model", req.model.rawValue,
            "--quantize", req.quantize.rawValue,
            "--width", String(baseW), "--height", String(baseH),
            "--steps", String(req.steps),
            "--seed", String(seed + 1),
            "--prompt", dayPrompt,
            "--output", dayRaw.path,
        ]
        if req.lowRAM { dayArgs.append("--low-ram") }

        let dayUnits = completedUnits
        try await runner.runGenerate(
            model: req.model,
            arguments: dayArgs,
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
                var editArgs = [
                    "--model", req.model.rawValue,
                    "--quantize", req.quantize.rawValue,
                    "--width", String(baseW), "--height", String(baseH),
                    "--steps", String(req.steps),
                    "--seed", String(seed + 10 + i),
                    "--image-paths", dayRaw.path,
                    "--prompt", editPrompt,
                    "--output", phaseRaw.path,
                ]
                if req.lowRAM { editArgs.append("--low-ram") }

                let editUnits = completedUnits
                try await runner.runEdit(
                    model: req.model,
                    arguments: editArgs,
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
                    lowRAM: req.lowRAM,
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
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let words = text.lowercased().components(separatedBy: allowed.inverted).filter { !$0.isEmpty }.prefix(5)
        let joined = words.joined(separator: "-")
        return joined.isEmpty ? "imgflow" : String(joined.prefix(44))
    }
}
