import SwiftUI
import AppKit
import AVKit
import UniformTypeIdentifiers
import ImgFlowCore

enum DisplayResolutionHelper {
    @MainActor
    static func mainDisplayPixelSize() -> (width: Int, height: Int) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return (5120, 1440)
        }
        let scale = screen.backingScaleFactor
        let w = Int((screen.frame.width * scale).rounded())
        let h = Int((screen.frame.height * scale).rounded())
        return (max(1280, w), max(720, h))
    }
}

/// Draws a native macOS progress bar overlay onto the app's Dock icon while any GPU job is active.
@MainActor
enum DockProgressController {
    private static var lastBucket: Int = -1

    static func update(progress: Double) {
        let clamped = min(1.0, max(0.0, progress))
        let bucket = Int((clamped * 50.0).rounded())
        guard bucket != lastBucket else { return }
        lastBucket = bucket

        guard let baseIcon = NSApp.applicationIconImage else { return }
        let size = NSSize(width: 128, height: 128)
        let img = NSImage(size: size)
        img.lockFocus()
        baseIcon.draw(in: NSRect(origin: .zero, size: size))

        // Crisp dark pill track at bottom of Dock icon
        let trackRect = NSRect(x: 12, y: 12, width: size.width - 24, height: 14)
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: 7, yRadius: 7)
        NSColor.black.withAlphaComponent(0.75).setFill()
        trackPath.fill()
        NSColor.white.withAlphaComponent(0.35).setStroke()
        trackPath.lineWidth = 1.0
        trackPath.stroke()

        let fillWidth = max(10, (trackRect.width - 4) * clamped)
        let fillRect = NSRect(x: trackRect.minX + 2, y: trackRect.minY + 2, width: fillWidth, height: trackRect.height - 4)
        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 5, yRadius: 5)
        NSColor.controlAccentColor.setFill()
        fillPath.fill()
        img.unlockFocus()

        NSApp.dockTile.contentView = NSImageView(image: img)
        NSApp.dockTile.display()
    }

    static func clear() {
        lastBucket = -1
        NSApp.dockTile.contentView = nil
        NSApp.dockTile.display()
    }
}

/// Thread-safe in-memory thumbnail cache keyed by path + mtime so overwritten files never display stale pixels.
final class StudioImageCache: @unchecked Sendable {
    static let shared = StudioImageCache()
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 240
        c.totalCostLimit = 180 * 1024 * 1024
        return c
    }()
    private let lock = NSLock()
    private var keysByPath: [String: Set<String>] = [:]

    func image(for key: String) -> NSImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: NSImage, for key: String, path: String) {
        let rep = image.representations.first
        let pw = rep?.pixelsWide ?? Int(image.size.width)
        let ph = rep?.pixelsHigh ?? Int(image.size.height)
        let cost = max(1, pw * ph * 4)
        cache.setObject(image, forKey: key as NSString, cost: cost)
        lock.lock()
        keysByPath[path, default: []].insert(key)
        lock.unlock()
    }

    func invalidate(url: URL) {
        lock.lock()
        let keys = keysByPath.removeValue(forKey: url.path) ?? []
        lock.unlock()
        for k in keys {
            cache.removeObject(forKey: k as NSString)
        }
    }
}

struct AsyncDiskImage: View {
    let url: URL
    var contentMode: ContentMode = .fit
    var maxPixelSize: Int? = nil
    var frameIndex: Int = 0
    var enableDragOut: Bool = true
    var bypassCache: Bool = false

    @State private var image: NSImage? = nil
    @State private var loadFailed = false

    private var taskKey: String {
        let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
        return "\(url.path)#\(Int(mtime))#f\(frameIndex)#m\(maxPixelSize ?? 0)"
    }

