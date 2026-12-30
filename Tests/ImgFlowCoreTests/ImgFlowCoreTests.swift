import Testing
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import ImgFlowCore

@Test func alignedBaseSizeIsMultipleOf16() {
    let s1 = AspectPreset.alignedBaseSize(targetWidth: 5120, targetHeight: 1440, maxPixels: 917_504)
    #expect(s1.width % 16 == 0)
    #expect(s1.height % 16 == 0)
    #expect(s1.width > s1.height * 3)

    let s2 = AspectPreset.alignedBaseSize(targetWidth: 1080, targetHeight: 1920)
    #expect(s2.width % 16 == 0)
    #expect(s2.height % 16 == 0)
    #expect(s2.height > s2.width)
}

@Test func flux3NeverReceivesUnsupportedFlags() {
    let runner = EngineRunner()
    let outDir = FileManager.default.temporaryDirectory
    let initImg = outDir.appendingPathComponent("init.png")
    let stepDir = outDir.appendingPathComponent("steps", isDirectory: true)

    let req = GenerationRequest(
        prompt: "Minimalist studio camera",
        negativePrompt: "blurry, watermark",
        model: .flux3Klein,
        quantize: .q8,
        steps: 16,
        guidance: 4.5,
        seed: 100,
        batchCount: 3,
        loras: [
            LoRASpec(path: "/tmp/style.safetensors", scale: 0.75, isEnabled: true),
            LoRASpec(path: "/tmp/disabled.safetensors", scale: 0.5, isEnabled: false),
        ],
        initImage: initImg,
        initImageStrength: 0.6,
        lowRAM: true,
        liveStepPreview: true,
        outputDirectory: outDir
    )

    let args = runner.buildGenerateArguments(
        request: req,
        width: 1344,
        height: 768,
        seeds: [100, 101, 102],
        outputTemplate: "/tmp/out_{seed}.png",
        stepwiseDir: stepDir
    )

    // FLUX 3 hard-errors on --negative-prompt and ignores --guidance and --image-path
    #expect(!args.contains("--negative-prompt"))
    #expect(!args.contains("--guidance"))
    #expect(!args.contains("--image-path"))
    #expect(!args.contains("--vae-tiling"))

    // Multi-seed single-load batching, active LoRA, low-ram, and stepwise preview must be present
    #expect(args.contains("100"))
    #expect(args.contains("101"))
    #expect(args.contains("102"))
    #expect(args.contains("--lora"))
    #expect(args.contains("/tmp/style.safetensors"))
    #expect(!args.contains("/tmp/disabled.safetensors"))
    #expect(args.contains("--low-ram"))
    #expect(args.contains("--stepwise-image-output-dir"))
}

@Test func qwen21AndKrea2ReceiveExactSupportedFlags() {
    let runner = EngineRunner()
    let outDir = FileManager.default.temporaryDirectory
    let initImg = outDir.appendingPathComponent("ref.png")

    let qwenReq = GenerationRequest(
        prompt: "Editorial poster",
        negativePrompt: "low quality",
        model: .qwenImage21,
        quantize: .q6,
        steps: 20,
        guidance: 4.5,
        initImage: initImg,
        initImageStrength: 0.7,
        outputDirectory: outDir
    )
    let qwenArgs = runner.buildGenerateArguments(
        request: qwenReq,
        width: 1024,
        height: 1024,
        seeds: [77],
        outputTemplate: "/tmp/qwen.png"
    )
    #expect(qwenArgs.contains("--negative-prompt"))
    #expect(qwenArgs.contains("--guidance"))
    #expect(qwenArgs.contains("--image-path"))
    #expect(qwenArgs.contains("--image-strength"))

    let kreaReq = GenerationRequest(
        prompt: "Studio portrait",
        negativePrompt: "ignored here",
        model: .krea2,
        quantize: .q8,
        steps: 8,
        guidance: 3.5,
        lowRAM: true,
        outputDirectory: outDir
    )
    let kreaArgs = runner.buildGenerateArguments(
        request: kreaReq,
        width: 1024,
        height: 1024,
        seeds: [88],
        outputTemplate: "/tmp/krea.png"
    )
    #expect(!kreaArgs.contains("--negative-prompt"))
    #expect(kreaArgs.contains("--guidance"))
    #expect(kreaArgs.contains("--low-ram"))
    #expect(kreaArgs.contains("--vae-tiling"))
}

