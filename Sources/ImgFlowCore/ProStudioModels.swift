import Foundation
import CoreGraphics
import CoreImage

// MARK: - Inpainting Models & Requests (verified against mflux 0.25.0 mflux-capabilities)

public enum InpaintModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case fibo2EditTurbo = "fibo2-edit-turbo"
    case fluxDevFill = "dev-fill"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fibo2EditTurbo: return "FIBO 2 Edit Turbo (Fast 8-Step Inpaint)"
        case .fluxDevFill: return "FLUX.1 Fill (High-Detail 20-Step Inpaint)"
        }
    }

    public var shortName: String {
        switch self {
        case .fibo2EditTurbo: return "FIBO 2 Inpaint"
        case .fluxDevFill: return "FLUX.1 Fill"
        }
    }

    public var executableName: String {
        switch self {
        case .fibo2EditTurbo: return "mflux-generate-fibo2-edit"
        case .fluxDevFill: return "mflux-generate-fill"
        }
    }

    public var summary: String {
        switch self {
        case .fibo2EditTurbo: return "Fast 8-step ungated masked inpainting & object replacement on Apple MLX."
        case .fluxDevFill: return "Classic FLUX.1 Dev Fill ungated seamless masked inpainting & restoration."
        }
    }

    public var defaultSteps: Int {
        switch self {
        case .fibo2EditTurbo: return 8
        case .fluxDevFill: return 20
        }
    }

    public var defaultGuidance: Double {
        switch self {
        case .fibo2EditTurbo: return 3.5
        case .fluxDevFill: return 30.0
        }
    }

    public var recommendedMinRAMGB: Int {
        switch self {
        case .fibo2EditTurbo: return 24
        case .fluxDevFill: return 24
        }
    }

    public var cacheMatchTokens: [String] {
        switch self {
        case .fibo2EditTurbo: return ["fibo-2-0-edit-turbo", "fibo2-edit-turbo"]
        case .fluxDevFill: return ["flux-1-dev-fill", "dev-fill"]
        }
    }
}

public struct InpaintRequest: Sendable, Codable {
    public var sourceImage: URL
    public var maskImage: URL
    public var prompt: String
    public var model: InpaintModel
    public var quantize: QuantizationLevel
    public var steps: Int
    public var guidance: Double
    public var seed: Int?
    public var lowRAM: Bool
    public var useSeedVR2: Bool
    public var upscalerModel: UpscalerModel
    public var outputFormat: OutputImageFormat
    public var outputDirectory: URL

    public init(
        sourceImage: URL,
        maskImage: URL,
        prompt: String,
        model: InpaintModel = .fibo2EditTurbo,
        quantize: QuantizationLevel = .q8,
        steps: Int = 8,
        guidance: Double = 3.5,
        seed: Int? = nil,
        lowRAM: Bool = false,
        useSeedVR2: Bool = false,
        upscalerModel: UpscalerModel = .seedvr2_7b,
        outputFormat: OutputImageFormat = .png,
        outputDirectory: URL
    ) {
        self.sourceImage = sourceImage
        self.maskImage = maskImage
        self.prompt = prompt
        self.model = model
        self.quantize = quantize
        self.steps = steps
        self.guidance = guidance
        self.seed = seed
        self.lowRAM = lowRAM
        self.useSeedVR2 = useSeedVR2
        self.upscalerModel = upscalerModel
        self.outputFormat = outputFormat
        self.outputDirectory = outputDirectory
    }
}

// MARK: - Multi-Model Bakeoff Request

public struct CompareModelsRequest: Sendable, Codable {
    public var prompt: String
    public var negativePrompt: String
    public var models: [GenerationModel]
    public var preset: AspectPreset
    public var customWidth: Int
    public var customHeight: Int
    public var quantize: QuantizationLevel
    public var seed: Int
    public var lowRAM: Bool
    public var outputFormat: OutputImageFormat
    public var outputDirectory: URL

    public init(
        prompt: String,
        negativePrompt: String = "",
        models: [GenerationModel],
        preset: AspectPreset = .wide16x9,
        customWidth: Int = 1344,
        customHeight: Int = 768,
        quantize: QuantizationLevel = .q8,
        seed: Int,
        lowRAM: Bool = false,
        outputFormat: OutputImageFormat = .png,
        outputDirectory: URL
    ) {
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.models = models
        self.preset = preset
        self.customWidth = customWidth
        self.customHeight = customHeight
        self.quantize = quantize
        self.seed = seed
        self.lowRAM = lowRAM
        self.outputFormat = outputFormat
        self.outputDirectory = outputDirectory
    }
}

// MARK: - Real-Time CoreImage Photo Finishing & Film Looks

public enum FilmLookPreset: String, CaseIterable, Identifiable, Sendable {
    case original = "Original"
    case kodakWarm = "Kodak Warm"
    case cinemaTeal = "Cinema Teal"
    case crispVivid = "Crisp Vivid"
    case noirBW = "Noir B&W"
    case matteEditorial = "Matte Editorial"

    public var id: String { rawValue }

