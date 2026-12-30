import Testing
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import ImgFlowCore

@Test func alignedBaseSizeIsMultipleOf16() {
    let ultra = AspectPreset.alignedBaseSize(targetWidth: 5120, targetHeight: 1440, maxPixels: 917_504)
    #expect(ultra.width % 16 == 0)
    #expect(ultra.height % 16 == 0)
    #expect(ultra.width > ultra.height * 3)

    let portrait = AspectPreset.alignedBaseSize(targetWidth: 1440, targetHeight: 2560)
    #expect(portrait.width % 16 == 0)
    #expect(portrait.height % 16 == 0)
    #expect(portrait.height > portrait.width)
}

@Test func tqdmProgressParsing() {
    #expect(StepProgressParser.parseProgress(from: " 50%|█████| 8/16 [00:56<00:56, 7.1s/it]") == 0.5)
    #expect(StepProgressParser.parseProgress(from: "100%|█████| 4/4 [00:16<00:00, 4.0s/it]") == 1.0)
    #expect(StepProgressParser.parseProgress(from: "Downloading bytes: 75%|███") == 0.75)
    #expect(StepProgressParser.parseProgress(from: "INFO: Image saved successfully") == nil)
}

@Test func generateArgumentsRespectModelCapabilities() async {
    let runner = EngineRunner()
    let out = URL(fileURLWithPath: "/tmp/test.png")

    let flux3Req = GenerationRequest(
        prompt: "mountain sunset",
        negativePrompt: "blurry",
        model: .flux3Klein,
        quantize: .q8,
        steps: 16,
        guidance: 3.5,
        loraPath: "/tmp/style.safetensors",
        loraScale: 0.75,
        outputDirectory: URL(fileURLWithPath: "/tmp")
    )
    let flux3Args = await runner.buildGenerateArguments(request: flux3Req, width: 1344, height: 768, seed: 42, outputPath: out)
    #expect(flux3Args.contains("--model") && flux3Args.contains("flux3-image-klein"))
    #expect(!flux3Args.contains("--guidance"))
    #expect(flux3Args.contains("--negative-prompt"))
    #expect(flux3Args.contains("--lora-paths"))

    let qwenReq = GenerationRequest(
        prompt: "cyberpunk street",
        model: .qwenImage21,
        steps: 20,
        guidance: 4.0,
        outputDirectory: URL(fileURLWithPath: "/tmp")
    )
    let qwenArgs = await runner.buildGenerateArguments(request: qwenReq, width: 1024, height: 1024, seed: 7, outputPath: out)
    #expect(qwenArgs.contains("--guidance"))
}

@Test func nativeResizeAndDynamicHEICRoundTrip() throws {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("imgflow_test_\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: tmp) }

    // Create 2 tiny synthetic PNGs (64x32)
    func makePNG(_ name: String, r: CGFloat, g: CGFloat, b: CGFloat) throws -> URL {
        let u = tmp.appendingPathComponent(name)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: r, green: g, blue: b, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 32))
        let img = ctx.makeImage()!
        let dest = CGImageDestinationCreateWithURL(u as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, img, nil)
        #expect(CGImageDestinationFinalize(dest))
        return u
    }

    let f0 = try makePNG("dawn.png", r: 0.9, g: 0.5, b: 0.4)
    let f1 = try makePNG("day.png", r: 0.2, g: 0.6, b: 0.9)
    let f2 = try makePNG("sunset.png", r: 0.9, g: 0.3, b: 0.2)
    let f3 = try makePNG("night.png", r: 0.05, g: 0.08, b: 0.2)

    let proc = ImageProcessor()

    // Test exact Lanczos resize + center crop
    let resized = tmp.appendingPathComponent("resized.jpg")
    try proc.resizeAndExport(source: f1, destination: resized, targetWidth: 320, targetHeight: 90, format: .jpeg)
    let resizedInfo = proc.inspectImage(at: resized)
    #expect(resizedInfo.width == 320)
    #expect(resizedInfo.height == 90)

    // Test native macOS apple_desktop:h24 Dynamic HEIC packing
    let heic = tmp.appendingPathComponent("dynamic.heic")
    try proc.buildDynamicHEIC(
        frames: [(f0, 0.25), (f1, 0.4375), (f2, 0.75), (f3, 0.875)],
        lightIndex: 1,
        darkIndex: 3,
        outputURL: heic
    )
    let info = proc.inspectImage(at: heic)
    #expect(info.frameCount == 4)
    #expect(info.isDynamicHEIC == true)
    #expect(info.width == 64)
    #expect(info.height == 32)
}
