import Foundation

// MARK: - Video Models (verified against Blaizzy/mlx-video & Hugging Face)

public enum VideoModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case ltx2Distilled = "ltx-2-distilled"
    case ltx2Dev = "ltx-2-dev"
    case wan22TI2V5B = "wan2.2-ti2v-5b"
    case wan22I2VA14B = "wan2.2-i2v-a14b"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ltx2Distilled: return "LTX-2 Distilled (Fast + Synced Audio)"
        case .ltx2Dev: return "LTX-2 Dev (High Quality + Synced Audio)"
        case .wan22TI2V5B: return "Wan 2.2 TI2V-5B (Cinematic T2V & I2V)"
        case .wan22I2VA14B: return "Wan 2.2 I2V-A14B MoE (Flagship Cinema)"
        }
    }

    public var shortName: String {
        switch self {
        case .ltx2Distilled: return "LTX-2 Fast"
        case .ltx2Dev: return "LTX-2 Dev"
        case .wan22TI2V5B: return "Wan 2.2 5B"
        case .wan22I2VA14B: return "Wan 2.2 14B"
        }
    }

    public var family: VideoModelFamily {
        switch self {
        case .ltx2Distilled, .ltx2Dev: return .ltx2
        case .wan22TI2V5B, .wan22I2VA14B: return .wan2
        }
    }

    public var defaultHuggingFaceRepo: String {
        switch self {
        case .ltx2Distilled: return "mlx-community/LTX-2-distilled-bf16"
        case .ltx2Dev: return "mlx-community/LTX-2-dev-bf16"
        case .wan22TI2V5B: return "Anes1032/Wan2.2-TI2V-5B-mlx-q8"
        case .wan22I2VA14B: return "Anes1032/Wan2.2-I2V-A14B-mlx-q8"
        }
    }

    public var summary: String {
        switch self {
        case .ltx2Distilled: return "Fast two-stage generation with native synchronized audio, start/end frame I2V, and Gemma prompt enhancement."
        case .ltx2Dev: return "Full CFG quality LTX-2 with two-stage refinement, negative prompts, synced audio, and start/end frame morphing."
        case .wan22TI2V5B: return "Alibaba Wan 2.2 5B Q8 MLX — crisp 720p Text-to-Video & Image-to-Video that fits comfortably on 24–32 GB+ Macs."
        case .wan22I2VA14B: return "Dual-expert MoE Wan 2.2 A14B Q8 MLX — flagship cinema Image-to-Video motion realism for 64–128 GB Macs."
        }
    }

    public var categoryTag: String {
        switch self {
        case .ltx2Distilled: return "Fast · Audio"
        case .ltx2Dev: return "HQ · Audio"
        case .wan22TI2V5B: return "T2V + I2V"
        case .wan22I2VA14B: return "Cinema I2V"
        }
    }

    public var supportsAudio: Bool { family == .ltx2 }
    public var supportsEndImage: Bool { family == .ltx2 }
    public var requiresStartImage: Bool { self == .wan22I2VA14B }
    public var supportsNegativePrompt: Bool { self != .ltx2Distilled }

    public var defaultSteps: Int {
        switch self {
        case .ltx2Distilled: return 8
        case .ltx2Dev: return 30
        case .wan22TI2V5B: return 40
        case .wan22I2VA14B: return 40
        }
    }

    public var defaultGuidance: Double {
        switch self {
        case .ltx2Distilled: return 1.0
        case .ltx2Dev: return 3.0
        case .wan22TI2V5B: return 5.0
        case .wan22I2VA14B: return 3.5
        }
    }

    public var recommendedMinRAMGB: Int {
        switch self {
        case .wan22TI2V5B: return 24
        case .ltx2Distilled, .ltx2Dev: return 48
        case .wan22I2VA14B: return 64
        }
    }

    public var cacheMatchTokens: [String] {
        switch self {
        case .ltx2Distilled: return ["LTX-2-distilled-bf16", "ltx-2-distilled"]
        case .ltx2Dev: return ["LTX-2-dev-bf16", "ltx-2-dev"]
        case .wan22TI2V5B: return ["Wan2.2-TI2V-5B-mlx", "wan2.2-ti2v-5b"]
        case .wan22I2VA14B: return ["Wan2.2-I2V-A14B-mlx", "wan2.2-i2v-a14b"]
        }
    }

    /// Snaps frame count to the mathematical constraint required by each video VAE (`8n+1` for LTX-2, `4n+1` for Wan 2.2).
    public func alignedFrameCount(_ requested: Int) -> Int {
        let clamped = max(17, min(241, requested))
        let step = family == .ltx2 ? 8 : 4
        let n = max(2, Int((Double(clamped - 1) / Double(step)).rounded()))
        return n * step + 1
    }

    /// Snaps width/height to valid multiples (64 for LTX-2 two-stage compatibility, 16 for Wan 2.2) clamped to safe video bounds.
    public func alignedDimensions(width: Int, height: Int) -> (width: Int, height: Int) {
        let step = family == .ltx2 ? 64 : 16
        let clampedW = min(1920, max(256, width))
        let clampedH = min(1920, max(256, height))
        let w = max(256, Int((Double(clampedW) / Double(step)).rounded()) * step)
        let h = max(256, Int((Double(clampedH) / Double(step)).rounded()) * step)
        return (w, h)
    }
}

