import Foundation

public struct PromptStyleModifier: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let icon: String
    public let suffix: String

    public init(id: String, name: String, icon: String, suffix: String) {
        self.id = id
        self.name = name
        self.icon = icon
        self.suffix = suffix
    }

    public static let curated: [PromptStyleModifier] = [
        PromptStyleModifier(
            id: "photo-85mm",
            name: "85mm Photo",
            icon: "camera.aperture",
            suffix: "shot on Hasselblad X2D 100C, 85mm f/1.8 lens, natural window light, shallow depth of field, authentic skin and material micro-texture, zero CGI look"
        ),
        PromptStyleModifier(
            id: "studio-product",
            name: "Studio Product",
            icon: "cube.transparent",
            suffix: "luxury commercial product photography, sculpted softbox rim lighting, subtle matte stone pedestal, razor-sharp macro detail, clean editorial backdrop"
        ),
        PromptStyleModifier(
            id: "cinematic",
            name: "Cinematic",
            icon: "film",
            suffix: "anamorphic 35mm cinema still, atmospheric volumetric light shafts, rich color grading, natural film grain, dramatic composition"
        ),
        PromptStyleModifier(
            id: "architecture",
            name: "Architecture",
            icon: "building.2",
            suffix: "Architectural Digest photography, tilt-shift 24mm lens, clean vertical lines, warm daylight grazing concrete, timber, and glass"
        ),
        PromptStyleModifier(
            id: "typography",
            name: "Poster & Type",
            icon: "textformat",
            suffix: "Swiss editorial poster design, crisp high-contrast typography, balanced grid layout, museum print quality"
        ),
        PromptStyleModifier(
            id: "isometric-3d",
            name: "3D Tactile",
            icon: "arkit",
            suffix: "clean tactile 3D studio render, soft subsurface scattering, anodized aluminum and frosted glass, Octane global illumination"
        ),
        PromptStyleModifier(
            id: "macro-texture",
            name: "Macro Material",
            icon: "circle.hexagongrid",
            suffix: "extreme macro surface photography, raking side light emphasizing microscopic grain, crystalline reflections, edge-to-edge sharpness"
        ),
        PromptStyleModifier(
            id: "fine-art",
            name: "Fine Art Oil",
            icon: "paintpalette",
            suffix: "museum-grade contemporary oil painting on linen canvas, expressive impasto brushwork, rich luminous pigment depth"
        ),
        PromptStyleModifier(
            id: "analog-film",
            name: "35mm Kodak",
            icon: "camera.filters",
            suffix: "authentic 35mm Kodak Portra 400 analog photograph, gentle halation, natural color warmth, candid documentary framing"
        ),
        PromptStyleModifier(
            id: "minimal-icon",
            name: "App / Brand",
            icon: "app.badge",
            suffix: "clean modern Apple-grade icon and brand emblem, subtle glass depth, balanced symmetry, crisp silhouette on neutral dark studio backdrop"
        ),
    ]
}