    var body: some View {
        Group {
            if let image {
                let imgView = Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                if enableDragOut {
                    imgView.onDrag {
                        NSItemProvider(object: url as NSURL)
                    }
                } else {
                    imgView
                }
            } else if loadFailed {
                ZStack {
                    Color.secondary.opacity(0.08)
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            } else {
                ZStack {
                    Color.secondary.opacity(0.08)
                    ProgressView().controlSize(.small)
                }
            }
        }
        .task(id: taskKey) {
            loadFailed = false
            let key = taskKey
            let shouldCache = !bypassCache && maxPixelSize != nil
            if shouldCache, let cached = StudioImageCache.shared.image(for: key) {
                self.image = cached
                return
            }
            let target = url
            let maxPx = maxPixelSize
            let idx = frameIndex
            let loaded: NSImage? = await Task.detached(priority: .userInitiated) {
                guard !Task.isCancelled else { return nil }
                let proc = ImageProcessor()
                let cg: CGImage?
                if let maxPx {
                    cg = proc.loadThumbnailCGImage(from: target, maxPixelSize: maxPx, frameIndex: idx)
                } else if idx > 0 {
                    cg = proc.loadCGImage(from: target, frameIndex: idx)
                } else {
                    if let img = NSImage(contentsOf: target) {
                        return img
                    }
                    cg = proc.loadCGImage(from: target, frameIndex: 0)
                }
                guard let cg else { return nil }
                let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                if shouldCache {
                    StudioImageCache.shared.store(ns, for: key, path: target.path)
                }
                return ns
            }.value
            guard !Task.isCancelled else { return }
            if let loaded {
                self.image = loaded
            } else {
                self.image = nil
                self.loadFailed = true
            }
        }
    }
}

struct BeforeAfterSlider: View {
    let beforeURL: URL
    let afterURL: URL
    @State private var split: CGFloat = 0.5
    @State private var sideBySide = false
    @State private var beforeImg: NSImage? = nil
    @State private var afterImg: NSImage? = nil

