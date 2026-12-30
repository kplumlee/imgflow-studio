import Foundation

// MARK: - System Hardware Telemetry

public struct SystemHardwareInfo: Sendable, Equatable {
    public let chipName: String
    public let memoryGB: Int
    public let recommendedLowRAM: Bool

    public static func current() -> SystemHardwareInfo {
        let bytes = ProcessInfo.processInfo.physicalMemory
        let gb = max(8, Int((Double(bytes) / 1_073_741_824.0).rounded()))
        let brand = readSysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        return SystemHardwareInfo(
            chipName: brand,
            memoryGB: gb,
            recommendedLowRAM: gb <= 24
        )
    }

    public var summaryLabel: String {
        "\(chipName) · \(memoryGB) GB"
    }

    public func defaultQuantization() -> QuantizationLevel {
        if memoryGB >= 32 { return .q8 }
        if memoryGB >= 24 { return .q6 }
        return .q4
    }

    private static func readSysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        let utf8Bytes = buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: utf8Bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - LoRA Specification

public struct LoRASpec: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var path: String
    public var scale: Double
    public var isEnabled: Bool

    public init(id: UUID = UUID(), path: String, scale: Double = 0.8, isEnabled: Bool = true) {
        self.id = id
        self.path = path
        self.scale = scale
        self.isEnabled = isEnabled
    }

    public var displayName: String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }
}

// MARK: - Models (verified against mflux 0.25.0 mflux-capabilities)