@Test func editArgumentsFilterCapabilities() {
    let runner = EngineRunner()
    let tmp = FileManager.default.temporaryDirectory
    let ref1 = tmp.appendingPathComponent("a.png")
    let ref2 = tmp.appendingPathComponent("b.png")

    let fluxEdit = EditRequest(
        referenceImages: [ref1, ref2],
        prompt: "Combine both scenes at sunset",
        model: .flux3Klein,
        guidance: 4.0,
        outputDirectory: tmp
    )
    let fluxArgs = runner.buildEditArguments(
        request: fluxEdit,
        width: 1344,
        height: 768,
        seed: 55,
        outputPath: tmp.appendingPathComponent("out.png")
    )
    #expect(fluxArgs.contains("--image-paths"))
    #expect(fluxArgs.contains(ref1.path))
    #expect(fluxArgs.contains(ref2.path))
    #expect(!fluxArgs.contains("--guidance"))

    let qwenEdit = EditRequest(
        referenceImages: [ref1],
        prompt: "Restyle to dusk",
        model: .qwenImage21,
        guidance: 4.0,
        outputDirectory: tmp
    )
    let qwenArgs = runner.buildEditArguments(
        request: qwenEdit,
        width: 1024,
        height: 1024,
        seed: 56,
        outputPath: tmp.appendingPathComponent("out2.png")
    )
    #expect(qwenArgs.contains("--guidance"))
}

@Test func tqdmProgressParsing() {
    #expect(StepProgressParser.parseProgress(from: "50%|█████     | 8/16 [00:56<00:56, 7.1s/it]") == 0.5)
    #expect(StepProgressParser.parseProgress(from: "100%|██████████| 4/4 [00:12<00:00]") == 1.0)
    #expect(StepProgressParser.parseProgress(from: "Downloading: 75%|███████   |") == 0.75)
    #expect(StepProgressParser.parseProgress(from: "Loading weights...") == nil)
}

@Test func nativeResizeDynamicHEICAndTimelineRoundTrip() throws {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("imgflow_test_\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: tmp) }

    func makeSolidPNG(name: String, r: UInt8, g: UInt8, b: UInt8) throws -> URL {
        let w = 160, h = 90
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            pixels[i] = r; pixels[i + 1] = g; pixels[i + 2] = b; pixels[i + 3] = 255
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let cg = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )!
        let url = tmp.appendingPathComponent(name)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))
        return url
    }

    let f0 = try makeSolidPNG(name: "dawn.png", r: 240, g: 160, b: 140)
    let f1 = try makeSolidPNG(name: "day.png", r: 100, g: 180, b: 250)
    let f2 = try makeSolidPNG(name: "sunset.png", r: 230, g: 110, b: 70)
    let f3 = try makeSolidPNG(name: "night.png", r: 20, g: 30, b: 70)

    let proc = ImageProcessor()
    let resized = tmp.appendingPathComponent("resized.jpg")
    try proc.resizeAndExport(source: f0, destination: resized, targetWidth: 320, targetHeight: 100, format: .jpeg, quality: 0.9)
    let resizedInfo = proc.inspectImage(at: resized)
    #expect(resizedInfo.width == 320)
    #expect(resizedInfo.height == 100)

    let tiffURL = tmp.appendingPathComponent("converted.tiff")
    try proc.convertImage(source: f0, destination: tiffURL, format: .tiff)
    #expect(proc.inspectImage(at: tiffURL).width == 160)

    let heicURL = tmp.appendingPathComponent("TestDynamic.heic")
    try proc.buildDynamicHEIC(
        frames: [(f0, 0.25), (f1, 0.4375), (f2, 0.75), (f3, 0.875)],
        lightIndex: 1,
        darkIndex: 3,
        outputURL: heicURL
    )
    let heicInfo = proc.inspectImage(at: heicURL)
    #expect(heicInfo.isDynamicHEIC == true)
    #expect(heicInfo.frameCount == 4)
    #expect(heicInfo.width == 160)
    #expect(heicInfo.height == 90)

    // Verify 24H timeline extraction & clock formatting
    let timeline = proc.extractDynamicFrames(from: heicURL)
    #expect(timeline.count == 4)
    #expect(timeline[0].formattedClockTime == "06:00")
    #expect(timeline[0].phaseLabel == "Dawn")
    #expect(timeline[2].formattedClockTime == "18:00")
    #expect(timeline[3].phaseLabel == "Night")

    // Verify fast downsampled thumbnail loader
    let thumb = proc.loadThumbnailCGImage(from: heicURL, maxPixelSize: 80, frameIndex: 2)
    #expect(thumb != nil)
    #expect((thumb?.width ?? 0) <= 80)
}

