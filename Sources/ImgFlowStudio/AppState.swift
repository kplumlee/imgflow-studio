import Foundation
import SwiftUI
import AppKit
import ImgFlowCore

public enum StudioTab: String, CaseIterable, Identifiable, Sendable {
    case generate = "Generate"
    case edit = "Edit & Compose"
    case inpaint = "Inpaint (Brush)"
    case upscale = "Upscale (SeedVR2)"
    case wallpaper = "24H Wallpaper"
    case video = "Video Studio"
    case gallery = "Gallery"
    case queueAndModels = "Queue & Models"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .generate: return "sparkles"
        case .edit: return "wand.and.stars"
        case .inpaint: return "paintbrush.pointed"
        case .upscale: return "arrow.up.left.and.arrow.down.right"
        case .wallpaper: return "sun.and.horizon"
        case .video: return "film.stack"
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
    var adjustSheetURL: URL? = nil

    // Hardware & Environment
    let hardware: SystemHardwareInfo = SystemHardwareInfo.current()
    var engineLocation: EngineLocation = EngineRunner.locateEngine()
    var videoEngineLocation: VideoEngineLocation = VideoRunner.locateVideoEngine()
    var externalMFluxWarning: String? = nil
    var isInstallingEngine = false
    var isInstallingVideoEngine = false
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
    var videoDirectory: URL {
        didSet { UserDefaults.standard.set(videoDirectory.path, forKey: "videoDirectory") }
    }
    var lowRAMMode: Bool {
        didSet { UserDefaults.standard.set(lowRAMMode, forKey: "lowRAMMode") }
    }
    var playCompletionSound: Bool {
        didSet { UserDefaults.standard.set(playCompletionSound, forKey: "playCompletionSound") }
    }
    var hfTokenInput: String = ""
    var hfTokenSaved = false

    // Saved Prompt Presets & Favorites
    var savedPresets: [SavedPromptPreset] = []
    var favoritePaths: Set<String> = []

    // Multi-Model Compare Bakeoff
    var genCompareMode: Bool = false
    var genCompareModels: Set<GenerationModel> = [.flux3Klein, .flux2Klein4B]
    var latestCompareResults: [(model: GenerationModel, url: URL)] = []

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
    var genSeedVR2Res: Int = AspectPreset.wide16x9.seedVR2ShortSide
    var genSeedVR2Softness: Double = 0.0
    var genFormat: OutputImageFormat = .png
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
    var editLiveStepPreview: Bool = false
    var editUseSeedVR2: Bool = true
    var editUpscalerModel: UpscalerModel = .seedvr2_7b
    var editSeedVR2Res: Int = AspectPreset.wide16x9.seedVR2ShortSide
    var editFormat: OutputImageFormat = .png
    var latestEditedURL: URL? = nil

    // Inpaint (Brush) tab state
    var inpaintSourceURL: URL? = nil
    var inpaintPrompt: String = ""
    var inpaintModel: InpaintModel = .fibo2EditTurbo
    var inpaintQuantize: QuantizationLevel = .q8
    var inpaintSteps: Int = InpaintModel.fibo2EditTurbo.defaultSteps
    var inpaintGuidance: Double = InpaintModel.fibo2EditTurbo.defaultGuidance
    var inpaintSeedText: String = ""
    var inpaintUseSeedVR2: Bool = false
    var inpaintFormat: OutputImageFormat = .png
    var inpaintStrokes: [MaskBrushStroke] = []
    var inpaintRedoStrokes: [MaskBrushStroke] = []
    var inpaintInvertMask: Bool = false
    var latestInpaintedURL: URL? = nil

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

    // Video Studio tab state
    var vidPrompt: String = ""
    var vidNegativePrompt: String = ""
    var vidModel: VideoModel = .ltx2Distilled
    var vidLTXPipeline: LTX2Pipeline = .distilled
    var vidWanScheduler: WanScheduler = .unipc
    var vidAspectPreset: VideoAspectPreset = .landscapeFast
    var vidCustomWidth: Int = 768
    var vidCustomHeight: Int = 512
    var vidNumFrames: Int = 97
    var vidFPS: Int = 24
    var vidSteps: Int = VideoModel.ltx2Distilled.defaultSteps
    var vidCFGScale: Double = VideoModel.ltx2Distilled.defaultGuidance
    var vidSeedText: String = ""
    var vidEnableAudio: Bool = true
    var vidEnhancePrompt: Bool = false
    var vidStartImage: URL? = nil
    var vidStartStrength: Double = 0.85
    var vidEndImage: URL? = nil
    var vidEndStrength: Double = 0.85
    var vidTiling: VideoTilingMode = .auto
    var vidLoraPath: String = ""
    var vidLoraStrength: Double = 0.8
    var vidTrimFirstFrames: Int = 0
    var vidCustomRepo: String = ""
    var latestVideoURL: URL? = nil

    // Queue & Live Step Preview
    var jobs: [StudioJob] = []
    var activeJobStartedAt: Date? = nil
    var liveStepPreviewURL: URL? = nil
    var statusBanner: String? = nil

    // Gallery
    var galleryItems: [GalleryItem] = []
    var isScanningGallery = false

    // Internal concurrency handles (untracked by SwiftUI observation)
    @ObservationIgnored private var isProcessingQueue = false
    @ObservationIgnored private var activeJobTask: Task<Void, Never>?
    @ObservationIgnored private var setupTask: Task<Void, Never>?
    @ObservationIgnored private var envRefreshTask: Task<Void, Never>?
    @ObservationIgnored private var galleryScanTask: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?

    @ObservationIgnored private let runner = EngineRunner()
    @ObservationIgnored private let setupRunner = EngineRunner()
    @ObservationIgnored private let videoRunner = VideoRunner()
    @ObservationIgnored private let videoSetupRunner = VideoRunner()
    @ObservationIgnored private let processor = ImageProcessor()
    @ObservationIgnored private let modelStore = ModelStore()
    @ObservationIgnored private let libraryStore = StudioLibraryStore()