public enum GenerationModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case flux3Klein = "flux3-image-klein"
    case flux2Klein4B = "flux2-klein-4b"
    case flux2Klein9B = "flux2-klein-9b"
    case qwenImage21 = "qwen-image-2.1"
    case qwenImage21Turbo = "qwen-image-2.1-turbo"
    case ideogram46 = "ideogram-4.6-dev"
    case krea2 = "krea-2"
    case zImageTurbo = "z-image-turbo"
    case dreamlite = "dreamlite"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .flux3Klein: return "FLUX 3 Image Klein (Flagship)"
        case .flux2Klein4B: return "FLUX.2 Klein 4B (Fast 4-Step)"
        case .flux2Klein9B: return "FLUX.2 Klein 9B"
        case .qwenImage21: return "Qwen-Image 2.1 (Precision)"
        case .qwenImage21Turbo: return "Qwen-Image 2.1 Turbo"
        case .ideogram46: return "Ideogram 4.6 (Typography & Design)"
        case .krea2: return "Krea 2 Turbo (Photorealism)"
        case .zImageTurbo: return "Z-Image Turbo (Ultra-Fast)"
        case .dreamlite: return "DreamLite (Lightweight / 16 GB)"
        }
    }

    public var shortName: String {
        switch self {
        case .flux3Klein: return "FLUX 3 Klein"
        case .flux2Klein4B: return "FLUX.2 4B"
        case .flux2Klein9B: return "FLUX.2 9B"
        case .qwenImage21: return "Qwen 2.1"
        case .qwenImage21Turbo: return "Qwen 2.1 Turbo"
        case .ideogram46: return "Ideogram 4.6"
        case .krea2: return "Krea 2"
        case .zImageTurbo: return "Z-Image Turbo"
        case .dreamlite: return "DreamLite"
        }
    }

    public var categoryTag: String {
        switch self {
        case .flux3Klein: return "Flagship"
        case .flux2Klein4B, .zImageTurbo, .qwenImage21Turbo: return "Fast"
        case .flux2Klein9B, .qwenImage21: return "High Detail"
        case .ideogram46: return "Typography"
        case .krea2: return "Photo"
        case .dreamlite: return "Light"
        }
    }

    public var summary: String {
        switch self {
        case .flux3Klein: return "Best all-round realism, lighting, text rendering, and 1–10 image editing (~10 GB Q8)."
        case .flux2Klein4B: return "Ultra-fast 4-step generation, img2img, and pixel-aligned editing (~8.6 GB Q8)."
        case .flux2Klein9B: return "Higher detail FLUX.2 tier with img2img and multi-image editing (~14 GB Q8)."
        case .qwenImage21: return "Complex scenes, negative prompts, guidance, img2img & editing (Apache 2.0, ~18 GB)."
        case .qwenImage21Turbo: return "Fast 8-step Qwen 2.1 with negative prompts and img2img (Apache 2.0)."
        case .ideogram46: return "Industry-leading poster typography, logos, graphic layout, and reference editing."
        case .krea2: return "Studio photorealism with guidance, img2img, LoRA, and tiled VAE decoding."
        case .zImageTurbo: return "Ultra-fast 9-step photorealistic drafts with img2img and LoRA (Apache 2.0)."
        case .dreamlite: return "Compact fast generator & editor tailored for 16–24 GB Apple Silicon Macs."
        }
    }

    public var generateExecutable: String {
        switch self {
        case .flux3Klein: return "mflux-generate-flux3"
        case .flux2Klein4B, .flux2Klein9B: return "mflux-generate-flux2"
        case .qwenImage21, .qwenImage21Turbo: return "mflux-generate-qwen-2.1"
        case .ideogram46: return "mflux-generate-ideogram4.6"
        case .krea2: return "mflux-generate-krea2"
        case .zImageTurbo: return "mflux-generate-z-image-turbo"
        case .dreamlite: return "mflux-generate-dreamlite"
        }
    }

    public var editExecutable: String? {
        switch self {
        case .flux3Klein: return "mflux-generate-flux3-edit"
        case .flux2Klein4B, .flux2Klein9B: return "mflux-generate-flux2-edit"
        case .qwenImage21, .qwenImage21Turbo: return "mflux-generate-qwen-2.1-edit"
        case .ideogram46: return "mflux-generate-ideogram4.6-edit"
        case .dreamlite: return "mflux-generate-dreamlite-edit"
        case .krea2, .zImageTurbo: return nil
        }
    }

    public var supportsEdit: Bool { editExecutable != nil }

    /// Exact CLI capability flags verified via `mflux-capabilities --format json` (mflux 0.25.0).
    public var supportsNegativePrompt: Bool {
        switch self {
        case .qwenImage21, .qwenImage21Turbo: return true
        default: return false
        }
    }

    public var supportsGuidance: Bool {
        switch self {
        case .qwenImage21, .qwenImage21Turbo, .krea2, .dreamlite: return true
        default: return false
        }
    }

    public var supportsEditGuidance: Bool {
        switch self {
        case .qwenImage21, .qwenImage21Turbo, .dreamlite: return true
        default: return false
        }
    }

    public var supportsLoRA: Bool {
        switch self {
        case .flux3Klein, .flux2Klein4B, .flux2Klein9B, .qwenImage21, .qwenImage21Turbo, .krea2, .zImageTurbo: return true
        case .ideogram46, .dreamlite: return false
        }
    }

    public var supportsImg2Img: Bool {
        switch self {
        case .flux2Klein4B, .flux2Klein9B, .qwenImage21, .qwenImage21Turbo, .krea2, .zImageTurbo: return true
        case .flux3Klein, .ideogram46, .dreamlite: return false
        }
    }

    public var supportsVAETiling: Bool {
        self == .krea2
    }

    public var defaultSteps: Int {
        switch self {
        case .flux3Klein: return 16
        case .flux2Klein4B: return 4
        case .flux2Klein9B: return 4
        case .qwenImage21: return 20
        case .qwenImage21Turbo: return 8
        case .ideogram46: return 24
        case .krea2: return 8
        case .zImageTurbo: return 9
        case .dreamlite: return 16
        }
    }

    public var defaultGuidance: Double {
        switch self {
        case .qwenImage21, .qwenImage21Turbo: return 4.0
        case .krea2: return 3.5
        case .dreamlite: return 3.5
        default: return 1.0
        }
    }

    public var recommendedMinRAMGB: Int {
        switch self {
        case .dreamlite, .zImageTurbo, .flux2Klein4B: return 16
        case .flux3Klein, .krea2: return 24
        case .flux2Klein9B, .qwenImage21, .qwenImage21Turbo, .ideogram46: return 32
        }
    }

    public var cacheMatchTokens: [String] {
        switch self {
        case .flux3Klein: return ["flux-3-image-klein"]
        case .flux2Klein4B: return ["flux2-klein-4b", "FLUX.2-klein-4B"]
        case .flux2Klein9B: return ["flux2-klein-9b", "FLUX.2-klein-9B"]
        case .qwenImage21: return ["Qwen-Image-2.1--", "qwen-image-2.1-mflux", "models--Qwen--Qwen-Image-2.1"]
        case .qwenImage21Turbo: return ["Qwen-Image-2.1-Turbo", "qwen-image-2.1-turbo"]
        case .ideogram46: return ["Ideogram-4.6", "ideogram-4.6"]
        case .krea2: return ["Krea-2", "krea-2-turbo"]
        case .zImageTurbo: return ["Z-Image-Turbo", "z-image-turbo"]
        case .dreamlite: return ["DreamLite", "dreamlite"]
        }
    }

    /// Matches a model name string found inside mflux EXIF metadata back to a known GenerationModel (longest match first so `qwen-image-2.1-turbo` wins over `qwen-image-2.1`).
    public static func fromMetadataString(_ raw: String?) -> GenerationModel? {
        guard let raw = raw?.lowercased(), !raw.isEmpty else { return nil }
        let ordered = allCases.sorted { $0.rawValue.count > $1.rawValue.count }
        for m in ordered {
            if raw.contains(m.rawValue.lowercased()) { return m }
        }
        for m in ordered {
            let exclude = m == .qwenImage21 ? ["turbo"] : []
            if m.cacheMatchTokens.contains(where: { raw.contains($0.lowercased()) }) &&
               !exclude.contains(where: { raw.contains($0) }) {
                return m
            }
        }
        return nil
    }
}

