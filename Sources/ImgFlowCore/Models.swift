import Foundation

public enum GenerationModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case flux3Klein = "flux3-image-klein"
    case flux2Klein4B = "flux2-klein-4b"
    case flux2Klein9B = "flux2-klein-9b"
    case qwenImage21 = "qwen-image-2.1"
    case zImageTurbo = "z-image-turbo"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .flux3Klein: return "FLUX 3 Image Klein (Flagship)"
        case .flux2Klein4B: return "FLUX.2 Klein 4B (Fast)"
        case .flux2Klein9B: return "FLUX.2 Klein 9B"
        case .qwenImage21: return "Qwen-Image 2.1"
        case .zImageTurbo: return "Z-Image Turbo (Ultra-Fast)"
        }
    }

    public var shortName: String {
        switch self {
        case .flux3Klein: return "FLUX 3 Klein"
        case .flux2Klein4B: return "FLUX.2 4B"
        case .flux2Klein9B: return "FLUX.2 9B"
        case .qwenImage21: return "Qwen 2.1"
        case .zImageTurbo: return "Z-Image Turbo"
        }
    }

    public var summary: String {
        switch self {
        case .flux3Klein: return "Best realism, lighting, text rendering, and 1–10 image editing (~10 GB Q8)."
        case .flux2Klein4B: return "4-step fast generation and clean pixel-aligned editing (~8.6 GB Q8)."
        case .flux2Klein9B: return "Higher detail FLUX.2 tier; requires Hugging Face token if gated."
        case .qwenImage21: return "Strong complex prompt adherence & world knowledge, Apache 2.0 (~18 GB)."
        case .zImageTurbo: return "Ultra-fast 8-step photorealistic drafts, Apache 2.0."
        }
    }

    public var generateExecutable: String {
        switch self {
        case .flux3Klein: return "mflux-generate-flux3"
        case .flux2Klein4B, .flux2Klein9B: return "mflux-generate-flux2"
        case .qwenImage21: return "mflux-generate-qwen-2.1"
        case .zImageTurbo: return "mflux-generate-z-image-turbo"
        }
    }

    public var editExecutable: String? {
        switch self {
        case .flux3Klein: return "mflux-generate-flux3-edit"
        case .flux2Klein4B, .flux2Klein9B: return "mflux-generate-flux2-edit"
        case .qwenImage21: return "mflux-generate-qwen-2.1-edit"
        case .zImageTurbo: return nil
        }
    }

    public var supportsEdit: Bool { editExecutable != nil }

    public var defaultSteps: Int {
        switch self {
        case .flux3Klein: return 16
        case .flux2Klein4B: return 4
        case .flux2Klein9B: return 4
        case .qwenImage21: return 20
        case .zImageTurbo: return 9
        }
    }

    public var supportsGuidance: Bool {
        switch self {
        case .flux3Klein: return false
        case .flux2Klein4B, .flux2Klein9B, .qwenImage21, .zImageTurbo: return true
        }
    }

    public var defaultGuidance: Double {
        switch self {
        case .flux3Klein: return 1.0
        case .flux2Klein4B, .flux2Klein9B: return 1.0
        case .qwenImage21: return 4.0
        case .zImageTurbo: return 1.0
        }
    }

    public var cacheMatchTokens: [String] {
        switch self {
        case .flux3Klein: return ["flux-3-image-klein"]
        case .flux2Klein4B: return ["flux2-klein-4b", "FLUX.2-klein-4B"]
        case .flux2Klein9B: return ["flux2-klein-9b", "FLUX.2-klein-9B"]
        case .qwenImage21: return ["Qwen-Image-2.1", "qwen-image-2.1"]
        case .zImageTurbo: return ["Z-Image-Turbo", "z-image-turbo"]
        }
    }

    public var gatedNote: String? {
        switch self {
        case .flux2Klein9B: return "May require HF token for non-quantized weights"
        default: return nil
        }
    }
}

public enum UpscalerModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case seedvr2_7b = "seedvr2-7b"
    case seedvr2_3b = "seedvr2-3b"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .seedvr2_7b: return "SeedVR2-7B (Flagship Diffusion)"
        case .seedvr2_3b: return "SeedVR2-3B (Lighter / 16–24 GB Macs)"
        }
    }

    public var cacheMatchTokens: [String] {
        switch self {
        case .seedvr2_7b: return ["SeedVR2_comfyUI", "SeedVR2-7B"]
        case .seedvr2_3b: return ["SeedVR2_comfyUI", "SeedVR2-3B"]
        }
    }
}