    public var adjustments: PhotoAdjustments {
        switch self {
        case .original:
            return PhotoAdjustments()
        case .kodakWarm:
            return PhotoAdjustments(exposure: 0.12, contrast: 1.08, saturation: 1.12, vibrance: 0.15, warmth: 550, sharpness: 0.25, vignette: 0.35)
        case .cinemaTeal:
            return PhotoAdjustments(exposure: -0.05, contrast: 1.16, saturation: 0.96, vibrance: 0.22, warmth: -650, sharpness: 0.35, vignette: 0.55)
        case .crispVivid:
            return PhotoAdjustments(exposure: 0.08, contrast: 1.14, saturation: 1.22, vibrance: 0.32, warmth: 120, sharpness: 0.5, vignette: 0.15)
        case .noirBW:
            return PhotoAdjustments(exposure: 0.05, contrast: 1.32, saturation: 0.0, vibrance: 0.0, warmth: 0, sharpness: 0.45, vignette: 0.75)
        case .matteEditorial:
            return PhotoAdjustments(exposure: 0.16, contrast: 0.92, saturation: 0.88, vibrance: 0.08, warmth: 240, sharpness: 0.15, vignette: 0.25)
        }
    }
}

public struct PhotoAdjustments: Equatable, Sendable {
    public var exposure: Double      // -2.0 ... 2.0 (default 0.0)
    public var contrast: Double      //  0.5 ... 1.6 (default 1.0)
    public var saturation: Double    //  0.0 ... 2.0 (default 1.0)
    public var vibrance: Double      // -1.0 ... 1.0 (default 0.0)
    public var warmth: Double        // -2000 ... 2000 Kelvin delta (default 0.0)
    public var sharpness: Double     //  0.0 ... 1.5 (default 0.0)
    public var vignette: Double      //  0.0 ... 1.5 (default 0.0)
    public var autoEnhance: Bool

    public init(
        exposure: Double = 0.0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        vibrance: Double = 0.0,
        warmth: Double = 0.0,
        sharpness: Double = 0.0,
        vignette: Double = 0.0,
        autoEnhance: Bool = false
    ) {
        self.exposure = exposure
        self.contrast = contrast
        self.saturation = saturation
        self.vibrance = vibrance
        self.warmth = warmth
        self.sharpness = sharpness
        self.vignette = vignette
        self.autoEnhance = autoEnhance
    }

    public var isIdentity: Bool {
        abs(exposure) < 0.001 &&
        abs(contrast - 1.0) < 0.001 &&
        abs(saturation - 1.0) < 0.001 &&
        abs(vibrance) < 0.001 &&
        abs(warmth) < 1.0 &&
        abs(sharpness) < 0.001 &&
        abs(vignette) < 0.001 &&
        !autoEnhance
    }

    /// Applies the full non-destructive CoreImage filter chain on GPU.
    public func apply(to input: CIImage) -> CIImage {
        var img = input

        if autoEnhance {
            for filter in img.autoAdjustmentFilters(options: [.redEye: false]) {
                filter.setValue(img, forKey: kCIInputImageKey)
                if let out = filter.outputImage { img = out }
            }
        }

        if abs(exposure) > 0.001, let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(exposure, forKey: kCIInputEVKey)
            if let out = f.outputImage { img = out }
        }

        if abs(contrast - 1.0) > 0.001 || abs(saturation - 1.0) > 0.001,
           let f = CIFilter(name: "CIColorControls") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(contrast, forKey: kCIInputContrastKey)
            f.setValue(saturation, forKey: kCIInputSaturationKey)
            if let out = f.outputImage { img = out }
        }

        if abs(vibrance) > 0.001, let f = CIFilter(name: "CIVibrance") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(vibrance, forKey: "inputAmount")
            if let out = f.outputImage { img = out }
        }

        if abs(warmth) > 1.0, let f = CIFilter(name: "CITemperatureAndTint") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(CIVector(x: 6500 + warmth, y: 0), forKey: "inputNeutral")
            f.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
            if let out = f.outputImage { img = out }
        }

        if sharpness > 0.001, let f = CIFilter(name: "CISharpenLuminance") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(sharpness, forKey: kCIInputSharpnessKey)
            if let out = f.outputImage { img = out }
        }

        if vignette > 0.001, let f = CIFilter(name: "CIVignette") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(vignette, forKey: kCIInputIntensityKey)
            f.setValue(1.4, forKey: kCIInputRadiusKey)
            if let out = f.outputImage { img = out }
        }

        return img.cropped(to: input.extent)
    }
}

/// Normalized brush stroke (0.0...1.0 image coordinates) for interactive inpainting masks.
public struct MaskBrushStroke: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var points: [CGPoint]
    public var normalizedRadius: CGFloat
    public var isEraser: Bool

    public init(id: UUID = UUID(), points: [CGPoint], normalizedRadius: CGFloat, isEraser: Bool = false) {
        self.id = id
        self.points = points
        self.normalizedRadius = normalizedRadius
        self.isEraser = isEraser
    }
}