@Test func mfluxJSONMetadataParsing() {
    let sample = """
    {"prompt":"Alpine lake at dawn","negative_prompt":"fog","seed":4242,"steps":20,"guidance":4.0,"model":"Qwen/Qwen-Image-2.1","quantize":8}
    """
    let parsed = ImageProcessor.parseMFluxJSONString(sample)
    #expect(parsed.prompt == "Alpine lake at dawn")
    #expect(parsed.negativePrompt == "fog")
    #expect(parsed.seed == 4242)
    #expect(parsed.steps == 20)
    #expect(parsed.guidance == 4.0)
    #expect(parsed.quantize == "8")
    #expect(GenerationModel.fromMetadataString(parsed.model) == .qwenImage21)
}

@Test func studioLibraryPersistenceRoundTrip() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("imgflow_lib_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmp) }

    let store = StudioLibraryStore(baseDirectory: tmp)
    let preset = SavedPromptPreset(name: "Studio Watch", prompt: "Macro luxury watch", model: .krea2, preset: .photo3x2, steps: 8, guidance: 3.5)
    try store.savePresets([preset])
    let loadedPresets = store.loadPresets()
    #expect(loadedPresets.count == 1)
    #expect(loadedPresets.first?.name == "Studio Watch")
    #expect(loadedPresets.first?.model == .krea2)

    let outDir = tmp
    var completedJob = StudioJob(kind: .generate(GenerationRequest(prompt: "Done", outputDirectory: outDir)))
    completedJob.status = .completed([tmp.appendingPathComponent("a.png")])
    let queuedJob = StudioJob(kind: .generate(GenerationRequest(prompt: "Stale", outputDirectory: outDir)), status: .queued)

    try store.saveHistory([completedJob, queuedJob])
    let loadedHistory = store.loadHistory()
    #expect(loadedHistory.count == 1)
    #expect(loadedHistory.first?.id == completedJob.id)
}

@Test func systemHardwareTelemetryIsValid() {
    let hw = SystemHardwareInfo.current()
    #expect(hw.memoryGB >= 8)
    #expect(!hw.chipName.isEmpty)
    #expect(!hw.summaryLabel.isEmpty)
}

@Test func modelStoreDeleteRejectsOutsidePaths() {
    let store = ModelStore()
    let fakeRoot = URL(fileURLWithPath: "/tmp/imgflow_cache_root", isDirectory: true)
    let outsideTarget = URL(fileURLWithPath: "/tmp/not_inside_hub", isDirectory: true)
    #expect(throws: Error.self) {
        try store.deleteCachedModel(at: outsideTarget, inside: fakeRoot)
    }
}