public enum QuantizationLevel: Int, CaseIterable, Identifiable, Codable, Sendable {
    case q8 = 8
    case q6 = 6
    case q4 = 4

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .q8: return "8-bit (Highest Quality)"
        case .q6: return "6-bit (Balanced)"
        case .q4: return "4-bit (Fast / Low RAM)"
        }
    }
}

public enum OutputImageFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case png = "png"
    case jpeg = "jpg"
    case heic = "heic"

    public var id: String { rawValue }
    public var displayName: String { rawValue.uppercased() }
}

public enum AspectPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case square1x1 = "1:1"
    case wide16x9 = "16:9"
    case portrait9x16 = "9:16"
    case photo3x2 = "3:2"
    case classic4x3 = "4:3"
    case ultrawide21x9 = "21:9"
    case superUltrawide32x9 = "32:9"
    case custom = "Custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .square1x1: return "1:1 Square (2048×2048)"
        case .wide16x9: return "16:9 4K Widescreen (3840×2160)"
        case .portrait9x16: return "9:16 Phone / Vertical (1440×2560)"
        case .photo3x2: return "3:2 Photography (3072×2048)"
        case .classic4x3: return "4:3 Classic (2560×1920)"
        case .ultrawide21x9: return "21:9 Ultrawide (3440×1440)"
        case .superUltrawide32x9: return "32:9 Super-Ultrawide (5120×1440)"
        case .custom: return "Custom Size"
        }
    }

    public var baseGenerationSize: (width: Int, height: Int) {
        switch self {
        case .square1x1: return (1024, 1024)
        case .wide16x9: return (1344, 768)
        case .portrait9x16: return (768, 1344)
        case .photo3x2: return (1248, 832)
        case .classic4x3: return (1152, 896)
        case .ultrawide21x9: return (1536, 640)
        case .superUltrawide32x9: return (1792, 512)
        case .custom: return (1024, 1024)
        }
    }

    public var targetUpscaledSize: (width: Int, height: Int) {
        switch self {
        case .square1x1: return (2048, 2048)
        case .wide16x9: return (3840, 2160)
        case .portrait9x16: return (1440, 2560)
        case .photo3x2: return (3072, 2048)
        case .classic4x3: return (2560, 1920)
        case .ultrawide21x9: return (3440, 1440)
        case .superUltrawide32x9: return (5120, 1440)
        case .custom: return (2048, 2048)
        }
    }

    public var seedVR2ShortSide: Int {
        switch self {
        case .square1x1: return 2048
        case .wide16x9: return 2176
        case .portrait9x16: return 1472
        case .photo3x2: return 2048
        case .classic4x3: return 1920
        case .ultrawide21x9: return 1472
        case .superUltrawide32x9: return 1472
        case .custom: return 1472
        }
    }

    /// Rounds custom width/height to valid multiples of 16 for diffusion models.
    public static func alignedBaseSize(targetWidth: Int, targetHeight: Int, maxPixels: Int = 1_048_576) -> (width: Int, height: Int) {
        let w = max(256, Double(targetWidth))
        let h = max(256, Double(targetHeight))
        let ratio = w / h
        let area = min(w * h, Double(maxPixels))
        let rawH = sqrt(area / ratio)
        let rawW = rawH * ratio
        let alignedW = max(256, Int((rawW / 16.0).rounded()) * 16)
        let alignedH = max(256, Int((rawH / 16.0).rounded()) * 16)
        return (alignedW, alignedH)
    }
}

public enum WallpaperPhaseCount: Int, CaseIterable, Identifiable, Codable, Sendable {
    case four = 4
    case six = 6

    public var id: Int { rawValue }
    public var displayName: String {
        switch self {
        case .four: return "4 Phases (Dawn, Day, Sunset, Night)"
        case .six: return "6 Phases (Dawn, Morning, Day, Golden, Twilight, Night)"
        }
    }
}

public struct WallpaperPhaseSpec: Sendable, Codable, Equatable {
    public let label: String
    public let timeFraction: Double
    public let isDayBase: Bool
    public let moodPrompt: String

