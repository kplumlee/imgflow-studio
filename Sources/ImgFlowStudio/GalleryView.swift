import SwiftUI
import ImgFlowCore

struct GalleryView: View {
    @Environment(AppState.self) private var state
    @State private var filter: GalleryCategory = .all
    @State private var sortOrder: GallerySortOrder = .newest
    @State private var searchText: String = ""
    @State private var tileSize: Double = 230
    @State private var selectedItem: GalleryItem? = nil
    @State private var pendingTrashItem: GalleryItem? = nil

    private var filteredItems: [GalleryItem] {
        let base = state.galleryItems.filter { item in
            let catOK = (filter == .all || item.category == filter)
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
                    .frame(maxWidth: 310)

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
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Refresh Gallery (⌘R)")
                }
                .padding(12)

                Divider()

                if filteredItems.isEmpty {
                    ContentUnavailableView(
                        "No Matching Images",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("Generated images and 24H Dynamic Wallpapers will appear here automatically.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(Array(filteredItems.enumerated()), id: \.element.id) { idx, item in
                                GalleryCard(item: item, isSelected: selectedItem?.id == item.id, tileHeight: tileSize * 0.48)
                                    .onTapGesture(count: 2) {
                                        selectedItem = item
                                        state.openLightbox(urls: filteredItems.map(\.url), startAt: idx)
                                    }
                                    .onTapGesture {
                                        selectedItem = item
                                    }
                                    .contextMenu {
                                        Button("Quick Inspect / Zoom") {
                                            state.openLightbox(urls: filteredItems.map(\.url), startAt: idx)
                                        }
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
                        if item.isDynamicHEIC {
                            DynamicWallpaperPlayer(url: item.url, height: 190)
                        } else {
                            AsyncDiskImage(url: item.url, maxPixelSize: 1200)
                                .frame(maxWidth: .infinity)
                                .frame(height: 210)
                                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .onTapGesture(count: 2) {
                                    state.openLightbox(urls: [item.url])
                                }
                        }

                        Text(item.title)
                            .font(.headline)
                            .textSelection(.enabled)

                        HStack(spacing: 6) {
                            if item.isDynamicHEIC {
                                MetricPill(text: "24H · \(item.frameCount) Frames", tint: .accentColor)
                            }
                            MetricPill(text: "\(item.pixelWidth)×\(item.pixelHeight)")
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
                            Button {
                                state.applyDesktop(item.url)
                            } label: {
                                Label("Set as Desktop Wallpaper", systemImage: "desktopcomputer")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)

                            HStack {
                                Button("Zoom") {
                                    let urls = filteredItems.map(\.url)
                                    let idx = urls.firstIndex(of: item.url) ?? 0
                                    state.openLightbox(urls: urls, startAt: idx)
                                }
                                .frame(maxWidth: .infinity)
                                Button("Remove BG") {
                                    state.removeBackground(from: item.url)
                                }
                                .frame(maxWidth: .infinity)
                            }

                            HStack {
                                Button("Send to Edit") { state.sendToEdit(item.url) }
                                    .frame(maxWidth: .infinity)
                                Button("Send to Upscale") { state.sendToUpscale(item.url) }
                                    .frame(maxWidth: .infinity)
                            }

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
                    "Select an Image",
                    systemImage: "sidebar.right",
                    description: Text("Click any image or 24H wallpaper to inspect details, scrub 24-hour lighting, remove backgrounds, reuse prompts, or apply to desktop. Double-click to zoom.")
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
                    if selectedItem?.id == item.id { selectedItem = nil }
                    state.trashGalleryItem(item)
                }
                pendingTrashItem = nil
            }
            Button("Cancel", role: .cancel) { pendingTrashItem = nil }
        }
    }
}

private struct GalleryCard: View {
    let item: GalleryItem
    let isSelected: Bool
    let tileHeight: CGFloat

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                AsyncDiskImage(url: item.url, contentMode: .fill, maxPixelSize: 560)
                    .frame(height: max(96, tileHeight))
                    .frame(maxWidth: .infinity)
                    .clipped()
                if item.isDynamicHEIC {
                    Text("24H")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(item.title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
            HStack {
                Text("\(item.pixelWidth)×\(item.pixelHeight)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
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