public enum UpscalerModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case seedvr2_7b = "seedvr2-7b"
    case seedvr2_3b = "seedvr2-3b"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .seedvr2_7b: return "SeedVR2-7B (Flagship Diffusion)"
        case .seedvr2_3b: return "SeedVR2-3B (Lighter / 16–24 GB)"
        }
    }

    public var recommendedMinRAMGB: Int {
        switch self {
        case .seedvr2_7b: return 32
        case .seedvr2_3b: return 16
        }
    }

    public var cacheMatchTokens: [String] {
        switch self {
        case .seedvr2_7b: return ["SeedVR2_comfyUI", "SeedVR2-7B", "seedvr2-7b"]
        case .seedvr2_3b: return ["SeedVR2_comfyUI", "SeedVR2-3B", "seedvr2-3b"]
        }
    }
}

public enum QuantizationLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case bf16 = "bf16"
    case q8 = "8"
    case q6 = "6"
    case q5 = "5"
    case q4 = "4"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bf16: return "Full Precision (bf16 · Max RAM)"
        case .q8: return "8-bit (Flagship Quality)"
        case .q6: return "6-bit (Balanced)"
        case .q5: return "5-bit (Compact)"
        case .q4: return "4-bit (Fast / 16 GB Macs)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .bf16: return "BF16"
        case .q8: return "8-bit"
        case .q6: return "6-bit"
        case .q5: return "5-bit"
        case .q4: return "4-bit"
        }
    }
}

public enum OutputImageFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case png = "png"
    case jpeg = "jpg"
    case heic = "heic"
    case tiff = "tiff"

    public var id: String { rawValue }
    public var displayName: String { rawValue.uppercased() }
}