    public init(label: String, timeFraction: Double, isDayBase: Bool, moodPrompt: String) {
        self.label = label
        self.timeFraction = timeFraction
        self.isDayBase = isDayBase
        self.moodPrompt = moodPrompt
    }
}

public enum WallpaperStyleTemplate: String, CaseIterable, Identifiable, Sendable {
    case naturalLandscape = "Nature / Landscape"
    case spaceSciFi = "Space & Sci-Fi"
    case citySkyline = "City Skyline"
    case luxuryTexture = "Luxury Texture / Material"
    case abstract3D = "Abstract 3D / Glass"

    public var id: String { rawValue }

    public var defaultDawn: String {
        switch self {
        case .naturalLandscape: return "serene early dawn sunrise, soft pastel pink, peach, and pale gold horizon glow, cool lavender-blue upper sky, gentle morning mist"
        case .spaceSciFi: return "dramatic planetary dawn with low pale gold and cool aqua sunlight casting crisp long shadows across the horizon"
        case .citySkyline: return "crisp serene dawn with soft pastel rose-gold sunrise light catching glass towers and waterfront mist"
        case .luxuryTexture: return "soft cool silver-rose morning raking studio light gliding across the surface texture with delicate long shadows"
        case .abstract3D: return "clean ethereal pastel rose, pearl, and pale cyan morning light washing smoothly across the forms"
        }
    }

    public var defaultSunset: String {
        switch self {
        case .naturalLandscape: return "dramatic golden-hour sunset, fiery amber, burnt orange, crimson, and magenta clouds, warm glowing rim light and golden reflections"
        case .spaceSciFi: return "fiery amber-copper cosmic twilight with warm glowing orange-gold reflected rim light across the landscape and sky"
        case .citySkyline: return "blazing fiery orange, magenta, and purple golden-hour sunset reflecting vividly across buildings and water as warm city lights turn on"
        case .luxuryTexture: return "dramatic warm molten amber and copper golden-hour raking side light catching every micro-ridge and bevel"
        case .abstract3D: return "vivid warm tangerine, magenta, and molten gold golden-hour illumination with glowing translucent highlights"
        }
    }

    public var defaultNight: String {
        switch self {
        case .naturalLandscape: return "crisp starry night under a deep indigo sky filled with the glowing Milky Way and thousands of stars, cool silver moonlight illuminating the terrain"
        case .spaceSciFi: return "breathtaking deep-space night with a blazing Milky Way and vivid stars overhead, cool celestial starlight and subtle glowing highlights"
        case .citySkyline: return "dazzling crisp starry night under a deep indigo sky with millions of glowing white, gold, and warm architectural city lights reflecting cleanly across the water"
        case .luxuryTexture: return "sleek deep obsidian dark-mode nocturnal lighting with subtle cool electric-blue and silver rim highlights tracing the contours against velvety shadows"
        case .abstract3D: return "ultra-sleek OLED midnight dark-mode lighting with deep charcoal-indigo shadows and subtle luminous cyan, violet, and silver edge glow"
        }
    }
}

public struct GenerationRequest: Sendable, Codable {
    public var prompt: String
    public var negativePrompt: String
    public var model: GenerationModel
    public var preset: AspectPreset
    public var customWidth: Int
    public var customHeight: Int
    public var quantize: QuantizationLevel
    public var steps: Int
    public var guidance: Double
    public var seed: Int?
    public var batchCount: Int
    public var loraPath: String?
    public var loraScale: Double
    public var useSeedVR2: Bool
    public var upscalerModel: UpscalerModel
    public var seedVR2Resolution: Int
    public var seedVR2Softness: Double
    public var outputFormat: OutputImageFormat
    public var jpegQuality: Double
    public var outputDirectory: URL

