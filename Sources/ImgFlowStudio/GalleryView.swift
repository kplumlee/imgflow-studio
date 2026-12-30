import SwiftUI
import ImgFlowCore

struct GalleryView: View {
    @Environment(AppState.self) private var state
    @State private var filter: GalleryCategory = .all
    @State private var searchText: String = ""
    @State private var selectedItem: GalleryItem? = nil

    private var filteredItems: [GalleryItem] {
        state.galleryItems.filter { item in
            let catOK = (filter == .all || item.category == filter)
            let searchOK = searchText.isEmpty ||
                item.title.localizedCaseInsensitiveContains(searchText) ||
                (item.embeddedPrompt?.localizedCaseInsensitiveContains(searchText) ?? false)
            return catOK && searchOK
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 14)]

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Picker("Category", selection: $filter) {
                        ForEach(GalleryCategory.allCases) { c in
                            Text(c.rawValue).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 340)

                    TextField("Search titles or prompts…", text: $searchText)
                        .textFieldStyle(.roundedBorder)

                    Button {
                        state.refreshGallery()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Refresh Gallery")
                }
                .padding(12)

                Divider()

                if filteredItems.isEmpty {
                    ContentUnavailableView(
                        "No Images Yet",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("Generated images and 24H Dynamic Wallpapers will appear here automatically.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredItems) { item in
                                GalleryCard(item: item, isSelected: selectedItem?.id == item.id)
                                    .onTapGesture { selectedItem = item }
                                    .contextMenu {
                                        Button("Set as Desktop Wallpaper") { state.applyDesktop(item.url) }
                                        Button("Send to Edit") { state.sendToEdit(item.url) }
                                        Button("Send to Upscale") { state.sendToUpscale(item.url) }
                                        if item.embeddedPrompt != nil {
                                            Button("Reuse Prompt & Seed") { state.reuseMetadata(from: item) }
                                        }
                                        Divider()
                                        Button("Copy Image") { state.copyImageToClipboard(item.url) }
                                        Button("Reveal in Finder") { state.revealInFinder(item.url) }
                                    }
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .frame(minWidth: 540)

            // Inspector
            if let item = selectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        AsyncDiskImage(url: item.url)
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                            .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        Text(item.title)
                            .font(.headline)

                        HStack(spacing: 8) {
                            if item.isDynamicHEIC {
                                Label("24H Dynamic (\(item.frameCount) frames)", systemImage: "sun.and.horizon.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.accentColor.opacity(0.2), in: Capsule())
                            }
                            Text("\(item.pixelWidth)×\(item.pixelHeight)")
                                .font(.caption.monospacedDigit())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.quaternary, in: Capsule())
                            Text(ByteCountFormatter.string(fromByteCount: item.fileSizeBytes, countStyle: .file))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let prompt = item.embeddedPrompt {
                            StudioSectionCard(title: "Embedded Prompt") {
                                Text(prompt)
                                    .font(.caption)
                                    .textSelection(.enabled)
                                if let seed = item.embeddedSeed {
                                    Text("Seed: \(seed)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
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
                                Button("Send to Edit") { state.sendToEdit(item.url) }
                                    .frame(maxWidth: .infinity)
                                Button("Send to Upscale") { state.sendToUpscale(item.url) }
                                    .frame(maxWidth: .infinity)
                            }

                            if item.embeddedPrompt != nil {
                                Button("Reuse Prompt & Seed") { state.reuseMetadata(from: item) }
                                    .frame(maxWidth: .infinity)
                            }

                            HStack {
                                Button("Copy") { state.copyImageToClipboard(item.url) }
                                    .frame(maxWidth: .infinity)
                                Button("Reveal in Finder") { state.revealInFinder(item.url) }
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding(16)
                }
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 380)
            } else {
                ContentUnavailableView(
                    "Select an Image",
                    systemImage: "sidebar.right",
                    description: Text("Click any image or 24H wallpaper to inspect details, reuse prompts, edit, or apply to desktop.")
                )
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 380)
            }
        }
    }
}

private struct GalleryCard: View {
    let item: GalleryItem
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                AsyncDiskImage(url: item.url, contentMode: .fill)
                    .frame(height: 112)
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
            Text("\(item.pixelWidth)×\(item.pixelHeight)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
        )
    }
}