    var body: some View {
        VStack(spacing: 8) {
            if sideBySide {
                HStack(spacing: 8) {
                    labeledPane(beforeImg, label: "Before")
                    labeledPane(afterImg, label: "After")
                }
            } else {
                GeometryReader { geo in
                    ZStack {
                        Color.black.opacity(0.28)
                        if let afterImg {
                            Image(nsImage: afterImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                        if let beforeImg {
                            Image(nsImage: beforeImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .mask(
                                    HStack(spacing: 0) {
                                        Rectangle().frame(width: max(0, geo.size.width * split))
                                        Spacer(minLength: 0)
                                    }
                                )
                        }

                        let xPos = geo.size.width * split
                        Rectangle()
                            .fill(.white.opacity(0.92))
                            .frame(width: 2, height: geo.size.height)
                            .position(x: xPos, y: geo.size.height / 2)
                            .shadow(radius: 4)

                        Circle()
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Image(systemName: "arrow.left.and.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                            )
                            .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 1.5))
                            .frame(width: 34, height: 34)
                            .position(x: xPos, y: geo.size.height / 2)
                            .shadow(radius: 6)

                        VStack {
                            HStack {
                                labelPill("Before")
                                Spacer()
                                Button {
                                    withAnimation(.spring(duration: 0.25, bounce: 0.0)) { sideBySide = true }
                                } label: {
                                    Label("Side-by-Side", systemImage: "rectangle.split.2x1")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(.black.opacity(0.6), in: Capsule())
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                                labelPill("After")
                            }
                            .padding(12)
                            Spacer()
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                split = min(1.0, max(0.0, value.location.x / max(1, geo.size.width)))
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(duration: 0.3, bounce: 0.0)) {
                            split = 0.5
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .task(id: beforeURL) {
            let u = beforeURL
            let loaded: NSImage? = await Task.detached(priority: .userInitiated) {
                guard let cg = ImageProcessor().loadThumbnailCGImage(from: u, maxPixelSize: 2048) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }.value
            guard !Task.isCancelled else { return }
            beforeImg = loaded
        }
        .task(id: afterURL) {
            let u = afterURL
            let loaded: NSImage? = await Task.detached(priority: .userInitiated) {
                guard let cg = ImageProcessor().loadThumbnailCGImage(from: u, maxPixelSize: 2048) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }.value
            guard !Task.isCancelled else { return }
            afterImg = loaded
        }
    }

    private func labeledPane(_ img: NSImage?, label: String) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.28)
            if let img {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                labelPill(label)
                Spacer()
                if label == "After" {
                    Button {
                        withAnimation(.spring(duration: 0.25, bounce: 0.0)) { sideBySide = false }
                    } label: {
                        Label("Slider", systemImage: "slider.horizontal.below.rectangle")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.6), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func labelPill(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.black.opacity(0.65), in: Capsule())
            .foregroundStyle(.white)
    }
}

/// Interactive 24-hour Dynamic Wallpaper preview scrubber for any multi-frame `apple_desktop:h24` `.heic`.
struct DynamicWallpaperPlayer: View {
    let url: URL
    var height: CGFloat = 210

    @State private var frames: [DynamicFrameInfo] = []
    @State private var selectedPosition: Int = 0
    @State private var isPlaying = false

    private var activeFrame: DynamicFrameInfo? {
        guard !frames.isEmpty else { return nil }
        return frames[min(selectedPosition, frames.count - 1)]
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                AsyncDiskImage(
                    url: url,
                    contentMode: .fit,
                    maxPixelSize: 1600,
                    frameIndex: activeFrame?.index ?? 0,
                    enableDragOut: true
                )
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                if let active = activeFrame {
                    HStack(spacing: 6) {
                        Image(systemName: iconForFraction(active.timeFraction))
                            .foregroundStyle(.yellow)
                        Text("\(active.phaseLabel) · \(active.formattedClockTime)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(10)
                }
            }

            if frames.count >= 2 {
                HStack(spacing: 8) {
                    Button {
                        isPlaying.toggle()
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(isPlaying ? "Pause 24H preview" : "Cycle through 24H phases")

                    Slider(
                        value: Binding(
                            get: { Double(selectedPosition) },
                            set: {
                                isPlaying = false
                                selectedPosition = Int($0.rounded())
                            }
                        ),
                        in: 0...Double(max(1, frames.count - 1)),
                        step: 1
                    )

                    Text("\(selectedPosition + 1)/\(frames.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 30, alignment: .trailing)
                }

                HStack(spacing: 6) {
                    ForEach(Array(frames.enumerated()), id: \.element.id) { idx, frame in
                        Button {
                            isPlaying = false
                            withAnimation(.easeInOut(duration: 0.18)) {
                                selectedPosition = idx
                            }
                        } label: {
                            Text(frame.phaseLabel)
                                .font(.caption2.weight(idx == selectedPosition ? .semibold : .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    idx == selectedPosition ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.1),
                                    in: Capsule()
                                )
                                .foregroundStyle(idx == selectedPosition ? Color.accentColor : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .task(id: url) {
            isPlaying = false
            selectedPosition = 0
            let target = url
            let extracted = await Task.detached(priority: .userInitiated) {
                ImageProcessor().extractDynamicFrames(from: target)
            }.value
            guard !Task.isCancelled else { return }
            self.frames = extracted
        }
        .task(id: isPlaying) {
            guard isPlaying, frames.count >= 2 else { return }
            while !Task.isCancelled && isPlaying {
                do {
                    try await Task.sleep(for: .seconds(1.1))
                } catch {
                    break
                }
                guard !Task.isCancelled, isPlaying, !frames.isEmpty else { break }
                withAnimation(.easeInOut(duration: 0.25)) {
                    selectedPosition = (selectedPosition + 1) % frames.count
                }
            }
        }
    }

    private func iconForFraction(_ t: Double) -> String {
        switch t {
        case 0.16..<0.31: return "sunrise.fill"
        case 0.31..<0.66: return "sun.max.fill"
        case 0.66..<0.82: return "sunset.fill"
        default: return "moon.stars.fill"
        }
    }
}

/// Lifecycle-safe AVPlayer wrapper so SwiftUI body redraws never recreate or leak AVPlayer instances.
struct InspectorVideoPlayer: View {
    let url: URL
    var autoplay: Bool = false
    @State private var player: AVPlayer? = nil

    var body: some View {
        VideoPlayer(player: player)
            .task(id: url) {
                player?.pause()
                let next = AVPlayer(url: url)
                player = next
                if autoplay { next.play() }
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }
}

struct ImageFileDropZone: View {
    let title: String
    let subtitle: String
    let allowMultiple: Bool
    let onSelect: ([URL]) -> Void

    @State private var isTargeted = false

    nonisolated private static let allowedExts: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "tiff", "tif"]

    var body: some View {
        Button {
            pickFiles()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: isTargeted ? "arrow.down.circle.fill" : "photo.badge.plus")
                    .font(.system(size: 26))
                    .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                Text(title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        isTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                        style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [6])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isTargeted ? Color.accentColor.opacity(0.1) : Color.secondary.opacity(0.04))
                    )
            )
        }
        .buttonStyle(.plain)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            let targets = allowMultiple ? providers : Array(providers.prefix(1))
            guard !targets.isEmpty else { return false }

            final class OrderedCollector: @unchecked Sendable {
                private let lock = NSLock()
                private var items: [Int: URL] = [:]
                func set(_ url: URL, at index: Int) {
                    lock.lock(); items[index] = url; lock.unlock()
                }
                func ordered() -> [URL] {
                    lock.lock(); defer { lock.unlock() }
                    return items.keys.sorted().compactMap { items[$0] }
                }
            }

            let collector = OrderedCollector()
            let group = DispatchGroup()
            for (idx, provider) in targets.enumerated() {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    defer { group.leave() }
                    guard let url, Self.allowedExts.contains(url.pathExtension.lowercased()) else { return }
                    collector.set(url, at: idx)
                }
            }
            group.notify(queue: .main) {
                let urls = collector.ordered()
                if !urls.isEmpty {
                    onSelect(urls)
                }
            }
            return true
        }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = allowMultiple
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            onSelect(panel.urls)
        }
    }
}

@MainActor
func chooseDirectoryPanel(title: String, current: URL) -> URL? {
    let panel = NSOpenPanel()
    panel.title = title
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.directoryURL = current
    return panel.runModal() == .OK ? panel.url : nil
}

// MARK: - Shared Lean Studio Building Blocks

struct StudioSectionCard<Content: View>: View {
    let title: String
    var trailingBadge: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                if let trailingBadge {
                    Text(trailingBadge)
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(.primary.opacity(0.06), lineWidth: 0.5)
        )
    }
}

struct MetricPill: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.16), in: Capsule())
            .foregroundStyle(tint == .secondary ? .primary : tint)
    }
}

struct StatusToastPill: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThickMaterial, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            .padding(.bottom, 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct ActiveJobProgressBar: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let active = state.activeJob, case .running(let stage, let prog) = active.status {
            HStack(spacing: 12) {
                ProgressView(value: prog)
                    .frame(maxWidth: .infinity)
                let etaSuffix = state.formattedActiveETA(progress: prog).map { " · \($0)" } ?? ""
                Text("\(stage) — \(Int(prog * 100))%\(etaSuffix)")
                    .font(.caption.monospacedDigit())
                    .lineLimit(1)
                Button("Cancel") { state.cancelActiveJob() }
                    .controlSize(.small)
            }
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

/// Real first-frame video thumbnail with caching and clean play-badge overlay.
struct AsyncVideoThumbnail: View {
    let url: URL
    var maxPixelSize: Int = 560
    @State private var image: NSImage? = nil

    private var cacheKey: String {
        "vthumb#\(url.path)#\(maxPixelSize)"
    }

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [.indigo.opacity(0.45), .black.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            Image(systemName: "play.circle.fill")
                .font(.system(size: 32))
                .foregroundStyle(.white.opacity(0.92))
                .shadow(color: .black.opacity(0.5), radius: 6)
        }
        .task(id: cacheKey) {
            if let cached = StudioImageCache.shared.image(for: cacheKey) {
                self.image = cached
                return
            }
            let target = url
            let maxPx = maxPixelSize
            let key = cacheKey
            let loaded: NSImage? = await Task.detached(priority: .utility) {
                guard let cg = await ImageProcessor().loadVideoThumbnailCGImage(from: target, maxPixelSize: maxPx) else { return nil }
                let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                StudioImageCache.shared.store(ns, for: key, path: target.path)
                return ns
            }.value
            guard !Task.isCancelled else { return }
            self.image = loaded
        }
    }
}

struct LiveStepPreviewPane: View {
    let url: URL
    let label: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            AsyncDiskImage(url: url, contentMode: .fit, enableDragOut: false, bypassCache: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Label(label, systemImage: "waveform.path.ecg")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(12)
        }
    }
}

struct EngineSetupWarningBanner: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if !state.engineLocation.isReady {
            HStack {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.orange)
                Text("MLX Engine not set up yet.")
                    .font(.caption.weight(.medium))
                Spacer()
                Button("Run 1-Click Setup…") {
                    state.showOnboarding = true
                }
                .controlSize(.small)
            }
            .padding(10)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct StarterRecipeCard: View {
    let category: String
    let modelLabel: String
    let title: String
    let prompt: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    MetricPill(text: category, tint: .accentColor)
                    Spacer()
                    Text(modelLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Text(prompt)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

struct ConditioningImageRow: View {
    let labelPrefix: String
    let url: URL
    var strength: Binding<Double>? = nil
    var range: ClosedRange<Double> = 0.1...0.95
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                AsyncDiskImage(url: url, contentMode: .fill, maxPixelSize: 220, enableDragOut: false)
                    .frame(width: 60, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(labelPrefix)\(url.lastPathComponent)")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    if let strength {
                        Text(String(format: "Strength: %.0f%%", strength.wrappedValue * 100))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Clear", action: onClear)
                    .controlSize(.small)
            }
            if let strength {
                Slider(value: strength, in: range, step: 0.05)
            }
        }
    }
}

struct MonospaceLogBox: View {
    let lines: [String]
    var height: CGFloat = 104

    var body: some View {
        ScrollView {
            Text(lines.joined(separator: "\n"))
                .font(.caption2.monospaced())
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(height: height)
        .padding(8)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
    }
}
