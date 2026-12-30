import SwiftUI
import AppKit
import UniformTypeIdentifiers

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

struct AsyncDiskImage: View {
    let url: URL
    var contentMode: ContentMode = .fit
    @State private var image: NSImage? = nil

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    Color.secondary.opacity(0.08)
                    ProgressView().controlSize(.small)
                }
            }
        }
        .task(id: url) {
            let target = url
            let loaded: NSImage? = await Task.detached(priority: .userInitiated) {
                NSImage(contentsOf: target)
            }.value
            self.image = loaded
        }
    }
}

struct BeforeAfterSlider: View {
    let beforeURL: URL
    let afterURL: URL
    @State private var split: CGFloat = 0.5
    @State private var beforeImg: NSImage? = nil
    @State private var afterImg: NSImage? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.25)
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

                // Divider bar & handle
                let xPos = geo.size.width * split
                Rectangle()
                    .fill(.white.opacity(0.9))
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
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1.5))
                    .frame(width: 32, height: 32)
                    .position(x: xPos, y: geo.size.height / 2)
                    .shadow(radius: 6)

                VStack {
                    HStack {
                        labelPill("Before")
                        Spacer()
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
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .task(id: beforeURL) {
            let u = beforeURL
            beforeImg = await Task.detached { NSImage(contentsOf: u) }.value
        }
        .task(id: afterURL) {
            let u = afterURL
            afterImg = await Task.detached { NSImage(contentsOf: u) }.value
        }
    }

    private func labelPill(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.black.opacity(0.6), in: Capsule())
            .foregroundStyle(.white)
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
                    .font(.system(size: 28))
                    .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        isTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                        style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [6])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color.secondary.opacity(0.04))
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
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
    }
}