    init() {
        let fm = FileManager.default
        let pics = fm.homeDirectoryForCurrentUser.appendingPathComponent("Pictures", isDirectory: true)
        let hw = self.hardware

        func resolveSavedDir(key: String, fallback: URL) -> URL {
            guard let saved = UserDefaults.standard.string(forKey: key), !saved.isEmpty else { return fallback }
            // Guard against unmounted external drives (e.g. /Volumes/4TB disconnected).
            if saved.hasPrefix("/Volumes/") {
                let parts = saved.split(separator: "/")
                if parts.count >= 2 {
                    let mountPoint = "/\(parts[0])/\(parts[1])"
                    if !fm.fileExists(atPath: mountPoint) { return fallback }
                }
            }
            return URL(fileURLWithPath: saved, isDirectory: true)
        }

        self.cacheDirectory = resolveSavedDir(key: "cacheDirectory", fallback: ModelStore.defaultCacheDirectory())
        self.outputDirectory = resolveSavedDir(key: "outputDirectory", fallback: pics.appendingPathComponent("AI Generated", isDirectory: true))
        self.wallpaperDirectory = resolveSavedDir(key: "wallpaperDirectory", fallback: pics.appendingPathComponent("24H Wallpapers", isDirectory: true))
        self.stillsDirectory = resolveSavedDir(key: "stillsDirectory", fallback: pics.appendingPathComponent("24H Wallpapers Stills", isDirectory: true))
        self.videoDirectory = resolveSavedDir(key: "videoDirectory", fallback: fm.homeDirectoryForCurrentUser.appendingPathComponent("Movies/ImgFlow Videos", isDirectory: true))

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
        self.inpaintQuantize = defaultQ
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
        self.favoritePaths = libraryStore.loadFavorites()
        self.jobs = libraryStore.loadHistory()
        self.showOnboarding = !engineLocation.isReady

        refreshEnvironment()
        refreshGallery()
    }