public struct StarterRecipe: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let category: String
    public let prompt: String
    public let model: GenerationModel
    public let preset: AspectPreset

    public static let curated: [StarterRecipe] = [
        StarterRecipe(
            id: "espresso-product",
            title: "Brushed Titanium Espresso Machine",
            category: "Product",
            prompt: "Minimalist brushed titanium and dark walnut espresso machine pulling a rich golden crema shot into a clear double-walled glass on a honed black slate counter, warm morning light through slatted blinds, commercial studio photography, razor-sharp focus",
            model: .flux3Klein,
            preset: .photo3x2
        ),
        StarterRecipe(
            id: "editorial-poster",
            title: "Swiss Typography Exhibition Poster",
            category: "Typography",
            prompt: "Bold Swiss modernist exhibition poster on textured off-white cotton paper featuring an abstract cobalt-blue and vermilion geometric sphere, crisp Helvetica-style headline reading 'LIGHT & FORM' at the top and 'ZURICH 2026' at the bottom, museum gallery print lighting",
            model: .ideogram46,
            preset: .portrait4x5
        ),
        StarterRecipe(
            id: "kyoto-architecture",
            title: "Minimalist Kyoto Timber Pavilion",
            category: "Architecture",
            prompt: "Modern Japanese cedar and board-formed concrete tea pavilion overlooking a tranquil moss garden and koi reflection pond in soft overcast morning mist, warm interior shoji glow, Architectural Digest photography, 24mm tilt-shift lens",
            model: .flux3Klein,
            preset: .wide16x9
        ),
        StarterRecipe(
            id: "portrait-cinematic",
            title: "Rainy Tokyo Street Portrait",
            category: "Portrait",
            prompt: "Candid editorial portrait of a watchmaker holding a brass loupe inside a cozy dimly lit Kyoto workshop, warm tungsten desk lamp catching dust motes, shallow depth of field on 85mm f/1.4 medium format lens, natural film texture",
            model: .krea2,
            preset: .portrait4x5
        ),
        StarterRecipe(
            id: "glass-sculpture",
            title: "Dichroic Optical Glass Wave",
            category: "Abstract",
            prompt: "Ultra-clean sculpted dichroic optical glass ribbon suspended in a matte obsidian studio void, subtle prismatic cyan, amber, and violet caustics refracting through precision-milled curves, Hasselblad macro photography",
            model: .flux3Klein,
            preset: .wide16x9
        ),
        StarterRecipe(
            id: "alpine-32x9",
            title: "Dolomites Ridge Panorama",
            category: "Wallpaper",
            prompt: "Ultra-wide 32:9 panoramic photograph of jagged Dolomites limestone peaks rising above a mirror-still turquoise alpine lake, wildflower meadow in the foreground, dramatic crisp clouds, National Geographic medium-format realism",
            model: .flux3Klein,
            preset: .superUltrawide32x9
        ),
    ]
}

public struct SavedPromptPreset: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var prompt: String
    public var negativePrompt: String
    public var model: GenerationModel
    public var preset: AspectPreset
    public var steps: Int
    public var guidance: Double
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        prompt: String,
        negativePrompt: String = "",
        model: GenerationModel = .flux3Klein,
        preset: AspectPreset = .wide16x9,
        steps: Int = 16,
        guidance: Double = 1.0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.negativePrompt = negativePrompt
        self.model = model
        self.preset = preset
        self.steps = steps
        self.guidance = guidance
        self.createdAt = createdAt
    }
}

public struct StudioLibraryStore: Sendable {
    private let baseDirectory: URL

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = appSupport.appendingPathComponent("ImgFlow Studio", isDirectory: true)
        }
    }

    private var presetsURL: URL { baseDirectory.appendingPathComponent("prompt_presets.json") }
    private var historyURL: URL { baseDirectory.appendingPathComponent("job_history.json") }
    private var favoritesURL: URL { baseDirectory.appendingPathComponent("favorites.json") }

    public func loadFavorites() -> Set<String> {
        guard let data = try? Data(contentsOf: favoritesURL),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(decoded)
    }

    public func saveFavorites(_ paths: Set<String>) throws {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Array(paths).sorted())
        try data.write(to: favoritesURL, options: .atomic)
    }

    public func loadPresets() -> [SavedPromptPreset] {
        guard let data = try? Data(contentsOf: presetsURL),
              let decoded = try? JSONDecoder().decode([SavedPromptPreset].self, from: data) else {
            return []
        }
        return decoded
    }

    public func savePresets(_ presets: [SavedPromptPreset]) throws {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(presets)
        try data.write(to: presetsURL, options: .atomic)
    }

    public func loadHistory() -> [StudioJob] {
        guard let data = try? Data(contentsOf: historyURL),
              let decoded = try? JSONDecoder().decode([StudioJob].self, from: data) else {
            return []
        }
        // Only restore terminal jobs from disk so stale "running" rows never block a fresh launch.
        return decoded.filter { $0.status.isTerminal }
    }

    public func saveHistory(_ jobs: [StudioJob]) throws {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        let terminal = Array(jobs.filter { $0.status.isTerminal }.prefix(120))
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        let data = try enc.encode(terminal)
        try data.write(to: historyURL, options: .atomic)
    }
}