    public init(
        prompt: String,
        negativePrompt: String = "",
        model: GenerationModel = .flux3Klein,
        preset: AspectPreset = .wide16x9,
        customWidth: Int = 2048,
        customHeight: Int = 1152,
        quantize: QuantizationLevel = .q8,
        steps: Int = 16,
        guidance: Double = 1.0,
        seed: Int? = nil,
        batchCount: Int = 1,
        loraPath: String? = nil,
        loraScale: Double = 0.8,
        useSeedVR2: Bool = true,
        upscalerModel: UpscalerModel = .seedvr2_7b,
        seedVR2Resolution: Int = 1472,
        seedVR2Softness: Double = 0.0,
        outputFormat: OutputImageFormat = .png,
        jpegQuality: Double = 0.94,
        outputDirectory: URL
    ) {
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.model = model
        self.preset = preset
        self.customWidth = customWidth
        self.customHeight = customHeight
        self.quantize = quantize
        self.steps = steps
        self.guidance = guidance
        self.seed = seed
        self.batchCount = batchCount
        self.loraPath = loraPath
        self.loraScale = loraScale
        self.useSeedVR2 = useSeedVR2
        self.upscalerModel = upscalerModel
        self.seedVR2Resolution = seedVR2Resolution
        self.seedVR2Softness = seedVR2Softness
        self.outputFormat = outputFormat
        self.jpegQuality = jpegQuality
        self.outputDirectory = outputDirectory
    }
}

public struct EditRequest: Sendable, Codable {
    public var referenceImages: [URL]
    public var prompt: String
    public var negativePrompt: String
    public var model: GenerationModel
    public var preset: AspectPreset
    public var customWidth: Int
    public var customHeight: Int
    public var quantize: QuantizationLevel
    public var steps: Int
    public var seed: Int?
    public var useSeedVR2: Bool
    public var upscalerModel: UpscalerModel
    public var seedVR2Resolution: Int
    public var seedVR2Softness: Double
    public var outputFormat: OutputImageFormat
    public var outputDirectory: URL

    public init(
        referenceImages: [URL],
        prompt: String,
        negativePrompt: String = "",
        model: GenerationModel = .flux3Klein,
        preset: AspectPreset = .wide16x9,
        customWidth: Int = 2048,
        customHeight: Int = 1152,
        quantize: QuantizationLevel = .q8,
        steps: Int = 16,
        seed: Int? = nil,
        useSeedVR2: Bool = true,
        upscalerModel: UpscalerModel = .seedvr2_7b,
        seedVR2Resolution: Int = 1472,
        seedVR2Softness: Double = 0.0,
        outputFormat: OutputImageFormat = .png,
        outputDirectory: URL
    ) {
        self.referenceImages = referenceImages
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.model = model
        self.preset = preset
        self.customWidth = customWidth
        self.customHeight = customHeight
        self.quantize = quantize
        self.steps = steps
        self.seed = seed
        self.useSeedVR2 = useSeedVR2
        self.upscalerModel = upscalerModel
        self.seedVR2Resolution = seedVR2Resolution
        self.seedVR2Softness = seedVR2Softness
        self.outputFormat = outputFormat
        self.outputDirectory = outputDirectory
    }
}

public struct UpscaleRequest: Sendable, Codable {
    public var inputImage: URL
    public var upscalerModel: UpscalerModel
    public var quantize: QuantizationLevel
    public var targetShortSide: Int
    public var softness: Double
    public var exactWidth: Int?
    public var exactHeight: Int?
    public var seed: Int?
    public var outputFormat: OutputImageFormat
    public var outputDirectory: URL

    public init(
        inputImage: URL,
        upscalerModel: UpscalerModel = .seedvr2_7b,
        quantize: QuantizationLevel = .q8,
        targetShortSide: Int = 1472,
        softness: Double = 0.0,
        exactWidth: Int? = nil,
        exactHeight: Int? = nil,
        seed: Int? = nil,
        outputFormat: OutputImageFormat = .png,
        outputDirectory: URL
    ) {
        self.inputImage = inputImage
        self.upscalerModel = upscalerModel
        self.quantize = quantize
        self.targetShortSide = targetShortSide
        self.softness = softness
        self.exactWidth = exactWidth
        self.exactHeight = exactHeight
        self.seed = seed
        self.outputFormat = outputFormat
        self.outputDirectory = outputDirectory
    }
}

public struct WallpaperRequest: Sendable, Codable {
    public var sceneName: String
    public var baseDescription: String
    public var model: GenerationModel
    public var quantize: QuantizationLevel
    public var steps: Int
    public var targetWidth: Int
    public var targetHeight: Int
    public var phaseCount: WallpaperPhaseCount
    public var dawnMood: String
    public var sunsetMood: String
    public var nightMood: String
    public var useSeedVR2: Bool
    public var upscalerModel: UpscalerModel
    public var seed: Int?
    public var wallpaperDirectory: URL
    public var stillsDirectory: URL
    public var applyImmediately: Bool
    public var syncToSystemSettings: Bool