    private var trimmedHFToken: String? {
        let t = hfTokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private var isSetupBusy: Bool {
        isInstallingEngine || isInstallingVideoEngine || downloadingModelKey != nil
    }

    var hasFinishedJobs: Bool {
        jobs.contains { $0.status.isTerminal }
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

    func isVideoModelInstalled(_ model: VideoModel) -> Bool {
        cachedModels.first(where: { $0.modelKey == model.rawValue })?.isInstalled ?? false
    }

    func isInpaintModelInstalled(_ model: InpaintModel) -> Bool {
        cachedModels.first(where: { $0.modelKey == model.rawValue })?.isInstalled ?? false
    }

    func isFavorite(_ url: URL) -> Bool {
        favoritePaths.contains(url.path)
    }

    func toggleFavorite(_ url: URL) {
        if favoritePaths.contains(url.path) {
            favoritePaths.remove(url.path)
        } else {
            favoritePaths.insert(url.path)
        }
        try? libraryStore.saveFavorites(favoritePaths)
    }

    func formattedActiveETA(progress: Double) -> String? {
        guard let started = activeJobStartedAt, progress >= 0.08, progress < 0.99 else { return nil }
        let elapsed = Date().timeIntervalSince(started)
        guard elapsed >= 2.0 else { return nil }
        let remaining = Int((elapsed * (1.0 - progress) / progress).rounded())
        if remaining < 60 { return "~\(remaining)s left" }
        let m = remaining / 60
        let s = remaining % 60
        return "~\(m)m \(s)s left"
    }

    func openLightbox(urls: [URL], startAt index: Int = 0) {
        let imageOnly = urls.filter { !["mp4", "mov"].contains($0.pathExtension.lowercased()) }
        guard !imageOnly.isEmpty else { return }
        lightboxURLs = imageOnly
        lightboxIndex = min(max(0, index), imageOnly.count - 1)
        showLightbox = true
    }

    func refreshEnvironment() {
        envRefreshTask?.cancel()
        let root = cacheDirectory
        let store = modelStore
        let busy = isProcessingQueue
        envRefreshTask = Task.detached(priority: .utility) {
            let imgEng = EngineRunner.locateEngine()
            let vidEng = VideoRunner.locateVideoEngine()
            let extWarn = busy ? nil : EngineRunner.detectExternalMFluxProcess()
            let summary = store.scanCache(in: root)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.engineLocation = imgEng
                self.videoEngineLocation = vidEng
                self.externalMFluxWarning = extWarn
                self.cachedModels = summary.models
                self.totalCacheSizeBytes = summary.totalCacheBytes
                self.freeDiskBytes = summary.freeDiskBytes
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
            let clean = hfTokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
            hfTokenInput = clean
            try modelStore.saveHFToken(clean)
            hfTokenSaved = !clean.isEmpty
            showBanner(hfTokenSaved ? "Hugging Face token saved securely in Keychain." : "Hugging Face token cleared.")
        } catch {
            showBanner("Failed to save Keychain token: \(error.localizedDescription)")
        }
    }

    private func appendInstallLog(_ line: String) {
        engineInstallLog.append(line)
        if engineInstallLog.count > 200 {
            engineInstallLog.removeFirst()
        }
    }

    private func isCancelledError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if case EngineError.cancelled = error { return true }
        if case VideoEngineError.cancelled = error { return true }
        return false
    }

    func installOrUpdateEngine() {
        guard !isSetupBusy else { return }
        isInstallingEngine = true
        engineInstallLog = ["Starting self-contained MLX + mflux runtime setup..."]
        let runner = self.setupRunner
        setupTask = Task {
            do {
                let bin = try await runner.installOrUpdateEngine { line in
                    Task { @MainActor in self.appendInstallLog(line) }
                }
                self.appendInstallLog("Installed cleanly at \(bin.path)")
                self.isInstallingEngine = false
                self.refreshEnvironment()
                self.showBanner("MLX Engine installed and ready.")
            } catch {
                self.isInstallingEngine = false
                if self.isCancelledError(error) {
                    self.showBanner("Engine install cancelled.")
                } else {
                    self.appendInstallLog("ERROR: \(error.localizedDescription)")
                    self.showBanner("Engine setup failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func runFullAutomaticSetup(starterModel: GenerationModel, alsoDownloadUpscaler: Bool) {
        guard !isSetupBusy else { return }
        isInstallingEngine = true
        setupStepIndex = 1
        setupStatusMessage = "Installing self-contained Python 3.12 + Apple MLX engine…"
        engineInstallLog = ["Step 1/3: Checking / installing local MLX engine via bundled uv…"]
        let runner = self.setupRunner
        let cacheRoot = self.cacheDirectory
        let token = self.trimmedHFToken
        let quant = self.hardware.defaultQuantization()
        let upscaler: UpscalerModel = self.hardware.memoryGB >= 32 ? .seedvr2_7b : .seedvr2_3b

        setupTask = Task {
            do {
                if !EngineRunner.locateEngine().isReady {
                    let bin = try await runner.installOrUpdateEngine { line in
                        Task { @MainActor in self.appendInstallLog(line) }
                    }
                    self.appendInstallLog("Engine installed at \(bin.path)")
                } else {
                    self.appendInstallLog("MLX Engine already ready.")
                }
                try Task.checkCancellation()
                self.engineLocation = EngineRunner.locateEngine()

                self.setupStepIndex = 2
                self.downloadingModelKey = starterModel.rawValue
                self.modelDownloadProgress = 0.02
                self.setupStatusMessage = "Downloading \(starterModel.shortName) (\(quant.shortLabel))…"
                self.appendInstallLog("Step 2/3: Downloading \(starterModel.displayName)…")
                try await runner.downloadModel(
                    modelKey: starterModel.rawValue,
                    quantize: quant,
                    cacheRoot: cacheRoot,
                    hfToken: token,
                    onLine: { line in Task { @MainActor in self.appendInstallLog(line) } },
                    onProgress: { p in Task { @MainActor in self.modelDownloadProgress = p } }
                )
                try Task.checkCancellation()

                if alsoDownloadUpscaler {
                    self.downloadingModelKey = upscaler.rawValue
                    self.modelDownloadProgress = 0.02
                    self.setupStatusMessage = "Downloading \(upscaler.displayName)…"
                    self.appendInstallLog("Downloading super-resolution upscaler \(upscaler.rawValue)…")
                    try await runner.downloadModel(
                        modelKey: upscaler.rawValue,
                        quantize: quant,
                        cacheRoot: cacheRoot,
                        hfToken: token,
                        onLine: { line in Task { @MainActor in self.appendInstallLog(line) } },
                        onProgress: { p in Task { @MainActor in self.modelDownloadProgress = p } }
                    )
                    try Task.checkCancellation()
                }

                self.downloadingModelKey = nil
                self.setupStepIndex = 3
                self.setupStatusMessage = "Verifying Apple Silicon MLX runtime…"
                self.appendInstallLog("Step 3/3: Running MLX runtime self-check…")
                try await runner.verifyEngineHealth()

                self.genModel = starterModel
                self.genSteps = starterModel.defaultSteps
                self.genGuidance = starterModel.defaultGuidance
                self.genUseSeedVR2 = alsoDownloadUpscaler
                self.editUseSeedVR2 = alsoDownloadUpscaler
                self.wpUseSeedVR2 = alsoDownloadUpscaler
                self.setupStepIndex = 4
                self.setupStatusMessage = "All set! Everything is installed and verified."
                self.appendInstallLog("✓ Setup complete. Ready to generate locally.")
                self.isInstallingEngine = false
                self.refreshEnvironment()
                self.showBanner("Setup complete! ImgFlow Studio is ready.")
            } catch {
                self.downloadingModelKey = nil
                self.isInstallingEngine = false
                self.setupStepIndex = 0
                if self.isCancelledError(error) {
                    self.setupStatusMessage = "Setup cancelled."
                    self.showBanner("Setup cancelled.")
                } else {
                    self.setupStatusMessage = "Setup failed: \(error.localizedDescription)"
                    self.appendInstallLog("ERROR: \(error.localizedDescription)")
                    self.showBanner("Setup failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func installOrUpdateVideoEngine() {
        guard !isSetupBusy else { return }
        isInstallingVideoEngine = true
        engineInstallLog = ["Installing self-contained MLX Video Engine (LTX-2 + Wan 2.2) via bundled uv…"]
        let vr = self.videoSetupRunner
        setupTask = Task {
            do {
                let bin = try await vr.installOrUpdateVideoEngine { line in
                    Task { @MainActor in self.appendInstallLog(line) }
                }
                try Task.checkCancellation()
                try await vr.verifyVideoEngineHealth()
                self.appendInstallLog("MLX Video Engine verified at \(bin.path)")
                self.isInstallingVideoEngine = false
                self.refreshEnvironment()
                self.showBanner("MLX Video Engine installed and ready (LTX-2 + Wan 2.2).")
            } catch {
                self.isInstallingVideoEngine = false
                if self.isCancelledError(error) {
                    self.showBanner("Video engine install cancelled.")
                } else {
                    self.appendInstallLog("ERROR: \(error.localizedDescription)")
                    self.showBanner("Video engine setup failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func downloadModel(modelKey: String, displayName: String, isVideo: Bool = false) {
        guard !isSetupBusy else { return }
        downloadingModelKey = modelKey
        modelDownloadProgress = 0.02
        engineInstallLog = ["Downloading \(displayName)…"]
        let runner = self.setupRunner
        let vr = self.videoSetupRunner
        let cacheRoot = self.cacheDirectory
        let token = self.trimmedHFToken
        let quant = self.genQuantize

        setupTask = Task {
            do {
                if isVideo, let vm = VideoModel(rawValue: modelKey) {
                    _ = try await vr.downloadVideoModel(
                        repoID: vm.defaultHuggingFaceRepo,
                        cacheRoot: cacheRoot,
                        hfToken: token,
                        onLine: { line in Task { @MainActor in self.appendInstallLog(line) } },
                        onProgress: { p in Task { @MainActor in self.modelDownloadProgress = p } }
                    )
                } else {
                    try await runner.downloadModel(
                        modelKey: modelKey,
                        quantize: quant,
                        cacheRoot: cacheRoot,
                        hfToken: token,
                        onLine: { line in Task { @MainActor in self.appendInstallLog(line) } },
                        onProgress: { p in Task { @MainActor in self.modelDownloadProgress = p } }
                    )
                }
                self.downloadingModelKey = nil
                self.modelDownloadProgress = 1.0
                self.refreshEnvironment()
                self.showBanner("Downloaded \(displayName) cleanly.")
            } catch {
                self.downloadingModelKey = nil
                if self.isCancelledError(error) {
                    self.showBanner("Cancelled download for \(displayName).")
                } else {
                    self.showBanner("Download failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func cancelModelDownload() {
        setupTask?.cancel()
        let runner = self.setupRunner
        let vr = self.videoSetupRunner
        Task {
            await runner.cancelCurrent()
            await vr.cancelCurrent()
        }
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

    private func clampImageDim(_ v: Int) -> Int {
        min(8192, max(256, v))
    }

    private func clampVideoDim(_ v: Int) -> Int {
        min(1920, max(256, v))
    }

    func sanitizeSceneName(_ raw: String) -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: "..", with: "-")
        let trimmedDots = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return trimmedDots.isEmpty ? "Dynamic Scene" : String(trimmedDots.prefix(96))
    }

    func enqueueGenerate() {
        if genCompareMode {
            enqueueCompareModels()
            return
        }
        let trimmed = genPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let req = GenerationRequest(
            prompt: trimmed,
            negativePrompt: genNegativePrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            model: genModel,
            preset: genPreset,
            customWidth: clampImageDim(genCustomWidth),
            customHeight: clampImageDim(genCustomHeight),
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
            outputDirectory: outputDirectory
        )
        enqueueJob(.generate(req))
    }

    func enqueueCompareModels() {
        let trimmed = genPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let ordered = GenerationModel.allCases.filter { genCompareModels.contains($0) }
        guard !trimmed.isEmpty, ordered.count >= 2 else {
            showBanner("Select at least 2 models to compare side-by-side.")
            return
        }
        let seed = Int(genSeedText.trimmingCharacters(in: .whitespaces)) ?? Int.random(in: 1000...999_999)
        let req = CompareModelsRequest(
            prompt: trimmed,
            negativePrompt: genNegativePrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            models: ordered,
            preset: genPreset,
            customWidth: clampImageDim(genCustomWidth),
            customHeight: clampImageDim(genCustomHeight),
            quantize: genQuantize,
            seed: seed,
            lowRAM: lowRAMMode,
            outputFormat: genFormat,
            outputDirectory: outputDirectory
        )
        enqueueJob(.compareModels(req))
    }

    func enqueueInpaint() {
        let trimmed = inpaintPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let src = inpaintSourceURL, !trimmed.isEmpty else { return }
        guard !inpaintStrokes.isEmpty || inpaintInvertMask else {
            showBanner("Paint over the area you want to replace first.")
            return
        }
        let strokes = inpaintStrokes
        let invert = inpaintInvertMask
        let proc = processor
        let fm = FileManager.default
        let maskDir = fm.temporaryDirectory.appendingPathComponent("imgflow_masks", isDirectory: true)
        try? fm.createDirectory(at: maskDir, withIntermediateDirectories: true)
        let maskURL = maskDir.appendingPathComponent("mask_\(UUID().uuidString).png")

        let info = proc.inspectImage(at: src)
        let base = AspectPreset.alignedBaseSize(targetWidth: max(512, info.width), targetHeight: max(512, info.height))
        do {
            try proc.renderMaskPNG(strokes: strokes, width: base.width, height: base.height, invert: invert, outputURL: maskURL)
        } catch {
            showBanner("Could not create mask: \(error.localizedDescription)")
            return
        }

        let req = InpaintRequest(
            sourceImage: src,
            maskImage: maskURL,
            prompt: trimmed,
            model: inpaintModel,
            quantize: inpaintQuantize,
            steps: inpaintSteps,
            guidance: inpaintGuidance,
            seed: Int(inpaintSeedText.trimmingCharacters(in: .whitespaces)),
            lowRAM: lowRAMMode,
            useSeedVR2: inpaintUseSeedVR2,
            upscalerModel: genUpscalerModel,
            outputFormat: inpaintFormat,
            outputDirectory: outputDirectory
        )
        enqueueJob(.inpaint(req))
    }

    func enqueueEdit() {
        let trimmed = editPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !editReferenceImages.isEmpty else { return }
        let effectiveSeedVR2Res = editPreset == .custom ? editSeedVR2Res : editPreset.seedVR2ShortSide
        let req = EditRequest(
            referenceImages: Array(editReferenceImages.prefix(10)),
            prompt: trimmed,
            model: editModel.supportsEdit ? editModel : .flux3Klein,
            preset: editPreset,
            customWidth: clampImageDim(editCustomWidth),
            customHeight: clampImageDim(editCustomHeight),
            quantize: editQuantize,
            steps: editSteps,
            guidance: editGuidance,
            seed: Int(editSeedText.trimmingCharacters(in: .whitespaces)),
            lowRAM: lowRAMMode,
            liveStepPreview: editLiveStepPreview,
            useSeedVR2: editUseSeedVR2,
            upscalerModel: editUpscalerModel,
            seedVR2Resolution: effectiveSeedVR2Res,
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
            exactWidth: upscaleExactFit ? clampImageDim(upscaleExactWidth) : nil,
            exactHeight: upscaleExactFit ? clampImageDim(upscaleExactHeight) : nil,
            seed: nil,
            lowRAM: lowRAMMode,
            outputFormat: upscaleFormat,
            outputDirectory: outputDirectory
        )
        enqueueJob(.upscale(req))
    }

    func enqueueWallpaper() {
        let name = sanitizeSceneName(wpSceneName)
        let desc = wpBaseDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wpSceneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !desc.isEmpty else { return }
        let req = WallpaperRequest(
            sceneName: name,
            baseDescription: desc,
            model: wpModel.supportsEdit ? wpModel : .flux3Klein,
            quantize: wpQuantize,
            steps: wpSteps,
            targetWidth: clampImageDim(wpTargetWidth),
            targetHeight: clampImageDim(wpTargetHeight),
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

    func applyVideoStarterRecipe(_ recipe: VideoStarterRecipe) {
        vidPrompt = recipe.prompt
        vidModel = recipe.model
        vidSteps = recipe.model.defaultSteps
        vidCFGScale = recipe.model.defaultGuidance
        vidEnableAudio = recipe.enableAudio
        if recipe.model == .ltx2Distilled {
            vidLTXPipeline = .distilled
        } else if recipe.model == .ltx2Dev {
            vidLTXPipeline = .devTwoStage
        }
        showBanner("Loaded video recipe: \(recipe.title)")
    }

    func enqueueVideo() {
        let trimmed = vidPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if vidModel.requiresStartImage && vidStartImage == nil {
            showBanner("\(vidModel.shortName) requires a Start Frame image (drop one or switch to Wan 2.2 5B / LTX-2).")
            return
        }
        let dims = vidAspectPreset == .custom ? (clampVideoDim(vidCustomWidth), clampVideoDim(vidCustomHeight)) : vidAspectPreset.dimensions
        let req = VideoRequest(
            prompt: trimmed,
            negativePrompt: vidNegativePrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            model: vidModel,
            ltxPipeline: vidLTXPipeline,
            wanScheduler: vidWanScheduler,
            width: dims.0,
            height: dims.1,
            numFrames: vidNumFrames,
            fps: vidFPS,
            steps: vidSteps,
            cfgScale: vidCFGScale,
            seed: Int(vidSeedText.trimmingCharacters(in: .whitespaces)),
            enableAudio: vidModel.supportsAudio && vidEnableAudio,
            enhancePrompt: vidModel.family == .ltx2 && vidEnhancePrompt,
            startImage: vidStartImage,
            startImageStrength: vidStartStrength,
            endImage: vidModel.supportsEndImage ? vidEndImage : nil,
            endImageStrength: vidEndStrength,
            tiling: vidTiling,
            loraPath: vidLoraPath.isEmpty ? nil : vidLoraPath,
            loraStrength: vidLoraStrength,
            trimFirstFrames: vidTrimFirstFrames,
            customModelRepo: vidCustomRepo.isEmpty ? nil : vidCustomRepo,
            outputDirectory: videoDirectory
        )
        enqueueJob(.video(req))
    }

    private func enqueueJob(_ kind: StudioJobKind) {
        let job = StudioJob(kind: kind)
        jobs.insert(job, at: 0)
        processQueueIfNeeded()
    }

    func cancelActiveJob() {
        activeJobTask?.cancel()
        let runner = self.runner
        let vr = self.videoRunner
        Task {
            await runner.cancelCurrent()
            await vr.cancelCurrent()
        }
    }

    func removeQueuedJob(id: UUID) {
        jobs.removeAll { $0.id == id && $0.status == .queued }
    }

    func clearFinishedJobs() {
        jobs.removeAll { $0.status.isTerminal }
        try? libraryStore.saveHistory(jobs)
    }

    func retryJob(_ job: StudioJob) {
        enqueueJob(job.kind)
        showBanner("Re-queued: \(job.kind.title)")
    }

    func loadJobSettings(_ job: StudioJob) {
        switch job.kind {
        case .generate(let r):
            genCompareMode = false
            genPrompt = r.prompt
            genNegativePrompt = r.negativePrompt
            genModel = r.model
            genPreset = r.preset
            genCustomWidth = r.customWidth
            genCustomHeight = r.customHeight
            genQuantize = r.quantize
            genSteps = r.steps
            genGuidance = r.guidance
            genSeedText = r.seed.map(String.init) ?? ""
            genBatchCount = r.batchCount
            genUseSeedVR2 = r.useSeedVR2
            genFormat = r.outputFormat
            selectedTab = .generate
        case .compareModels(let r):
            genCompareMode = true
            genCompareModels = Set(r.models)
            genPrompt = r.prompt
            genNegativePrompt = r.negativePrompt
            genPreset = r.preset
            genSeedText = String(r.seed)
            selectedTab = .generate
        case .edit(let r):
            editReferenceImages = r.referenceImages
            editPrompt = r.prompt
            editModel = r.model
            editPreset = r.preset
            editSteps = r.steps
            editGuidance = r.guidance
            editSeedText = r.seed.map(String.init) ?? ""
            editUseSeedVR2 = r.useSeedVR2
            selectedTab = .edit
        case .inpaint(let r):
            inpaintSourceURL = r.sourceImage
            inpaintPrompt = r.prompt
            inpaintModel = r.model
            inpaintSteps = r.steps
            inpaintGuidance = r.guidance
            inpaintSeedText = r.seed.map(String.init) ?? ""
            selectedTab = .inpaint
        case .upscale(let r):
            upscaleInputURL = r.inputImage
            upscaleModel = r.upscalerModel
            upscaleShortSide = r.targetShortSide
            upscaleSoftness = r.softness
            selectedTab = .upscale
        case .wallpaper(let r):
            wpSceneName = r.sceneName
            wpBaseDescription = r.baseDescription
            wpModel = r.model
            wpSteps = r.steps
            wpTargetWidth = r.targetWidth
            wpTargetHeight = r.targetHeight
            wpPhaseCount = r.phaseCount
            wpDawnMood = r.dawnMood
            wpSunsetMood = r.sunsetMood
            wpNightMood = r.nightMood
            selectedTab = .wallpaper
        case .video(let r):
            vidPrompt = r.prompt
            vidNegativePrompt = r.negativePrompt
            vidModel = r.model
            vidLTXPipeline = r.ltxPipeline
            vidWanScheduler = r.wanScheduler
            vidNumFrames = r.numFrames
            vidFPS = r.fps
            vidSteps = r.steps
            vidCFGScale = r.cfgScale
            vidEnableAudio = r.enableAudio
            vidStartImage = r.startImage
            vidEndImage = r.endImage
            selectedTab = .video
        }
        showBanner("Loaded settings from history.")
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
                StudioImageCache.shared.invalidate(url: dest)
                await MainActor.run {
                    self.latestGeneratedURLs = [dest]
                    if self.selectedTab == .edit {
                        self.latestEditedURL = dest
                    } else if self.selectedTab == .upscale {
                        self.latestUpscaledURL = dest
                    }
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
            guard editReferenceImages.count < 10 else {
                showBanner("Edit supports up to 10 reference images. Clear one first.")
                return
            }
            editReferenceImages.append(url)
        }
        latestEditedURL = nil
        selectedTab = .edit
    }

    func sendToUpscale(_ url: URL) {
        upscaleInputURL = url
        latestUpscaledURL = nil
        selectedTab = .upscale
    }

    func sendToInpaint(_ url: URL) {
        inpaintSourceURL = url
        inpaintStrokes = []
        inpaintRedoStrokes = []
        inpaintInvertMask = false
        latestInpaintedURL = nil
        selectedTab = .inpaint
    }

    func extractFrameFromVideo(_ videoURL: URL) {
        let proc = processor
        let outDir = outputDirectory
        showBanner("Extracting crisp PNG frame from \(videoURL.lastPathComponent)…")
        Task.detached(priority: .userInitiated) {
            do {
                let stem = videoURL.deletingPathExtension().lastPathComponent
                let dest = outDir.appendingPathComponent("\(stem)_frame.png")
                try await proc.extractVideoFrame(from: videoURL, atSeconds: 0.25, destination: dest)
                StudioImageCache.shared.invalidate(url: dest)
                await MainActor.run {
                    self.latestGeneratedURLs = [dest]
                    self.refreshGallery()
                    self.showBanner("Saved still frame: \(dest.lastPathComponent)")
                }
            } catch {
                await MainActor.run {
                    self.showBanner("Frame extraction failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func sendToVideo(_ url: URL) {
        vidStartImage = url
        selectedTab = .video
        showBanner("Loaded \(url.lastPathComponent) as Start Frame in Video Studio.")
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

    private func purgeDeletedURL(_ url: URL) {
        StudioImageCache.shared.invalidate(url: url)
        latestGeneratedURLs.removeAll { $0 == url }
        if latestEditedURL == url { latestEditedURL = nil }
        if latestUpscaledURL == url { latestUpscaledURL = nil }
        if latestWallpaperHEIC == url { latestWallpaperHEIC = nil }
        latestWallpaperStills.removeAll { $0 == url }
        if latestVideoURL == url { latestVideoURL = nil }
        editReferenceImages.removeAll { $0 == url }
        if genInitImage == url { genInitImage = nil }
        if upscaleInputURL == url { upscaleInputURL = nil }
        if inpaintSourceURL == url { inpaintSourceURL = nil; inpaintStrokes = [] }
        if latestInpaintedURL == url { latestInpaintedURL = nil }
        latestCompareResults.removeAll { $0.url == url }
        if favoritePaths.remove(url.path) != nil { try? libraryStore.saveFavorites(favoritePaths) }
        if vidStartImage == url { vidStartImage = nil }
        if vidEndImage == url { vidEndImage = nil }
    }

    func trashGalleryItem(_ item: GalleryItem) {
        NSWorkspace.shared.recycle([item.url]) { _, error in
            Task { @MainActor in
                if let error {
                    self.showBanner("Could not move to Trash: \(error.localizedDescription)")
                } else {
                    self.galleryItems.removeAll { $0.id == item.id }
                    self.purgeDeletedURL(item.url)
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
        Task.detached(priority: .userInitiated) {
            let img = NSImage(contentsOf: url)
            await MainActor.run {
                guard let img else {
                    self.showBanner("Could not copy image (file unreadable).")
                    return
                }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([img])
                self.showBanner("Copied image to clipboard.")
            }
        }
    }

    func showBanner(_ message: String) {
        bannerTask?.cancel()
        statusBanner = message
        bannerTask = Task {
            do {
                try await Task.sleep(for: .seconds(4.5))
                guard !Task.isCancelled else { return }
                self.statusBanner = nil
            } catch {}
        }
    }

    // MARK: - Gallery Scanner

    func refreshGallery() {
        galleryScanTask?.cancel()
        isScanningGallery = true
        let outDir = outputDirectory
        let wpDir = wallpaperDirectory
        let vidDir = videoDirectory
        let proc = processor

        galleryScanTask = Task.detached(priority: .utility) {
            var collected: [GalleryItem] = []
            let fm = FileManager.default
            let imgExts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff"]
            let vidExts: Set<String> = ["mp4", "mov"]

            func scan(_ dir: URL, category: GalleryCategory) async {
                guard let enumerator = fm.enumerator(
                    at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else { return }
                let files = enumerator.compactMap { $0 as? URL }
                for f in files {
                    if Task.isCancelled { return }
                    let ext = f.pathExtension.lowercased()
                    guard let vals = try? f.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]),
                          vals.isRegularFile == true else { continue }
                    if category == .videos, vidExts.contains(ext) {
                        let vInfo = await proc.inspectVideo(at: f)
                        collected.append(GalleryItem(
                            url: f,
                            title: f.deletingPathExtension().lastPathComponent,
                            category: .videos,
                            modifiedAt: vals.contentModificationDate ?? .distantPast,
                            fileSizeBytes: Int64(vals.fileSize ?? 0),
                            pixelWidth: vInfo.width,
                            pixelHeight: vInfo.height,
                            frameCount: 1,
                            isDynamicHEIC: false,
                            isVideo: true,
                            durationSeconds: vInfo.duration > 0 ? vInfo.duration : nil,
                            metadata: MFluxMetadata()
                        ))
                    } else if category != .videos, imgExts.contains(ext) {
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
                            isVideo: false,
                            metadata: info.metadata
                        ))
                    }
                }
            }

            await scan(outDir, category: .generated)
            await scan(vidDir, category: .videos)
            await scan(wpDir, category: .wallpapers)
            guard !Task.isCancelled else { return }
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
        activeJobStartedAt = Date()
        DockProgressController.update(progress: 0.02)
        // Mark running synchronously so removeQueuedJob cannot race before the Task begins.
        jobs[nextIdx].status = .running(stage: "Starting…", progress: 0.0)
        let jobID = jobs[nextIdx].id
        let kind = jobs[nextIdx].kind
        let cacheRoot = cacheDirectory
        let hfToken = trimmedHFToken

        activeJobTask = Task {
            await executeJob(id: jobID, kind: kind, cacheRoot: cacheRoot, hfToken: hfToken)
            self.liveStepPreviewURL = nil
            self.activeJobStartedAt = nil
            self.isProcessingQueue = false
            self.activeJobTask = nil
            DockProgressController.clear()
            try? self.libraryStore.saveHistory(self.jobs)
            self.refreshGallery()
            self.refreshEnvironment()
            self.processQueueIfNeeded()
        }
    }

    private func updateJob(id: UUID, stage: String, progress: Double) {
        if let idx = jobs.firstIndex(where: { $0.id == id }) {
            guard !jobs[idx].status.isTerminal else { return }
            jobs[idx].status = .running(stage: stage, progress: progress)
            DockProgressController.update(progress: progress)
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
            case .inpaint(let req):
                outputs = try await runInpaintJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                latestInpaintedURL = outputs.first
            case .compareModels(let req):
                let pairs = try await runCompareModelsJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                latestCompareResults = pairs
                outputs = pairs.map(\.url)
                latestGeneratedURLs = outputs
            case .upscale(let req):
                outputs = try await runUpscaleJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                latestUpscaledURL = outputs.first
            case .wallpaper(let req):
                let (heic, stills) = try await runWallpaperJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                outputs = [heic]
                latestWallpaperHEIC = heic
                latestWallpaperStills = stills
            case .video(let req):
                let mp4 = try await runVideoJob(id: id, req: req, cacheRoot: cacheRoot, hfToken: hfToken)
                outputs = [mp4]
                latestVideoURL = mp4
            }
            for u in outputs { StudioImageCache.shared.invalidate(url: u) }
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].status = .completed(outputs)
                jobs[idx].durationSeconds = Date().timeIntervalSince(start)
            }
            if playCompletionSound {
                NSSound(named: NSSound.Name("Glass"))?.play()
            }
            showBanner("Completed: \(kind.title)")
        } catch {
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].durationSeconds = Date().timeIntervalSince(start)
                if isCancelledError(error) {
                    jobs[idx].status = .cancelled
                    showBanner("Cancelled: \(kind.title)")
                } else {
                    jobs[idx].status = .failed(error.localizedDescription)
                    showBanner("Failed: \(error.localizedDescription)")
                }
            }
        }
    }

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

        let args = runner.buildGenerateArguments(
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
        let stepActive = StepFlag()
        var stepHandler: (@Sendable (URL) -> Void)?
        if stepDir != nil {
            stepHandler = { url in
                guard stepActive.isActive else { return }
                Task { @MainActor in
                    if stepActive.isActive { self.liveStepPreviewURL = url }
                }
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
        stepActive.stop()
        liveStepPreviewURL = nil

        let slug = slugify(req.prompt)
        let proc = self.processor
        var outputs: [URL] = []
        for (idx, curSeed) in seeds.enumerated() {
            try Task.checkCancellation()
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
                try await Task.detached(priority: .userInitiated) {
                    try proc.resizeAndExport(
                        source: upURL,
                        destination: finalURL,
                        targetWidth: finalW,
                        targetHeight: finalH,
                        format: req.outputFormat,
                        quality: req.jpegQuality,
                        preserveMetadataFrom: rawURL
                    )
                }.value
            } else {
                try await Task.detached(priority: .userInitiated) {
                    try proc.convertImage(source: rawURL, destination: finalURL, format: req.outputFormat, quality: req.jpegQuality)
                }.value
            }
            outputs.append(finalURL)
        }
        guard !outputs.isEmpty else {
            throw EngineError.processFailed(0, "No output images were produced by \(req.model.shortName).")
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
        let args = runner.buildEditArguments(
            request: req,
            width: baseW,
            height: baseH,
            seed: seed,
            outputPath: rawURL,
            stepwiseDir: stepDir
        )

        updateJob(id: id, stage: "\(req.model.shortName) Edit", progress: 0.05)
        let stepActive = StepFlag()
        var editStepHandler: (@Sendable (URL) -> Void)?
        if stepDir != nil {
            editStepHandler = { url in
                guard stepActive.isActive else { return }
                Task { @MainActor in
                    if stepActive.isActive { self.liveStepPreviewURL = url }
                }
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
                let frac = req.useSeedVR2 ? (0.05 + p * 0.67) : (0.05 + p * 0.92)
                Task { @MainActor in self.updateJob(id: id, stage: "\(req.model.shortName) Edit", progress: frac) }
            }
        )
        stepActive.stop()
        liveStepPreviewURL = nil
        try Task.checkCancellation()

        let stem = req.referenceImages.first?.deletingPathExtension().lastPathComponent ?? "edit"
        let finalURL = req.outputDirectory.appendingPathComponent("\(slugify(stem))_edit_\(seed).\(req.outputFormat.rawValue)")
        let proc = self.processor

        if req.useSeedVR2 {
            let upURL = tempDir.appendingPathComponent("edited_up.png")
            updateJob(id: id, stage: "SeedVR2 Upscale", progress: 0.72)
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
            try await Task.detached(priority: .userInitiated) {
                try proc.resizeAndExport(
                    source: upURL,
                    destination: finalURL,
                    targetWidth: finalW,
                    targetHeight: finalH,
                    format: req.outputFormat,
                    preserveMetadataFrom: rawURL
                )
            }.value
        } else {
            try await Task.detached(priority: .userInitiated) {
                try proc.convertImage(source: rawURL, destination: finalURL, format: req.outputFormat)
            }.value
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
        try Task.checkCancellation()

        let stem = req.inputImage.deletingPathExtension().lastPathComponent
        let finalURL = req.outputDirectory.appendingPathComponent("\(slugify(stem))_upscaled_\(seed).\(req.outputFormat.rawValue)")
        let proc = self.processor
        try await Task.detached(priority: .userInitiated) {
            if let ew = req.exactWidth, let eh = req.exactHeight {
                try proc.resizeAndExport(source: rawUp, destination: finalURL, targetWidth: ew, targetHeight: eh, format: req.outputFormat, preserveMetadataFrom: req.inputImage)
            } else {
                try proc.convertImage(source: rawUp, destination: finalURL, format: req.outputFormat)
            }
        }.value
        return [finalURL]
    }

    private func runWallpaperJob(id: UUID, req: WallpaperRequest, cacheRoot: URL, hfToken: String?) async throws -> (URL, [URL]) {
        let fm = FileManager.default
        let safeScene = sanitizeSceneName(req.sceneName)
        try fm.createDirectory(at: req.wallpaperDirectory, withIntermediateDirectories: true)
        let sceneStillsDir = req.stillsDirectory.appendingPathComponent(safeScene, isDirectory: true)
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

        let proc = self.processor
        var packedFrames: [(url: URL, timeFraction: Double)] = []
        var stillURLs: [URL] = []
        var lightIdx = 1
        let darkIdx = phases.count - 1

        for (i, phase) in phases.enumerated() {
            try Task.checkCancellation()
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

            try Task.checkCancellation()
            let stillURL = sceneStillsDir.appendingPathComponent("\(safeScene) - \(phase.label).jpg")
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
                try await Task.detached(priority: .userInitiated) {
                    try proc.resizeAndExport(source: upURL, destination: stillURL, targetWidth: req.targetWidth, targetHeight: req.targetHeight, format: .jpeg, quality: 0.93, preserveMetadataFrom: phaseRaw)
                }.value
                completedUnits += 1.0
            } else {
                try await Task.detached(priority: .userInitiated) {
                    try proc.resizeAndExport(source: phaseRaw, destination: stillURL, targetWidth: req.targetWidth, targetHeight: req.targetHeight, format: .jpeg, quality: 0.93, preserveMetadataFrom: phaseRaw)
                }.value
            }
            stillURLs.append(stillURL)
            packedFrames.append((url: stillURL, timeFraction: phase.timeFraction))
        }

        try Task.checkCancellation()
        updateJob(id: id, stage: "Packing native macOS Dynamic .heic", progress: 0.96)
        let heicURL = req.wallpaperDirectory.appendingPathComponent("\(safeScene).heic")
        let framesToPack = packedFrames
        let finalLight = lightIdx
        let finalDark = darkIdx
        try await Task.detached(priority: .userInitiated) {
            try proc.buildDynamicHEIC(frames: framesToPack, lightIndex: finalLight, darkIndex: finalDark, outputURL: heicURL)
            if req.syncToSystemSettings {
                _ = try? proc.syncWallpapersToSystemSettings(wallpaperDir: req.wallpaperDirectory, reopenSettings: false)
            }
            if req.applyImmediately {
                try? proc.applyDesktopWallpaper(url: heicURL)
            }
        }.value
        return (heicURL, stillURLs)
    }

    private func runVideoJob(id: UUID, req: VideoRequest, cacheRoot: URL, hfToken: String?) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let seed = req.seed ?? Int.random(in: 1000...999_999)
        let slug = slugify(req.prompt)
        let outURL = req.outputDirectory.appendingPathComponent("\(slug)_\(req.model.rawValue)_\(seed).mp4")

        final class StageBox: @unchecked Sendable {
            private let lock = NSLock()
            var stage: String
            init(_ s: String) { self.stage = s }
            func set(_ s: String) { lock.lock(); stage = s; lock.unlock() }
            func get() -> String { lock.lock(); defer { lock.unlock() }; return stage }
        }
        let stageBox = StageBox("Starting \(req.model.shortName)…")
        updateJob(id: id, stage: stageBox.get(), progress: 0.02)

        try await videoRunner.runVideoGeneration(
            request: req,
            seed: seed,
            outputPath: outURL,
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            onStage: { stage in
                stageBox.set(stage)
                Task { @MainActor in self.updateJob(id: id, stage: stage, progress: 0.05) }
            },
            onLine: { line in
                Task { @MainActor in self.appendJobLog(id: id, line: line) }
            },
            onProgress: { p in
                let curStage = stageBox.get()
                Task { @MainActor in self.updateJob(id: id, stage: curStage, progress: max(0.05, min(0.99, p))) }
            }
        )
        return outURL
    }

    private func runInpaintJob(id: UUID, req: InpaintRequest, cacheRoot: URL, hfToken: String?) async throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_inpaint_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            try? fm.removeItem(at: tempDir)
            try? fm.removeItem(at: req.maskImage)
        }

        let proc = self.processor
        let srcInfo = proc.inspectImage(at: req.sourceImage)
        let (baseW, baseH) = AspectPreset.alignedBaseSize(targetWidth: max(512, srcInfo.width), targetHeight: max(512, srcInfo.height))
        let alignedSrc = tempDir.appendingPathComponent("src_aligned.png")
        try await Task.detached(priority: .userInitiated) {
            try proc.resizeAndExport(source: req.sourceImage, destination: alignedSrc, targetWidth: baseW, targetHeight: baseH, format: .png)
        }.value

        var alignedReq = req
        alignedReq.sourceImage = alignedSrc
        let seed = req.seed ?? Int.random(in: 1000...999_999)
        let rawOut = tempDir.appendingPathComponent("inpainted.png")
        let args = runner.buildInpaintArguments(request: alignedReq, width: baseW, height: baseH, seed: seed, outputPath: rawOut)

        updateJob(id: id, stage: "\(req.model.shortName)", progress: 0.05)
        try await runner.runInpaint(
            model: req.model,
            arguments: args,
            cacheRoot: cacheRoot,
            hfToken: hfToken,
            onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
            onProgress: { p in
                let frac = req.useSeedVR2 ? (0.05 + p * 0.67) : (0.05 + p * 0.92)
                Task { @MainActor in self.updateJob(id: id, stage: "\(req.model.shortName)", progress: frac) }
            }
        )
        try Task.checkCancellation()

        let stem = req.sourceImage.deletingPathExtension().lastPathComponent
        let finalURL = req.outputDirectory.appendingPathComponent("\(slugify(stem))_inpaint_\(seed).\(req.outputFormat.rawValue)")

        if req.useSeedVR2 {
            let upURL = tempDir.appendingPathComponent("inpainted_up.png")
            let shortSide = max(1080, min(srcInfo.width > 0 ? srcInfo.width : baseW, srcInfo.height > 0 ? srcInfo.height : baseH))
            updateJob(id: id, stage: "SeedVR2 Upscale", progress: 0.72)
            try await runner.runSeedVR2Upscale(
                upscaler: req.upscalerModel,
                quantize: req.quantize,
                inputImage: rawOut,
                targetShortSide: min(2560, shortSide),
                softness: 0.0,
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
            try await Task.detached(priority: .userInitiated) {
                try proc.convertImage(source: upURL, destination: finalURL, format: req.outputFormat)
            }.value
        } else {
            try await Task.detached(priority: .userInitiated) {
                try proc.convertImage(source: rawOut, destination: finalURL, format: req.outputFormat)
            }.value
        }
        return [finalURL]
    }

    private func runCompareModelsJob(id: UUID, req: CompareModelsRequest, cacheRoot: URL, hfToken: String?) async throws -> [(model: GenerationModel, url: URL)] {
        let fm = FileManager.default
        try fm.createDirectory(at: req.outputDirectory, withIntermediateDirectories: true)
        let tempDir = fm.temporaryDirectory.appendingPathComponent("imgflow_cmp_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let (baseW, baseH) = req.preset == .custom
            ? AspectPreset.alignedBaseSize(targetWidth: req.customWidth, targetHeight: req.customHeight)
            : req.preset.baseGenerationSize
        let slug = slugify(req.prompt)
        let proc = self.processor
        let total = Double(max(1, req.models.count))
        var results: [(model: GenerationModel, url: URL)] = []

        for (idx, model) in req.models.enumerated() {
            try Task.checkCancellation()
            let stage = "Compare (\(idx + 1)/\(req.models.count)): \(model.shortName)"
            let baseProg = Double(idx) / total
            updateJob(id: id, stage: stage, progress: max(0.02, baseProg))

            let rawURL = tempDir.appendingPathComponent("cmp_\(model.rawValue).png")
            let singleReq = GenerationRequest(
                prompt: req.prompt,
                negativePrompt: req.negativePrompt,
                model: model,
                preset: req.preset,
                customWidth: req.customWidth,
                customHeight: req.customHeight,
                quantize: req.quantize,
                steps: model.defaultSteps,
                guidance: model.defaultGuidance,
                seed: req.seed,
                batchCount: 1,
                lowRAM: req.lowRAM,
                useSeedVR2: false,
                outputFormat: req.outputFormat,
                outputDirectory: req.outputDirectory
            )
            let args = runner.buildGenerateArguments(
                request: singleReq,
                width: baseW,
                height: baseH,
                seeds: [req.seed],
                outputTemplate: rawURL.path
            )
            try await runner.runGenerate(
                model: model,
                arguments: args,
                cacheRoot: cacheRoot,
                hfToken: hfToken,
                onLine: { line in Task { @MainActor in self.appendJobLog(id: id, line: line) } },
                onProgress: { p in
                    Task { @MainActor in self.updateJob(id: id, stage: stage, progress: baseProg + (p / total)) }
                }
            )
            let finalURL = req.outputDirectory.appendingPathComponent("\(slug)_\(model.rawValue)_\(req.seed).\(req.outputFormat.rawValue)")
            try await Task.detached(priority: .userInitiated) {
                try proc.convertImage(source: rawURL, destination: finalURL, format: req.outputFormat)
            }.value
            results.append((model: model, url: finalURL))
        }
        return results
    }

    private func slugify(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let words = text.lowercased().components(separatedBy: allowed.inverted).filter { !$0.isEmpty }.prefix(5)
        let joined = words.joined(separator: "-")
        return joined.isEmpty ? "imgflow" : String(joined.prefix(44))
    }
}

private final class StepFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true
    var isActive: Bool { lock.lock(); defer { lock.unlock() }; return active }
    func stop() { lock.lock(); active = false; lock.unlock() }
}
