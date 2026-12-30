import SwiftUI
import AppKit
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

/// Thread-safe in-memory thumbnail cache for smooth 120fps gallery & preview scrolling.
final class StudioImageCache: @unchecked Sendable {
    static let shared = StudioImageCache()
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 260
        c.totalCostLimit = 180 * 1024 * 1024
        return c
    }()

    func image(for key: String) -> NSImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: NSImage, for key: String) {
        let cost = Int(image.size.width * image.size.height * 4)
        cache.setObject(image, forKey: key as NSString, cost: max(1, cost))
    }
}

struct AsyncDiskImage: View {
    let url: URL
    var contentMode: ContentMode = .fit
    var maxPixelSize: Int? = nil
    var frameIndex: Int = 0
    var enableDragOut: Bool = true

    @State private var image: NSImage? = nil

    private var cacheKey: String {
        "\(url.path)#f\(frameIndex)#m\(maxPixelSize ?? 0)"
    }

    var body: some View {
        Group {
            if let image {
                if enableDragOut {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .onDrag {
                            NSItemProvider(contentsOf: url) ?? NSItemProvider()
                        }
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                }
            } else {
                ZStack {
                    Color.secondary.opacity(0.08)
                    ProgressView().controlSize(.small)
                }
            }
        }
        .task(id: cacheKey) {
            if let cached = StudioImageCache.shared.image(for: cacheKey) {
                self.image = cached
                return
            }
            let target = url
            let maxPx = maxPixelSize
            let idx = frameIndex
            let key = cacheKey
            let loaded: NSImage? = await Task.detached(priority: .userInitiated) {
                let proc = ImageProcessor()
                let cg: CGImage?
                if let maxPx {
                    cg = proc.loadThumbnailCGImage(from: target, maxPixelSize: maxPx, frameIndex: idx)
                } else if idx > 0 {
                    cg = proc.loadCGImage(from: target, frameIndex: idx)
                } else {
                    if let img = NSImage(contentsOf: target) {
                        StudioImageCache.shared.store(img, for: key)
                        return img
                    }
                    cg = proc.loadCGImage(from: target, frameIndex: 0)
                }
                guard let cg else { return nil }
                let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                StudioImageCache.shared.store(ns, for: key)
                return ns
            }.value
            self.image = loaded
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
            beforeImg = await Task.detached { NSImage(contentsOf: u) }.value
        }
        .task(id: afterURL) {
            let u = afterURL
            afterImg = await Task.detached { NSImage(contentsOf: u) }.value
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
            self.frames = extracted
        }
        .task(id: isPlaying) {
            guard isPlaying, frames.count >= 2 else { return }
            while !Task.isCancelled && isPlaying {
                try? await Task.sleep(for: .seconds(1.1))
                guard isPlaying, !frames.isEmpty else { break }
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

struct ImageFileDropZone: View {
    let title: String
    let subtitle: String
    let allowMultiple: Bool
    let onSelect: ([URL]) -> Void

    @State private var isTargeted = false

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
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    let ext = url.pathExtension.lowercased()
                    guard ["png", "jpg", "jpeg", "heic", "webp", "tiff"].contains(ext) else { return }
                    Task { @MainActor in onSelect([url]) }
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
                        .font(.caption2.weight(.medium))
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