public enum VideoModelFamily: String, Codable, Sendable {
    case ltx2
    case wan2
}

public enum LTX2Pipeline: String, CaseIterable, Identifiable, Codable, Sendable {
    case distilled = "distilled"
    case dev = "dev"
    case devTwoStage = "dev-two-stage"
    case devTwoStageHQ = "dev-two-stage-hq"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .distilled: return "Distilled (Fast Two-Stage)"
        case .dev: return "Dev (Single-Stage CFG)"
        case .devTwoStage: return "Dev Two-Stage (CFG + LoRA Refine)"
        case .devTwoStageHQ: return "Dev Two-Stage HQ (Max Quality)"
        }
    }
}

public enum WanScheduler: String, CaseIterable, Identifiable, Codable, Sendable {
    case unipc = "unipc"
    case dpmpp = "dpm++"
    case euler = "euler"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .unipc: return "UniPC (Official Default)"
        case .dpmpp: return "DPM++ 2nd Order"
        case .euler: return "Euler (Fast 1st Order)"
        }
    }
}

public enum VideoTilingMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto = "auto"
    case none = "none"
    case conservative = "conservative"
    case aggressive = "aggressive"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .auto: return "Auto (Recommended)"
        case .none: return "Off (Max Speed · High RAM)"
        case .conservative: return "Conservative Tiling"
        case .aggressive: return "Aggressive Tiling (Low RAM)"
        }
    }
}

public enum VideoAspectPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case landscapeFast = "768×512 (Fast 3:2)"
    case landscapeHD = "1280×704 (16:9 HD)"
    case portraitFast = "512×768 (Vertical 2:3)"
    case square = "512×512 (1:1 Square)"
    case custom = "Custom"

    public var id: String { rawValue }

    public var dimensions: (width: Int, height: Int) {
        switch self {
        case .landscapeFast: return (768, 512)
        case .landscapeHD: return (1280, 704)
        case .portraitFast: return (512, 768)
        case .square: return (512, 512)
        case .custom: return (768, 512)
        }
    }
}