@Test func modelDownloadScriptTargetsExactWeights() {
    let fluxScript = EngineRunner.buildModelDownloadScript(modelKey: "flux3-image-klein", quantize: .q8)
    #expect(fluxScript.contains("PrequantizedResolution.weights_root"))
    #expect(fluxScript.contains("sys.argv[1]"))
    #expect(fluxScript.contains("quantize=8"))

    let seed7b = EngineRunner.buildModelDownloadScript(modelKey: "seedvr2-7b", quantize: .q8)
    #expect(seed7b.contains("seedvr2_ema_7b_fp16.safetensors"))
    #expect(!seed7b.contains("seedvr2_ema_3b_fp16.safetensors"))

    let seed3b = EngineRunner.buildModelDownloadScript(modelKey: "seedvr2-3b", quantize: .q4)
    #expect(seed3b.contains("seedvr2_ema_3b_fp16.safetensors"))
}

@Test func enginePythonAndHealthCheckLocateOnInstalledHost() async throws {
    if EngineRunner.locateEngine().isReady {
        #expect(EngineRunner.locatePythonExecutable() != nil)
        let runner = EngineRunner()
        try await runner.verifyEngineHealth()
    }
}

@Test func modelStoreDistinguishesSeedVR2Variants() throws {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("imgflow_store_\(UUID().uuidString)", isDirectory: true)
    let snap = tmp.appendingPathComponent("hub/models--numz--SeedVR2_comfyUI/snapshots/abc123", isDirectory: true)
    try fm.createDirectory(at: snap, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: tmp) }

    // Create a dummy file > 100 MB sparse or check that 3B is never falsely reported when only 7B marker exists
    let marker7b = snap.appendingPathComponent("seedvr2_ema_7b_fp16.safetensors")
    try Data("stub".utf8).write(to: marker7b)

    let store = ModelStore()
    let scanned = store.scanInstalledModels(in: tmp)
    let s3b = scanned.first { $0.modelKey == "seedvr2-3b" }
    #expect(s3b?.isInstalled == false)
    #expect(s3b?.cachePath == nil)
}

@Test func videoFrameAndDimensionAlignment() {
    // LTX-2 requires 8n+1 frames and multiples of 64 for two-stage pipelines
    let ltxF = VideoModel.ltx2Distilled.alignedFrameCount(100)
    #expect((ltxF - 1) % 8 == 0)
    let ltxD = VideoModel.ltx2Distilled.alignedDimensions(width: 750, height: 500)
    #expect(ltxD.width % 64 == 0 && ltxD.height % 64 == 0)

    // Wan 2.2 requires 4n+1 frames and multiples of 16
    let wanF = VideoModel.wan22TI2V5B.alignedFrameCount(80)
    #expect((wanF - 1) % 4 == 0)
    let wanD = VideoModel.wan22TI2V5B.alignedDimensions(width: 1280, height: 704)
    #expect(wanD.width == 1280 && wanD.height == 704)
}

@Test func ltx2AndWan2CLIArgumentsMatchRealBinaries() {
    let vr = VideoRunner()
    let tmp = FileManager.default.temporaryDirectory
    let startImg = tmp.appendingPathComponent("start.png")
    let endImg = tmp.appendingPathComponent("end.png")

    let ltxReq = VideoRequest(
        prompt: "Ocean storm waves",
        negativePrompt: "ignored in distilled",
        model: .ltx2Distilled,
        ltxPipeline: .distilled,
        width: 768,
        height: 512,
        numFrames: 97,
        fps: 24,
        enableAudio: true,
        enhancePrompt: true,
        startImage: startImg,
        endImage: endImg,
        outputDirectory: tmp
    )
    let ltxArgs = vr.buildLTX2Arguments(request: ltxReq, seed: 42, outputPath: tmp.appendingPathComponent("out.mp4"))
    #expect(ltxArgs.contains("--pipeline") && ltxArgs.contains("distilled"))
    #expect(ltxArgs.contains("--audio"))
    #expect(ltxArgs.contains("--enhance-prompt"))
    #expect(ltxArgs.contains("--image") && ltxArgs.contains(startImg.path))
    #expect(ltxArgs.contains("--end-image") && ltxArgs.contains(endImg.path))
    #expect(!ltxArgs.contains("--negative-prompt"))

    let wanReq = VideoRequest(
        prompt: "Kyoto lantern alley in rain",
        negativePrompt: "blurry, jitter",
        model: .wan22TI2V5B,
        wanScheduler: .dpmpp,
        width: 1280,
        height: 704,
        numFrames: 81,
        steps: 40,
        cfgScale: 5.0,
        startImage: startImg,
        trimFirstFrames: 1,
        outputDirectory: tmp
    )
    let wanDir = tmp.appendingPathComponent("wan_snapshot", isDirectory: true)
    let wanArgs = vr.buildWan2Arguments(request: wanReq, modelDir: wanDir, seed: 99, outputPath: tmp.appendingPathComponent("wan.mp4"))
    #expect(wanArgs.contains("--model-dir") && wanArgs.contains(wanDir.path))
    #expect(wanArgs.contains("--scheduler") && wanArgs.contains("dpm++"))
    #expect(wanArgs.contains("--negative-prompt"))
    #expect(wanArgs.contains("--trim-first-frames") && wanArgs.contains("1"))
    #expect(wanArgs.contains("--image") && wanArgs.contains(startImg.path))
}