public enum AspectPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case square1x1 = "1:1"
    case wide16x9 = "16:9"
    case portrait9x16 = "9:16"
    case photo3x2 = "3:2"
    case portrait4x5 = "4:5"
    case classic4x3 = "4:3"
    case ultrawide21x9 = "21:9"
    case superUltrawide32x9 = "32:9"
    case custom = "Custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .square1x1: return "1:1 Square (2048×2048)"
        case .wide16x9: return "16:9 4K Widescreen (3840×2160)"
        case .portrait9x16: return "9:16 Vertical / Story (1440×2560)"
        case .photo3x2: return "3:2 Photography (3072×2048)"
        case .portrait4x5: return "4:5 Social Portrait (1920×2400)"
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
        case .portrait4x5: return (896, 1120)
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
        case .portrait4x5: return (1920, 2400)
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
        case .portrait4x5: return 1920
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

// MARK: - Requests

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
    public var loras: [LoRASpec]
    public var initImage: URL?
    public var initImageStrength: Double
    public var lowRAM: Bool
    public var liveStepPreview: Bool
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
        loras: [LoRASpec] = [],
        initImage: URL? = nil,
        initImageStrength: Double = 0.65,
        lowRAM: Bool = false,
        liveStepPreview: Bool = false,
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
        self.loras = loras
        self.initImage = initImage
        self.initImageStrength = initImageStrength
        self.lowRAM = lowRAM
        self.liveStepPreview = liveStepPreview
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
    public var model: GenerationModel
    public var preset: AspectPreset
    public var customWidth: Int
    public var customHeight: Int
    public var quantize: QuantizationLevel
    public var steps: Int
    public var guidance: Double
    public var seed: Int?
    public var loras: [LoRASpec]
    public var lowRAM: Bool
    public var liveStepPreview: Bool
    public var useSeedVR2: Bool
    public var upscalerModel: UpscalerModel
    public var seedVR2Resolution: Int
    public var seedVR2Softness: Double
    public var outputFormat: OutputImageFormat
    public var outputDirectory: URL

    public init(
        referenceImages: [URL],
        prompt: String,
        model: GenerationModel = .flux3Klein,
        preset: AspectPreset = .wide16x9,
        customWidth: Int = 2048,
        customHeight: Int = 1152,
        quantize: QuantizationLevel = .q8,
        steps: Int = 16,
        guidance: Double = 4.0,
        seed: Int? = nil,
        loras: [LoRASpec] = [],
        lowRAM: Bool = false,
        liveStepPreview: Bool = false,
        useSeedVR2: Bool = true,
        upscalerModel: UpscalerModel = .seedvr2_7b,
        seedVR2Resolution: Int = 1472,
        seedVR2Softness: Double = 0.0,
        outputFormat: OutputImageFormat = .png,
        outputDirectory: URL
    ) {
        self.referenceImages = referenceImages
        self.prompt = prompt
        self.model = model
        self.preset = preset
        self.customWidth = customWidth
        self.customHeight = customHeight
        self.quantize = quantize
        self.steps = steps
        self.guidance = guidance
        self.seed = seed
        self.loras = loras
        self.lowRAM = lowRAM
        self.liveStepPreview = liveStepPreview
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
    public var lowRAM: Bool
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
        lowRAM: Bool = false,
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
        self.lowRAM = lowRAM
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
    public var lowRAM: Bool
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
        lowRAM: Bool = false,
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
        self.lowRAM = lowRAM
        self.useSeedVR2 = useSeedVR2
        self.upscalerModel = upscalerModel
        self.seed = seed
        self.wallpaperDirectory = wallpaperDirectory
        self.stillsDirectory = stillsDirectory
        self.applyImmediately = applyImmediately
        self.syncToSystemSettings = syncToSystemSettings
    }
}

public enum StudioJobKind: Sendable, Codable {
    case generate(GenerationRequest)
    case edit(EditRequest)
    case inpaint(InpaintRequest)
    case compareModels(CompareModelsRequest)
    case upscale(UpscaleRequest)
    case wallpaper(WallpaperRequest)
    case video(VideoRequest)