public struct VideoStarterRecipe: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let category: String
    public let prompt: String
    public let model: VideoModel
    public let enableAudio: Bool

    public static let curated: [VideoStarterRecipe] = [
        VideoStarterRecipe(
            id: "ocean-storm-audio",
            title: "Crashing Pacific Waves (With Synced Audio)",
            category: "Audio + Video",
            prompt: "Cinematic slow-motion drone tracking shot skimming low over dark basalt sea stacks as massive Pacific ocean waves crash into white spray during golden sunset, mist catching warm amber light, crisp 35mm cinema realism, roaring ocean surf and wind audio",
            model: .ltx2Distilled,
            enableAudio: true
        ),
        VideoStarterRecipe(
            id: "espresso-pour",
            title: "Artisan Espresso Pour Macro",
            category: "Product",
            prompt: "Extreme macro 120fps commercial studio video of thick tiger-striped golden espresso crema pouring from a naked brass portafilter into a clear glass cup on dark slate, rising steam illuminated by warm morning window light, gentle espresso machine hum",
            model: .ltx2Distilled,
            enableAudio: true
        ),
        VideoStarterRecipe(
            id: "kyoto-rain",
            title: "Rainy Kyoto Lantern Alley",
            category: "Cinema",
            prompt: "Smooth steadicam forward glide down a narrow wet cobblestone alley in Kyoto at dusk, warm paper lanterns swaying gently in the breeze, raindrops rippling in glowing neon-amber puddles, shallow depth of field, atmospheric rain soundscape",
            model: .wan22TI2V5B,
            enableAudio: false
        ),
        VideoStarterRecipe(
            id: "kinetic-glass",
            title: "Refracted Optical Glass Ribbon",
            category: "Abstract",
            prompt: "Hypnotic slow continuous rotation of a sculpted iridescent optical glass wave suspended in a matte obsidian studio void, luminous cyan and amber caustic light rays gliding across smooth crystal curves, 4K commercial motion design",
            model: .ltx2Distilled,
            enableAudio: false
        ),
    ]
}

public struct VideoRequest: Sendable, Codable {
    public var prompt: String
    public var negativePrompt: String
    public var model: VideoModel
    public var ltxPipeline: LTX2Pipeline
    public var wanScheduler: WanScheduler
    public var width: Int
    public var height: Int
    public var numFrames: Int
    public var fps: Int
    public var steps: Int
    public var cfgScale: Double
    public var seed: Int?
    public var enableAudio: Bool
    public var enhancePrompt: Bool
    public var startImage: URL?
    public var startImageStrength: Double
    public var endImage: URL?
    public var endImageStrength: Double
    public var tiling: VideoTilingMode
    public var loraPath: String?
    public var loraStrength: Double
    public var trimFirstFrames: Int
    public var customModelRepo: String?
    public var outputDirectory: URL

    public init(
        prompt: String,
        negativePrompt: String = "",
        model: VideoModel = .ltx2Distilled,
        ltxPipeline: LTX2Pipeline = .distilled,
        wanScheduler: WanScheduler = .unipc,
        width: Int = 768,
        height: Int = 512,
        numFrames: Int = 97,
        fps: Int = 24,
        steps: Int = 30,
        cfgScale: Double = 3.0,
        seed: Int? = nil,
        enableAudio: Bool = true,
        enhancePrompt: Bool = false,
        startImage: URL? = nil,
        startImageStrength: Double = 0.85,
        endImage: URL? = nil,
        endImageStrength: Double = 0.85,
        tiling: VideoTilingMode = .auto,
        loraPath: String? = nil,
        loraStrength: Double = 0.8,
        trimFirstFrames: Int = 0,
        customModelRepo: String? = nil,
        outputDirectory: URL
    ) {
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.model = model
        self.ltxPipeline = ltxPipeline
        self.wanScheduler = wanScheduler
        self.width = width
        self.height = height
        self.numFrames = numFrames
        self.fps = fps
        self.steps = steps
        self.cfgScale = cfgScale
        self.seed = seed
        self.enableAudio = enableAudio
        self.enhancePrompt = enhancePrompt
        self.startImage = startImage
        self.startImageStrength = startImageStrength
        self.endImage = endImage
        self.endImageStrength = endImageStrength
        self.tiling = tiling
        self.loraPath = loraPath
        self.loraStrength = loraStrength
        self.trimFirstFrames = trimFirstFrames
        self.customModelRepo = customModelRepo
        self.outputDirectory = outputDirectory
    }
}
