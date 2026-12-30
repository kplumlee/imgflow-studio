import SwiftUI
import ImgFlowCore

struct GalleryView: View {
    @Environment(AppState.self) private var state
    @State private var filter: GalleryCategory = .all
    @State private var sortOrder: GallerySortOrder = .newest
    @State private var searchText: String = ""
    @State private var tileSize: Double = 230
    @State private var selectedItemID: URL? = nil
    @State private var pendingTrashItem: GalleryItem? = nil

    private var filteredItems: [GalleryItem] {
        let base = state.galleryItems.filter { item in
            let catOK: Bool
            switch filter {
            case .all: catOK = true
            case .favorites: catOK = state.isFavorite(item.url)
            default: catOK = (item.category == filter)
            }
            let searchOK = searchText.isEmpty ||
                item.title.localizedCaseInsensitiveContains(searchText) ||
                (item.embeddedPrompt?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (item.embeddedModel?.localizedCaseInsensitiveContains(searchText) ?? false)
            return catOK && searchOK
        }
        switch sortOrder {
        case .newest: return base.sorted { $0.modifiedAt > $1.modifiedAt }
        case .oldest: return base.sorted { $0.modifiedAt < $1.modifiedAt }
        case .nameAZ: return base.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .largest: return base.sorted { $0.fileSizeBytes > $1.fileSizeBytes }
        }
    }

    private var selectedItem: GalleryItem? {
        guard let id = selectedItemID else { return nil }
        return state.galleryItems.first { $0.id == id }
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: tileSize, maximum: tileSize + 80), spacing: 14)]
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Picker("Category", selection: $filter) {
                        ForEach(GalleryCategory.allCases) { c in
                            Text(c.rawValue).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 420)

                    TextField("Search titles, prompts, models…", text: $searchText)
                        .textFieldStyle(.roundedBorder)

                    Picker("Sort", selection: $sortOrder) {
                        ForEach(GallerySortOrder.allCases) { s in
                            Text(s.rawValue).tag(s)
                        }
                    }
                    .frame(width: 118)

                    Slider(value: $tileSize, in: 160...340)
                        .frame(width: 82)
                        .help("Thumbnail size")

                    Button {
                        state.refreshGallery()
                    } label: {
                        if state.isScanningGallery {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .help("Refresh Gallery (⌘R)")
                }
                .padding(12)

                Divider()

                if filteredItems.isEmpty {
                    ContentUnavailableView(
                        "No Matching Media",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("Generated images, videos, and 24H Dynamic Wallpapers will appear here automatically.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredItems) { item in
                                GalleryCard(
                                    item: item,
                                    isSelected: selectedItemID == item.id,
                                    isFavorite: state.isFavorite(item.url),
                                    tileHeight: tileSize * 0.48,
                                    onToggleFavorite: { state.toggleFavorite(item.url) }
                                )
                                    .onTapGesture(count: 2) {
                                        selectedItemID = item.id
                                        if item.isVideo {
                                            NSWorkspace.shared.open(item.url)
                                        } else {
                                            openImageLightbox(for: item)
                                        }
                                    }
                                    .onTapGesture {
                                        selectedItemID = item.id
                                    }
                                    .contextMenu {
                                        Button(state.isFavorite(item.url) ? "Remove Favorite ★" : "Favorite ★") {
                                            state.toggleFavorite(item.url)
                                        }
                                        Divider()
                                        if item.isVideo {
                                            Button("Open in QuickTime") { NSWorkspace.shared.open(item.url) }
                                            Button("Extract Still Frame (PNG)") { state.extractFrameFromVideo(item.url) }
                                            Button("Reveal in Finder") { state.revealInFinder(item.url) }
                                        } else {
                                            Button("Quick Inspect / Zoom") {
                                                openImageLightbox(for: item)
                                            }
                                            Button("Adjust & Color Grade…") { state.adjustSheetURL = item.url }
                                            Button("Inpaint (Brush)") { state.sendToInpaint(item.url) }
                                            Button("Animate in Video Studio") { state.sendToVideo(item.url) }
                                            Button("Set as Desktop Wallpaper") { state.applyDesktop(item.url) }
                                            Button("Remove Background (Apple Vision)") { state.removeBackground(from: item.url) }
                                            Button("Send to Edit") { state.sendToEdit(item.url) }
                                            Button("Send to Upscale") { state.sendToUpscale(item.url) }
                                            if item.embeddedPrompt != nil {
                                                Button("Reuse Full Recipe") { state.reuseMetadata(from: item) }
                                            }
                                            Divider()
                                            Button("Export / Resize…") { state.exportSheetURL = item.url }
                                            Button("Copy Image") { state.copyImageToClipboard(item.url) }
                                            Button("Reveal in Finder") { state.revealInFinder(item.url) }
                                        }
                                        Divider()
                                        Button("Move to Trash", role: .destructive) {
                                            pendingTrashItem = item
                                        }
                                    }
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .frame(minWidth: 560)

            // Right Inspector
            if let item = selectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if item.isVideo {
                            InspectorVideoPlayer(url: item.url, autoplay: false)
                                .frame(maxWidth: .infinity)
                                .frame(height: 220)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else if item.isDynamicHEIC {
                            DynamicWallpaperPlayer(url: item.url, height: 190)
                        } else {
                            AsyncDiskImage(url: item.url, maxPixelSize: 1200)
                                .frame(maxWidth: .infinity)
                                .frame(height: 210)
                                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .onTapGesture(count: 2) {
                                    openImageLightbox(for: item)
                                }
                        }

                        HStack {
                            Text(item.title)
                                .font(.headline)
                                .textSelection(.enabled)
                            Spacer()
                            Button {
                                state.toggleFavorite(item.url)
                            } label: {
                                Image(systemName: state.isFavorite(item.url) ? "star.fill" : "star")
                                    .foregroundStyle(state.isFavorite(item.url) ? .yellow : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Toggle Favorite")
                        }

                        HStack(spacing: 6) {
                            if item.isVideo {
                                let durStr = item.durationSeconds.map { String(format: " · %.1fs", $0) } ?? ""
                                MetricPill(text: "MP4\(durStr)", tint: .purple)
                            } else if item.isDynamicHEIC {
                                MetricPill(text: "24H · \(item.frameCount) Frames", tint: .accentColor)
                            }
                            if item.pixelWidth > 0 {
                                MetricPill(text: "\(item.pixelWidth)×\(item.pixelHeight)")
                            }
                            MetricPill(text: ByteCountFormatter.string(fromByteCount: item.fileSizeBytes, countStyle: .file))
                        }

                        if item.metadata.prompt != nil || item.metadata.model != nil || item.metadata.seed != nil {
                            StudioSectionCard(title: "Embedded Recipe (EXIF)") {
                                if let prompt = item.metadata.prompt {
                                    Text(prompt)
                                        .font(.caption)
                                        .textSelection(.enabled)
                                }
                                HStack(spacing: 6) {
                                    if let model = item.metadata.model {
                                        MetricPill(text: model, tint: .purple)
                                    }
                                    if let seed = item.metadata.seed {
                                        MetricPill(text: "Seed \(seed)")
                                    }
                                    if let steps = item.metadata.steps {
                                        MetricPill(text: "\(steps) steps")
                                    }
                                }
                            }
                        }

                        VStack(spacing: 8) {
                            if item.isVideo {
                                Button {
                                    NSWorkspace.shared.open(item.url)
                                } label: {
                                    Label("Open in QuickTime Player", systemImage: "play.rectangle.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)

                                Button("Extract Still Frame (PNG)") {
                                    state.extractFrameFromVideo(item.url)
                                }
                                .frame(maxWidth: .infinity)

                                Button("Reveal in Finder") { state.revealInFinder(item.url) }
                                    .frame(maxWidth: .infinity)
                            } else {
                                Button {
                                    state.applyDesktop(item.url)
                                } label: {
                                    Label("Set as Desktop Wallpaper", systemImage: "desktopcomputer")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)

                                HStack {
                                    Button("Zoom") { openImageLightbox(for: item) }
                                        .frame(maxWidth: .infinity)
                                    Button("Adjust") { state.adjustSheetURL = item.url }
                                        .frame(maxWidth: .infinity)
                                    Button("Inpaint") { state.sendToInpaint(item.url) }
                                        .frame(maxWidth: .infinity)
                                }

                                HStack {
                                    Button("Edit") { state.sendToEdit(item.url) }
                                        .frame(maxWidth: .infinity)
                                    Button("Upscale") { state.sendToUpscale(item.url) }
                                        .frame(maxWidth: .infinity)
                                    Button("Animate") { state.sendToVideo(item.url) }
                                        .frame(maxWidth: .infinity)
                                }

                                Button("Remove Background (Apple Vision)") {
                                    state.removeBackground(from: item.url)
                                }
                                .frame(maxWidth: .infinity)

                                if item.embeddedPrompt != nil {
                                    Button("Reuse Full Recipe in Generate") { state.reuseMetadata(from: item) }
                                        .frame(maxWidth: .infinity)
                                }

                                HStack {
                                    Button("Export…") { state.exportSheetURL = item.url }
                                        .frame(maxWidth: .infinity)
                                    Button("Copy") { state.copyImageToClipboard(item.url) }
                                        .frame(maxWidth: .infinity)
                                    Button("Finder") { state.revealInFinder(item.url) }
                                        .frame(maxWidth: .infinity)
                                }
                            }

                            Button("Move to Trash", role: .destructive) {
                                pendingTrashItem = item
                            }
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.top, 4)
                        }
                    }
                    .padding(16)
                }
                .frame(minWidth: 300, idealWidth: 340, maxWidth: 400)
            } else {
                ContentUnavailableView(
                    "Select an Item",
                    systemImage: "sidebar.right",
                    description: Text("Click any image, video, or 24H wallpaper to inspect details, scrub 24-hour lighting, remove backgrounds, animate, or apply to desktop.")
                )
                .frame(minWidth: 300, idealWidth: 340, maxWidth: 400)
            }
        }
        .confirmationDialog(
            "Move '\(pendingTrashItem?.title ?? "")' to Trash?",
            isPresented: Binding(
                get: { pendingTrashItem != nil },
                set: { if !$0 { pendingTrashItem = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                if let item = pendingTrashItem {
                    if selectedItemID == item.id { selectedItemID = nil }
                    state.trashGalleryItem(item)
                }
                pendingTrashItem = nil
            }
            Button("Cancel", role: .cancel) { pendingTrashItem = nil }
        }
    }

    private func openImageLightbox(for item: GalleryItem) {
        let imageURLs = filteredItems.filter { !$0.isVideo }.map(\.url)
        let idx = imageURLs.firstIndex(of: item.url) ?? 0
        state.openLightbox(urls: imageURLs, startAt: idx)
    }
}

private struct GalleryCard: View {
    let item: GalleryItem
    let isSelected: Bool
    let isFavorite: Bool
    let tileHeight: CGFloat
    let onToggleFavorite: () -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                if item.isVideo {
                    AsyncVideoThumbnail(url: item.url, maxPixelSize: 560)
                        .frame(height: max(96, tileHeight))
                        .frame(maxWidth: .infinity)
                        .clipped()
                } else {
                    AsyncDiskImage(url: item.url, contentMode: .fill, maxPixelSize: 560)
                        .frame(height: max(96, tileHeight))
                        .frame(maxWidth: .infinity)
                        .clipped()
                }
                HStack(spacing: 4) {
                    if isFavorite || isHovering {
                        Button(action: onToggleFavorite) {
                            Image(systemName: isFavorite ? "star.fill" : "star")
                                .font(.caption2)
                                .foregroundStyle(isFavorite ? .yellow : .white)
                                .padding(4)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    if item.isVideo {
                        let durLabel = item.durationSeconds.map { String(format: "%.1fs", $0) } ?? "VIDEO"
                        Text(durLabel)
                            .font(.caption2.bold().monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.ultraThinMaterial, in: Capsule())
                    } else if item.isDynamicHEIC {
                        Text("24H")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(item.title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            HStack {
                if item.pixelWidth > 0 {
                    Text("\(item.pixelWidth)×\(item.pixelHeight)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else if item.isVideo {
                    Text("MP4 Video")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount: item.fileSizeBytes, countStyle: .file))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : (isHovering ? Color.secondary.opacity(0.11) : Color.secondary.opacity(0.06)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovering = hovering }
        }
    }
}