    public var title: String {
        switch self {
        case .generate(let r): return "Generate: \(r.prompt.prefix(46))"
        case .edit(let r): return "Edit: \(r.prompt.prefix(46))"
        case .inpaint(let r): return "Inpaint (\(r.model.shortName)): \(r.prompt.prefix(36))"
        case .compareModels(let r): return "Compare \(r.models.count) Models: \(r.prompt.prefix(32))"
        case .upscale(let r): return "Upscale: \(r.inputImage.lastPathComponent)"
        case .wallpaper(let r): return "24H Wallpaper: \(r.sceneName)"
        case .video(let r): return "Video (\(r.model.shortName)): \(r.prompt.prefix(40))"
        }
    }

    public var badge: String {
        switch self {
        case .generate: return "Generate"
        case .edit: return "Edit"
        case .inpaint: return "Inpaint"
        case .compareModels: return "Compare"
        case .upscale: return "SeedVR2"
        case .wallpaper: return "24H HEIC"
        case .video: return "Video"
        }
    }
}

public enum JobStatus: Equatable, Sendable, Codable {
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

public struct StudioJob: Identifiable, Sendable, Codable {
    public let id: UUID
    public let createdAt: Date
    public let kind: StudioJobKind
    public var status: JobStatus
    public var durationSeconds: Double?
    public var logTail: [String]

    public init(id: UUID = UUID(), createdAt: Date = Date(), kind: StudioJobKind, status: JobStatus = .queued) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.status = status
        self.durationSeconds = nil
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
    public let isVideo: Bool
    public let durationSeconds: Double?
    public let metadata: MFluxMetadata

    public var embeddedPrompt: String? { metadata.prompt }
    public var embeddedModel: String? { metadata.model }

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
        isVideo: Bool = false,
        durationSeconds: Double? = nil,
        metadata: MFluxMetadata = MFluxMetadata()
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
        self.isVideo = isVideo
        self.durationSeconds = durationSeconds
        self.metadata = metadata
    }
}

public enum GalleryCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case favorites = "★ Favorites"
    case generated = "AI Studio"
    case videos = "Videos"
    case wallpapers = "24H Wallpapers"

    public var id: String { rawValue }
}

public enum GallerySortOrder: String, CaseIterable, Identifiable, Sendable {
    case newest = "Newest"
    case oldest = "Oldest"
    case nameAZ = "Name A–Z"
    case largest = "Largest"

    public var id: String { rawValue }
}

public struct MFluxMetadata: Hashable, Codable, Sendable {
    public let prompt: String?
    public let negativePrompt: String?
    public let seed: Int?
    public let steps: Int?
    public let guidance: Double?
    public let model: String?
    public let quantize: String?

    public init(
        prompt: String? = nil,
        negativePrompt: String? = nil,
        seed: Int? = nil,
        steps: Int? = nil,
        guidance: Double? = nil,
        model: String? = nil,
        quantize: String? = nil
    ) {
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.seed = seed
        self.steps = steps
        self.guidance = guidance
        self.model = model
        self.quantize = quantize
    }
}

public struct DynamicFrameInfo: Identifiable, Hashable, Sendable {
    public let id: Int
    public let index: Int
    public let timeFraction: Double

    public init(index: Int, timeFraction: Double) {
        self.id = index
        self.index = index
        self.timeFraction = timeFraction
    }

    public var formattedClockTime: String {
        let totalMinutes = Int((timeFraction * 24.0 * 60.0).rounded()) % (24 * 60)
        let h = totalMinutes / 60
        let m = totalMinutes % 60
        return String(format: "%02d:%02d", h, m)
    }

    public var phaseLabel: String {
        switch timeFraction {
        case 0.16..<0.31: return "Dawn"
        case 0.31..<0.41: return "Morning"
        case 0.41..<0.66: return "Midday"
        case 0.66..<0.79: return "Golden Hour"
        case 0.79..<0.86: return "Twilight"
        default: return "Night"
        }
    }
}