@Test func videoEngineHealthCheckOnInstalledHost() async throws {
    if VideoRunner.locateVideoEngine().isReady {
        #expect(VideoRunner.locateVideoPython() != nil)
        let vr = VideoRunner()
        try await vr.verifyVideoEngineHealth()
    }
}

@Test func uvSpaceSafeTrampolineParserExtractsRealPython() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("imgflow_shebang_\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: tmp) }
    let trampoline = """
    #!/bin/sh
    '''exec' '/Users/demo/Library/Application Support/ImgFlow Studio/engine/tools/mflux/bin/python' "$0" "$@"
    ' '''
    import sys
    """
    try trampoline.write(to: tmp, atomically: true, encoding: .utf8)
    let parsed = StreamingProcessRunner.parsePythonFromWrapperScript(at: tmp)
    #expect(parsed?.path == "/Users/demo/Library/Application Support/ImgFlow Studio/engine/tools/mflux/bin/python")
    #expect(parsed?.path != "/bin/sh")
}

@Test func qwen21VsTurboMetadataAndSeedVR2CommitSHAGuard() throws {
    #expect(GenerationModel.fromMetadataString("Qwen/Qwen-Image-2.1-Turbo") == .qwenImage21Turbo)
    #expect(GenerationModel.fromMetadataString("qwen-image-2.1-turbo") == .qwenImage21Turbo)
    #expect(GenerationModel.fromMetadataString("Qwen/Qwen-Image-2.1") == .qwenImage21)

    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("imgflow_sha_\(UUID().uuidString)", isDirectory: true)
    // Commit SHA intentionally contains "3b" to prove we never false-positive on directory names.
    let snap = tmp.appendingPathComponent("hub/models--numz--SeedVR2_comfyUI/snapshots/deadbeef3b001122", isDirectory: true)
    try fm.createDirectory(at: snap, withIntermediateDirectories: true)
    try Data("stub".utf8).write(to: snap.appendingPathComponent("seedvr2_ema_7b_fp16.safetensors"))
    defer { try? fm.removeItem(at: tmp) }

    let store = ModelStore()
    let summary = store.scanCache(in: tmp)
    let s3b = summary.models.first { $0.modelKey == "seedvr2-3b" }
    #expect(s3b?.isInstalled == false)
}

@Test func imageProcessorRejectsInvalidDimensions() {
    let proc = ImageProcessor()
    let dummy = FileManager.default.temporaryDirectory.appendingPathComponent("missing.png")
    #expect(throws: Error.self) {
        try proc.resizeAndExport(source: dummy, destination: dummy, targetWidth: 0, targetHeight: 100, format: .png)
    }
}

