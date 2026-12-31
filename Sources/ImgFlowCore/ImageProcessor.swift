import Foundation
import CoreGraphics
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision
import AVFoundation
import AppKit

public enum ImageProcessorError: LocalizedError, Sendable {
    case unreadableImage(URL)
    case invalidDimensions(Int, Int)
    case renderFailed(String)
    case invalidFrameCount(Int)
    case metadataFailed
    case writeFailed(URL)
    case systemSyncFailed(String)
    case noForegroundSubject

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let u): return "Could not read image: \(u.lastPathComponent)"
        case .invalidDimensions(let w, let h): return "Invalid target dimensions: \(w)×\(h)."
        case .renderFailed(let m): return "Image processing failed: \(m)"
        case .invalidFrameCount(let c): return "Dynamic HEIC requires at least 2 frames (got \(c))."
        case .metadataFailed: return "Failed to encode Apple h24 Dynamic Wallpaper XMP metadata."
        case .writeFailed(let u): return "Failed to write image: \(u.path)"
        case .systemSyncFailed(let m): return "Wallpaper sync failed: \(m)"
        case .noForegroundSubject: return "Apple Vision could not isolate a distinct foreground subject in this image."
        }
    }
}

public struct ImageProcessor: Sendable {
    // CIContext is documented thread-safe and expensive to allocate per call.
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])

    public init() {}

    /// High-quality Lanczos scale + center-crop to exact target dimensions, honoring EXIF orientation.
    public func resizeAndExport(
        source: URL,
        destination: URL,
        targetWidth: Int,
        targetHeight: Int,
        format: OutputImageFormat,
        quality: Double = 0.94,
        preserveMetadataFrom: URL? = nil
    ) throws {
        guard targetWidth >= 16, targetHeight >= 16, targetWidth <= 16384, targetHeight <= 16384 else {
            throw ImageProcessorError.invalidDimensions(targetWidth, targetHeight)
        }

        guard let ciOriented = CIImage(contentsOf: source, options: [.applyOrientationProperty: true]) else {
            throw ImageProcessorError.unreadableImage(source)
        }

        let srcW = Double(ciOriented.extent.width)
        let srcH = Double(ciOriented.extent.height)
        guard srcW > 0, srcH > 0 else {
            throw ImageProcessorError.unreadableImage(source)
        }
        let dstW = Double(targetWidth)
        let dstH = Double(targetHeight)

        let finalCG: CGImage
        if Int(srcW.rounded()) == targetWidth && Int(srcH.rounded()) == targetHeight {
            guard let cg = Self.sharedCIContext.createCGImage(ciOriented, from: ciOriented.extent) else {
                throw ImageProcessorError.renderFailed("Failed to rasterize oriented image")
            }
            finalCG = cg
        } else {
            let scale = max(dstW / srcW, dstH / srcH)
            guard let lanczos = CIFilter(name: "CILanczosScaleTransform") else {
                throw ImageProcessorError.renderFailed("CILanczosScaleTransform unavailable")
            }
            lanczos.setValue(ciOriented, forKey: kCIInputImageKey)
            lanczos.setValue(scale, forKey: kCIInputScaleKey)
            lanczos.setValue(1.0, forKey: kCIInputAspectRatioKey)

            guard let scaled = lanczos.outputImage else {
                throw ImageProcessorError.renderFailed("Lanczos output nil")
            }

            let scaledRect = scaled.extent
            let cropX = scaledRect.origin.x + (scaledRect.width - dstW) / 2.0
            let cropY = scaledRect.origin.y + (scaledRect.height - dstH) / 2.0
            let cropRect = CGRect(x: cropX.rounded(), y: cropY.rounded(), width: dstW, height: dstH)

            guard let rasterized = Self.sharedCIContext.createCGImage(scaled, from: cropRect) else {
                throw ImageProcessorError.renderFailed("Failed to rasterize cropped image")
            }
            finalCG = rasterized
        }

        try writeCGImage(finalCG, to: destination, format: format, quality: quality, preserveMetadataFrom: preserveMetadataFrom)
    }

    /// Exports an image directly to another format without resizing.
    public func convertImage(source: URL, destination: URL, format: OutputImageFormat, quality: Double = 0.94) throws {
        guard let ciOriented = CIImage(contentsOf: source, options: [.applyOrientationProperty: true]),
              let cg = Self.sharedCIContext.createCGImage(ciOriented, from: ciOriented.extent) else {
            throw ImageProcessorError.unreadableImage(source)
        }
        try writeCGImage(cg, to: destination, format: format, quality: quality, preserveMetadataFrom: source)
    }

    /// Zero-download, Neural-Engine foreground cutout using macOS Apple Vision. Outputs a transparent PNG.
    public func removeBackground(source: URL, destination: URL) throws {
        guard let ciSource = CIImage(contentsOf: source, options: [.applyOrientationProperty: true]) else {
            throw ImageProcessorError.unreadableImage(source)
        }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: ciSource, options: [:])
        try handler.perform([request])

        guard let obs = request.results?.first, !obs.allInstances.isEmpty else {
            throw ImageProcessorError.noForegroundSubject
        }

        let maskedBuffer = try obs.generateMaskedImage(
            ofInstances: obs.allInstances,
            from: handler,
            croppedToInstancesExtent: false
        )
        let maskedCI = CIImage(cvPixelBuffer: maskedBuffer)
        guard let finalCG = Self.sharedCIContext.createCGImage(maskedCI, from: maskedCI.extent) else {
            throw ImageProcessorError.renderFailed("Failed to render foreground cutout.")
        }
        try writeCGImage(finalCG, to: destination, format: .png, quality: 1.0, preserveMetadataFrom: source)
    }

    /// Renders normalized brush strokes into a crisp white-on-black mask PNG for mflux inpainting.
    public func renderMaskPNG(
        strokes: [MaskBrushStroke],
        width: Int,
        height: Int,
        invert: Bool = false,
        outputURL: URL
    ) throws {
        guard width >= 16, height >= 16, width <= 16384, height <= 16384 else {
            throw ImageProcessorError.invalidDimensions(width, height)
        }
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            throw ImageProcessorError.renderFailed("Failed to create grayscale mask context.")
        }

        // Fill background: black (unmasked) or white if inverted
        ctx.setFillColor(gray: invert ? 1.0 : 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let minDim = CGFloat(min(width, height))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for stroke in strokes where !stroke.points.isEmpty {
            let paintWhite = invert ? stroke.isEraser : !stroke.isEraser
            let gray: CGFloat = paintWhite ? 1.0 : 0.0
            let radius = max(2.0, stroke.normalizedRadius * minDim)
            ctx.setStrokeColor(gray: gray, alpha: 1.0)
            ctx.setFillColor(gray: gray, alpha: 1.0)
            ctx.setLineWidth(radius * 2.0)

            // Convert SwiftUI top-left normalized coords to CoreGraphics bottom-left coords
            let cgPts = stroke.points.map { CGPoint(x: $0.x * CGFloat(width), y: (1.0 - $0.y) * CGFloat(height)) }
            if cgPts.count == 1 {
                let p = cgPts[0]
                ctx.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
            } else {
                ctx.beginPath()
                ctx.move(to: cgPts[0])
                for p in cgPts.dropFirst() { ctx.addLine(to: p) }
                ctx.strokePath()
            }
        }

        guard let maskCG = ctx.makeImage() else {
            throw ImageProcessorError.renderFailed("Failed to extract mask CGImage.")
        }
        try writeCGImage(maskCG, to: outputURL, format: .png, quality: 1.0, preserveMetadataFrom: nil)
    }

    /// Renders a live downsampled preview CGImage with non-destructive CoreImage photo adjustments applied.
    public func renderAdjustedPreviewCGImage(
        source: URL,
        adjustments: PhotoAdjustments,
        maxPixelSize: Int = 1400
    ) -> CGImage? {
        guard let baseCG = loadThumbnailCGImage(from: source, maxPixelSize: maxPixelSize) else { return nil }
        if adjustments.isIdentity { return baseCG }
        let ci = CIImage(cgImage: baseCG)
        let graded = adjustments.apply(to: ci)
        return Self.sharedCIContext.createCGImage(graded, from: ci.extent)
    }

    /// Applies non-destructive CoreImage photo adjustments at full source resolution and writes a new file preserving EXIF.
    public func applyPhotoAdjustments(
        source: URL,
        adjustments: PhotoAdjustments,
        destination: URL,
        format: OutputImageFormat,
        quality: Double = 0.94
    ) throws {
        guard let ciOriented = CIImage(contentsOf: source, options: [.applyOrientationProperty: true]) else {
            throw ImageProcessorError.unreadableImage(source)
        }
        let graded = adjustments.isIdentity ? ciOriented : adjustments.apply(to: ciOriented)
        guard let finalCG = Self.sharedCIContext.createCGImage(graded, from: ciOriented.extent) else {
            throw ImageProcessorError.renderFailed("Failed to render adjusted image.")
        }
        try writeCGImage(finalCG, to: destination, format: format, quality: quality, preserveMetadataFrom: source)
    }

    /// Extracts real video dimensions & duration using AVAsset (for Gallery metadata).
    public func inspectVideo(at url: URL) async -> (width: Int, height: Int, duration: Double) {
        let asset = AVURLAsset(url: url)
        let dur = (try? await asset.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
        if let track = (try? await asset.loadTracks(withMediaType: .video))?.first,
           let natSize = try? await track.load(.naturalSize),
           let transform = try? await track.load(.preferredTransform) {
            let rect = CGRect(origin: .zero, size: natSize).applying(transform)
            return (Int(abs(rect.width).rounded()), Int(abs(rect.height).rounded()), dur.isFinite ? dur : 0)
        }
        return (0, 0, dur.isFinite ? dur : 0)
    }

    /// Generates a real video frame thumbnail CGImage via AVAssetImageGenerator.
    public func loadVideoThumbnailCGImage(from url: URL, maxPixelSize: Int = 640, atSeconds: Double = 0.25) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        let targetTime = CMTime(seconds: max(0, atSeconds), preferredTimescale: 600)
        if let cg = try? await gen.image(at: targetTime).image {
            return cg
        }
        return try? await gen.image(at: .zero).image
    }

    /// Extracts a full-resolution PNG still frame from a video file (so it can be upscaled or re-edited).
    public func extractVideoFrame(from url: URL, atSeconds: Double = 0.0, destination: URL) async throws {
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        let targetTime = CMTime(seconds: max(0, atSeconds), preferredTimescale: 600)
        let cg: CGImage
        if let exact = try? await gen.image(at: targetTime).image {
            cg = exact
        } else if let first = try? await gen.image(at: .zero).image {
            cg = first
        } else {
            throw ImageProcessorError.renderFailed("Could not extract frame from \(url.lastPathComponent)")
        }
        try writeCGImage(cg, to: destination, format: .png, quality: 1.0, preserveMetadataFrom: nil)
    }

    private func writeCGImage(
        _ image: CGImage,
        to destination: URL,
        format: OutputImageFormat,
        quality: Double,
        preserveMetadataFrom: URL?
    ) throws {
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)

        let utType: UTType = switch format {
        case .png: .png
        case .jpeg: .jpeg
        case .heic: .heic
        case .tiff: .tiff
        }

        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, utType.identifier as CFString, 1, nil) else {
            throw ImageProcessorError.writeFailed(destination)
        }

        var props: [CFString: Any] = [:]
        if format == .jpeg || format == .heic {
            props[kCGImageDestinationLossyCompressionQuality] = quality
        }
        if let metaURL = preserveMetadataFrom,
           let srcMeta = CGImageSourceCreateWithURL(metaURL as CFURL, nil),
           let meta = CGImageSourceCopyPropertiesAtIndex(srcMeta, 0, nil) as? [CFString: Any] {
            if let exifDict = meta[kCGImagePropertyExifDictionary] {
                props[kCGImagePropertyExifDictionary] = exifDict
            }
            if var tiffDict = meta[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                // Pixels are already upright; drop stale orientation so viewers don't rotate twice.
                tiffDict.removeValue(forKey: kCGImagePropertyTIFFOrientation)
                if !tiffDict.isEmpty { props[kCGImagePropertyTIFFDictionary] = tiffDict }
            }
            if format == .png, let pngDict = meta[kCGImagePropertyPNGDictionary] {
                props[kCGImagePropertyPNGDictionary] = pngDict
            }
        }

        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw ImageProcessorError.writeFailed(destination)
        }
    }

    /// Packs N frames into a native macOS `apple_desktop:h24` Dynamic Wallpaper `.heic`.
    public func buildDynamicHEIC(
        frames: [(url: URL, timeFraction: Double)],
        lightIndex: Int,
        darkIndex: Int,
        outputURL: URL,
        quality: Double = 0.92
    ) throws {
        guard frames.count >= 2 else {
            throw ImageProcessorError.invalidFrameCount(frames.count)
        }

        var cgImages: [CGImage] = []
        cgImages.reserveCapacity(frames.count)
        for frame in frames {
            guard let img = loadCGImage(from: frame.url) else {
                throw ImageProcessorError.unreadableImage(frame.url)
            }
            cgImages.append(img)
        }

        let ti: [[String: Any]] = frames.enumerated().map { (i, f) in
            ["i": i, "t": f.timeFraction]
        }
        let h24Dict: [String: Any] = [
            "ap": ["l": min(lightIndex, frames.count - 1), "d": min(darkIndex, frames.count - 1)],
            "ti": ti
        ]

        let plistData = try PropertyListSerialization.data(fromPropertyList: h24Dict, format: .binary, options: 0)
        let b64 = plistData.base64EncodedString()

        let meta = CGImageMetadataCreateMutable()
        let ns = "http://ns.apple.com/namespace/1.0/" as CFString
        let prefix = "apple_desktop" as CFString
        guard CGImageMetadataRegisterNamespaceForPrefix(meta, ns, prefix, nil),
              let tag = CGImageMetadataTagCreate(ns, prefix, "h24" as CFString, .string, b64 as CFString),
              CGImageMetadataSetTagWithPath(meta, nil, "apple_desktop:h24" as CFString, tag) else {
            throw ImageProcessorError.metadataFailed
        }

        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.heic.identifier as CFString, cgImages.count, nil) else {
            throw ImageProcessorError.writeFailed(outputURL)
        }

        let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImageAndMetadata(dest, cgImages[0], meta, opts as CFDictionary)
        for i in 1..<cgImages.count {
            CGImageDestinationAddImage(dest, cgImages[i], opts as CFDictionary)
        }

        guard CGImageDestinationFinalize(dest) else {
            throw ImageProcessorError.writeFailed(outputURL)
        }
    }

    /// Reads the `apple_desktop:h24` schedule (frame indices + 24-hour time fractions) from a Dynamic `.heic`.
    public func extractDynamicFrames(from url: URL) -> [DynamicFrameInfo] {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
        let count = CGImageSourceGetCount(src)
        guard count >= 2 else { return [] }

        if let xmp = CGImageSourceCopyMetadataAtIndex(src, 0, nil),
           let tag = CGImageMetadataCopyTagWithPath(xmp, nil, "apple_desktop:h24" as CFString),
           let b64 = CGImageMetadataTagCopyValue(tag) as? String,
           let plistData = Data(base64Encoded: b64),
           let dict = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
           let ti = dict["ti"] as? [[String: Any]] {
            let parsed = ti.compactMap { entry -> DynamicFrameInfo? in
                guard let idx = entry["i"] as? Int, let t = entry["t"] as? Double, idx >= 0, idx < count else {
                    return nil
                }
                return DynamicFrameInfo(index: idx, timeFraction: t)
            }.sorted { $0.timeFraction < $1.timeFraction }
            if !parsed.isEmpty { return parsed }
        }

        return (0..<count).map { i in
            DynamicFrameInfo(index: i, timeFraction: Double(i) / Double(count))
        }
    }

    public func inspectImage(at url: URL) -> (width: Int, height: Int, frameCount: Int, isDynamicHEIC: Bool, metadata: MFluxMetadata) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return (0, 0, 0, false, MFluxMetadata())
        }
        let count = CGImageSourceGetCount(src)
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let w = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let h = props?[kCGImagePropertyPixelHeight] as? Int ?? 0

        var isDyn = false
        if count >= 2, let xmp = CGImageSourceCopyMetadataAtIndex(src, 0, nil) {
            if CGImageMetadataCopyTagWithPath(xmp, nil, "apple_desktop:h24" as CFString) != nil ||
               CGImageMetadataCopyTagWithPath(xmp, nil, "apple_desktop:solar" as CFString) != nil {
                isDyn = true
            }
        }

        let meta = parseMFluxMetadata(from: props)
        return (w, h, count, isDyn, meta)
    }

    private func parseMFluxMetadata(from props: [CFString: Any]?) -> MFluxMetadata {
        guard let props else { return MFluxMetadata() }
        var commentText: String?
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let uc = exif[kCGImagePropertyExifUserComment] as? String {
            commentText = uc
        } else if let png = props[kCGImagePropertyPNGDictionary] as? [CFString: Any],
                  let desc = png[kCGImagePropertyPNGDescription] as? String {
            commentText = desc
        }
        guard let raw = commentText else { return MFluxMetadata() }
        return Self.parseMFluxJSONString(raw)
    }

    public static func parseMFluxJSONString(_ raw: String) -> MFluxMetadata {
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return MFluxMetadata()
        }
        let prompt = json["prompt"] as? String
        let neg = json["negative_prompt"] as? String
        let seed = json["seed"] as? Int
        let steps = (json["steps"] as? Int) ?? (json["num_inference_steps"] as? Int)
        let guidance = json["guidance"] as? Double
        let model = (json["model"] as? String) ?? (json["model_name"] as? String)
        let quantize: String?
        if let qInt = json["quantize"] as? Int {
            quantize = String(qInt)
        } else {
            quantize = json["quantize"] as? String
        }
        return MFluxMetadata(
            prompt: prompt,
            negativePrompt: neg,
            seed: seed,
            steps: steps,
            guidance: guidance,
            model: model,
            quantize: quantize
        )
    }

    public func loadCGImage(from url: URL, frameIndex: Int = 0) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, frameIndex, nil)
    }

    public func loadThumbnailCGImage(from url: URL, maxPixelSize: Int = 640, frameIndex: Int = 0) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, frameIndex, opts as CFDictionary)
    }

    /// Sets a wallpaper on all connected displays via System Events using argv (zero AppleScript injection risk).
    public func applyDesktopWallpaper(url: URL) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = [
            "-e", "on run argv",
            "-e", "tell application \"System Events\" to tell every desktop to set picture to POSIX file (item 1 of argv)",
            "-e", "end run",
            url.path,
        ]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            throw ImageProcessorError.systemSyncFailed("osascript exited with status \(proc.terminationStatus)")
        }
    }

    /// Syncs `.heic` wallpapers from `wallpaperDir` into `WallpaperImageExtension`'s sandbox container.
    /// Uses exact directory-prefix matching so unrelated user photos in other folders are never removed.
    @discardableResult
    public func syncWallpapersToSystemSettings(wallpaperDir: URL, reopenSettings: Bool = false) throws -> (total: Int, added: Int) {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let plistURL = home.appendingPathComponent("Library/Containers/com.apple.wallpaper.extension.image/Data/Library/Preferences/com.apple.wallpaper.extension.image.plist")
        let cacheDir = home.appendingPathComponent("Library/Containers/com.apple.wallpaper.extension.image/Data/Library/Caches", isDirectory: true)

        guard fm.fileExists(atPath: plistURL.path) else {
            throw ImageProcessorError.systemSyncFailed("WallpaperImageExtension preferences not found on this macOS version.")
        }
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        if reopenSettings {
            _ = try? runSimple("/usr/bin/osascript", ["-e", "tell application \"System Settings\" to quit"])
        }
        _ = try? runSimple("/usr/bin/killall", ["WallpaperImageExtension"])

        let data = try Data(contentsOf: plistURL)
        guard var root = try PropertyListSerialization.propertyList(from: data, options: .mutableContainersAndLeaves, format: nil) as? [String: Any] else {
            throw ImageProcessorError.systemSyncFailed("Could not decode WallpaperImageExtension plist.")
        }

        let normalizedDirURL = wallpaperDir.standardizedFileURL
        var dirPrefix = normalizedDirURL.absoluteString
        if !dirPrefix.hasSuffix("/") { dirPrefix += "/" }

        var kept: [Data] = []
        var existingByURL: [String: Data] = [:]
        if let oldFiles = root["ChoiceRequests.ImageFiles"] as? [Data] {
            for raw in oldFiles {
                if let obj = try? PropertyListSerialization.propertyList(from: raw, format: nil) as? [String: Any],
                   let orig = obj["originalURL"] as? [String: Any],
                   let rel = orig["relative"] as? String {
                    let isDirectHeicInManagedDir = rel.hasPrefix(dirPrefix)
                        && !rel.dropFirst(dirPrefix.count).contains("/")
                        && rel.lowercased().hasSuffix(".heic")
                    if isDirectHeicInManagedDir {
                        existingByURL[rel] = raw
                    } else {
                        kept.append(raw)
                    }
                } else {
                    kept.append(raw)
                }
            }
        }

        let topItems = (try? fm.contentsOfDirectory(
            at: normalizedDirURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        // 1. Sync root-level .heic files into ChoiceRequests.ImageFiles
        let heics = topItems
            .filter { $0.pathExtension.lowercased() == "heic" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var newEntries: [Data] = []
        var added = 0
        let now = Date()
        for (idx, srcURL) in heics.enumerated() {
            let rel = srcURL.standardizedFileURL.absoluteString
            if let existing = existingByURL[rel] {
                newEntries.append(existing)
                continue
            }
            let copyURL = cacheDir.appendingPathComponent("\(UUID().uuidString).heic")
            try? fm.removeItem(at: copyURL)
            try fm.copyItem(at: srcURL, to: copyURL)
            let bm = try srcURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            let entry: [String: Any] = [
                "dateAdded": now.addingTimeInterval(Double(idx) * 0.01),
                "originalURL": ["relative": rel],
                "originalURLBookmarkData": bm,
                "copyURL": ["relative": copyURL.absoluteString],
                "originatingBundleIdentifier": "com.apple.systemevents",
                "originatingBundleName": "System Events"
            ]
            let encoded = try PropertyListSerialization.data(fromPropertyList: entry, format: .binary, options: 0)
            newEntries.append(encoded)
            added += 1
        }
        root["ChoiceRequests.ImageFiles"] = newEntries + kept

        // 2. Sync category subfolders containing .heic files into ChoiceRequests.ImageFolders
        var keptFolders: [Data] = []
        var existingFolderIDs: [String: String] = [:]
        if let oldFolders = root["ChoiceRequests.ImageFolders"] as? [Data] {
            for raw in oldFolders {
                if let obj = try? PropertyListSerialization.propertyList(from: raw, format: nil) as? [String: Any],
                   let orig = obj["originalURL"] as? [String: Any],
                   let rel = orig["relative"] as? String,
                   rel.hasPrefix(dirPrefix) {
                    if let id = obj["id"] as? String {
                        existingFolderIDs[rel] = id
                    }
                    for key in ["cloneURL", "copyURL"] {
                        if let c = obj[key] as? [String: Any],
                           let cRel = c["relative"] as? String,
                           let cURL = URL(string: cRel),
                           cURL.path.hasPrefix(cacheDir.path) {
                            try? fm.removeItem(at: cURL)
                        }
                    }
                } else {
                    keptFolders.append(raw)
                }
            }
        }

        let subdirs = topItems
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var newFolders: [Data] = []
        var folderWallpaperCount = 0
        for (idx, folderURL) in subdirs.enumerated() {
            let folderHeics = (try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil))?
                .filter { $0.pathExtension.lowercased() == "heic" } ?? []
            if folderHeics.isEmpty { continue }

            let normalizedFolder = folderURL.standardizedFileURL
            let rel = normalizedFolder.absoluteString
            let isNewFolder = existingFolderIDs[rel] == nil
            let uuid = existingFolderIDs[rel] ?? UUID().uuidString
            let cloneDir = cacheDir.appendingPathComponent(uuid, isDirectory: true)
            try? fm.removeItem(at: cloneDir)
            try fm.copyItem(at: normalizedFolder, to: cloneDir)

            let bm = try normalizedFolder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            let entry: [String: Any] = [
                "id": uuid,
                "dateAdded": now.addingTimeInterval(Double(subdirs.count - idx) * 0.01),
                "originalURL": ["relative": rel],
                "originalURLBookmarkData": bm,
                "cloneURL": ["relative": cloneDir.absoluteString],
                "copyURL": ["relative": cloneDir.absoluteString],
                "originatingBundleIdentifier": "com.apple.systemevents",
                "originatingBundleName": "System Events"
            ]
            let encoded = try PropertyListSerialization.data(fromPropertyList: entry, format: .binary, options: 0)
            newFolders.append(encoded)
            folderWallpaperCount += folderHeics.count
            if isNewFolder { added += folderHeics.count }
        }
        root["ChoiceRequests.ImageFolders"] = newFolders + keptFolders

        let outData = try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
        try outData.write(to: plistURL, options: .atomic)

        _ = try? runSimple("/usr/bin/killall", ["cfprefsd"])
        _ = try? runSimple("/usr/bin/killall", ["WallpaperImageExtension", "WallpaperAgent"])
        if reopenSettings {
            _ = try? runSimple("/usr/bin/open", ["x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"])
        }
        return (newEntries.count + folderWallpaperCount, added)
    }

    private func runSimple(_ path: String, _ args: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}
