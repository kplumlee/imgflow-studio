import SwiftUI
import ImgFlowCore

struct ContentView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var bindable = state
        NavigationSplitView {
            VStack(spacing: 0) {
                List(StudioTab.allCases, selection: $bindable.selectedTab) { tab in
                    Label {
                        HStack {
                            Text(tab.rawValue)
                            Spacer()
                            if tab == .queueAndModels && state.queuedCount > 0 {
                                Text("\(state.queuedCount)")
                                    .font(.caption2.bold().monospacedDigit())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor, in: Capsule())
                                    .foregroundStyle(.white)
                            } else if tab == .gallery && !state.galleryItems.isEmpty {
                                Text("\(state.galleryItems.count)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: tab.icon)
                    }
                    .tag(tab)
                }
                .listStyle(.sidebar)

                Divider()

                // Compact live hardware, engine & active job footer
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(state.engineLocation.isReady ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(state.engineLocation.displayLabel)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                    }

                    Text(state.hardware.summaryLabel)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if let ext = state.externalMFluxWarning {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .foregroundStyle(.yellow)
                            Text("External GPU batch active")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .help(ext)
                        }
                    }

                    if let active = state.activeJob, case .running(let stage, let prog) = active.status {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(stage)
                                    .font(.caption2.weight(.medium))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int(prog * 100))%")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView(value: prog)
                                .controlSize(.small)
                        }
                    }

                    if !state.engineLocation.isReady {
                        Button("Setup MLX Engine…") {
                            state.showOnboarding = true
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(12)
            }
            .navigationSplitViewColumnWidth(min: 215, ideal: 236, max: 265)
        } detail: {
            ZStack(alignment: .bottom) {
                Group {
                    switch state.selectedTab {
                    case .generate: GenerateView()
                    case .edit: EditView()
                    case .upscale: UpscaleView()
                    case .wallpaper: WallpaperView()
                    case .gallery: GalleryView()
                    case .queueAndModels: QueueAndModelsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let banner = state.statusBanner {
                    Text(banner)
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
            .animation(.spring(duration: 0.28, bounce: 0.0), value: state.statusBanner)
        }
        .sheet(isPresented: $bindable.showOnboarding) {
            OnboardingSheet { state.showOnboarding = false }
                .environment(state)
        }
        .sheet(isPresented: $bindable.showLightbox) {
            ImageLightboxSheet(
                urls: state.lightboxURLs,
                currentIndex: state.lightboxIndex
            ) {
                state.showLightbox = false
            }
            .environment(state)
        }
        .sheet(item: Binding(
            get: { state.exportSheetURL.map(IdentifiableURL.init) },
            set: { state.exportSheetURL = $0?.url }
        )) { wrapped in
            ExportImageSheet(sourceURL: wrapped.url) {
                state.exportSheetURL = nil
            }
            .environment(state)
        }
    }
}

private struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.path }
}