@Test func streamingProcessRunnerDrainsTailWithoutTrailingNewline() async throws {
    final class Box: @unchecked Sendable {
        let lock = NSLock()
        var lines: [String] = []
        var progress: Double = 0
        func addLine(_ l: String) { lock.lock(); lines.append(l); lock.unlock() }
        func setProg(_ p: Double) { lock.lock(); progress = p; lock.unlock() }
    }
    let box = Box()
    try await StreamingProcessRunner.run(
        executable: URL(fileURLWithPath: "/bin/sh"),
        arguments: ["-c", #"printf '50%%|███| 8/16 [00:01<00:01]\nRESOLVED_SNAPSHOT_DIR=/tmp/ok'"#],
        environment: ProcessInfo.processInfo.environment,
        onLine: { box.addLine($0) },
        onProgress: { box.setProg($0) }
    )
    #expect(box.progress == 0.5)
    #expect(box.lines.contains("RESOLVED_SNAPSHOT_DIR=/tmp/ok"))
}

@Test func inpaintArgumentsMatchFibo2AndFluxFill() {
    let runner = EngineRunner()
    let tmp = FileManager.default.temporaryDirectory
    let src = tmp.appendingPathComponent("photo.png")
    let mask = tmp.appendingPathComponent("mask.png")
    let out = tmp.appendingPathComponent("out.png")

    let fiboReq = InpaintRequest(sourceImage: src, maskImage: mask, prompt: "Replace with red vintage jacket", model: .fibo2EditTurbo, steps: 8, guidance: 3.5, lowRAM: true, outputDirectory: tmp)
    let fiboArgs = runner.buildInpaintArguments(request: fiboReq, width: 1024, height: 1024, seed: 12, outputPath: out)
    #expect(fiboArgs.contains("--image-paths") && fiboArgs.contains("--mask-path"))
    #expect(!fiboArgs.contains("--vae-tiling"))

    let fillReq = InpaintRequest(sourceImage: src, maskImage: mask, prompt: "Remove power lines", model: .fluxDevFill, steps: 20, guidance: 30.0, lowRAM: true, outputDirectory: tmp)
    let fillArgs = runner.buildInpaintArguments(request: fillReq, width: 1024, height: 1024, seed: 13, outputPath: out)
    #expect(fillArgs.contains("--image-path") && fillArgs.contains("--masked-image-path"))
    #expect(fillArgs.contains("--vae-tiling"))
}

@Test func maskPNGRenderingAndPhotoAdjustmentsRoundTrip() throws {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("imgflow_v4_\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: tmp) }

    let proc = ImageProcessor()
    let maskURL = tmp.appendingPathComponent("mask.png")
    let strokes = [
        MaskBrushStroke(points: [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)], normalizedRadius: 0.1, isEraser: false),
        MaskBrushStroke(points: [CGPoint(x: 0.5, y: 0.5)], normalizedRadius: 0.04, isEraser: true),
    ]
    try proc.renderMaskPNG(strokes: strokes, width: 256, height: 256, invert: false, outputURL: maskURL)
    let maskInfo = proc.inspectImage(at: maskURL)
    #expect(maskInfo.width == 256 && maskInfo.height == 256)

    // Test real-time CoreImage PhotoAdjustments preview & full-res export
    let gradedURL = tmp.appendingPathComponent("graded.jpg")
    let look = FilmLookPreset.kodakWarm.adjustments
    #expect(!look.isIdentity)
    let previewCG = proc.renderAdjustedPreviewCGImage(source: maskURL, adjustments: look, maxPixelSize: 128)
    #expect(previewCG != nil)
    try proc.applyPhotoAdjustments(source: maskURL, adjustments: look, destination: gradedURL, format: .jpeg, quality: 0.92)
    let gradedInfo = proc.inspectImage(at: gradedURL)
    #expect(gradedInfo.width == 256 && gradedInfo.height == 256)
}

@Test func favoritesPersistenceRoundTrip() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("imgflow_fav_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let store = StudioLibraryStore(baseDirectory: tmp)
    let favs: Set<String> = ["/tmp/a.heic", "/tmp/b.mp4"]
    try store.saveFavorites(favs)
    #expect(store.loadFavorites() == favs)
}