    public init(
        sceneName: String,
        baseDescription: String,
        model: GenerationModel = .flux3Klein,
        quantize: QuantizationLevel = .q8,
        steps: Int = 16,
        targetWidth: Int = 5120,
        targetHeight: Int = 1440,
        phaseCount: WallpaperPhaseCount = .four,
        dawnMood: String,
        sunsetMood: String,
        nightMood: String,
        useSeedVR2: Bool = true,
        upscalerModel: UpscalerModel = .seedvr2_7b,
        seed: Int? = nil,
        wallpaperDirectory: URL,
        stillsDirectory: URL,
        applyImmediately: Bool = false,
        syncToSystemSettings: Bool = true
    ) {
        self.sceneName = sceneName
        self.baseDescription = baseDescription
        self.model = model
        self.quantize = quantize
        self.steps = steps
        self.targetWidth = targetWidth
        self.targetHeight = targetHeight
        self.phaseCount = phaseCount
        self.dawnMood = dawnMood
        self.sunsetMood = sunsetMood
        self.nightMood = nightMood
        self.useSeedVR2 = useSeedVR2
        self.upscalerModel = upscalerModel
        self.seed = seed
        self.wallpaperDirectory = wallpaperDirectory
        self.stillsDirectory = stillsDirectory
        self.applyImmediately = applyImmediately
        self.syncToSystemSettings = syncToSystemSettings
    }
}

public enum StudioJobKind: Sendable {
    case generate(GenerationRequest)
    case edit(EditRequest)
    case upscale(UpscaleRequest)
    case wallpaper(WallpaperRequest)

    public var title: String {
        switch self {
        case .generate(let r): return "Generate: \(r.prompt.prefix(42))"
        case .edit(let r): return "Edit: \(r.prompt.prefix(42))"
        case .upscale(let r): return "Upscale: \(r.inputImage.lastPathComponent)"
        case .wallpaper(let r): return "24H Wallpaper: \(r.sceneName)"
        }
    }

    public var badge: String {
        switch self {
        case .generate: return "Generate"
        case .edit: return "Edit"
        case .upscale: return "SeedVR2"
        case .wallpaper: return "24H HEIC"
        }
    }
}

public enum JobStatus: Equatable, Sendable {
    case queued
    case running(stage: String, progress: Double)
    case completed([URL])
    case failed(String)
    case cancelled

    public var isTerminal: Bool {
        switch self {
        case .completed, .failed, .cancelled: return true
        case .queued, .running: return false
        }
    }
}

public struct StudioJob: Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let kind: StudioJobKind
    public var status: JobStatus
    public var logTail: [String]

    public init(id: UUID = UUID(), createdAt: Date = Date(), kind: StudioJobKind, status: JobStatus = .queued) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.status = status
        self.logTail = []
    }
}

public struct GalleryItem: Identifiable, Hashable, Sendable {
    public let id: URL
    public let url: URL
    public let title: String
    public let category: GalleryCategory
    public let modifiedAt: Date
    public let fileSizeBytes: Int64
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let frameCount: Int
    public let isDynamicHEIC: Bool
    public let embeddedPrompt: String?
    public let embeddedSeed: Int?
    public let embeddedModel: String?

    public init(
        url: URL,
        title: String,
        category: GalleryCategory,
        modifiedAt: Date,
        fileSizeBytes: Int64,
        pixelWidth: Int,
        pixelHeight: Int,
        frameCount: Int,
        isDynamicHEIC: Bool,
        embeddedPrompt: String? = nil,
        embeddedSeed: Int? = nil,
        embeddedModel: String? = nil
    ) {
        self.id = url
        self.url = url
        self.title = title
        self.category = category
        self.modifiedAt = modifiedAt
        self.fileSizeBytes = fileSizeBytes
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.frameCount = frameCount
        self.isDynamicHEIC = isDynamicHEIC
        self.embeddedPrompt = embeddedPrompt
        self.embeddedSeed = embeddedSeed
        self.embeddedModel = embeddedModel
    }
}

public enum GalleryCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case generated = "AI Studio"
    case wallpapers = "24H Wallpapers"

    public var id: String { rawValue }
}

public struct MFluxMetadata: Sendable {
    public let prompt: String?
    public let seed: Int?
    public let model: String?
}
