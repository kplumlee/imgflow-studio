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
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor, in: Capsule())
                                    .foregroundStyle(.white)
                            } else if tab == .gallery && !state.galleryItems.isEmpty {
                                Text("\(state.galleryItems.count)")
                                    .font(.caption2)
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

                // Compact live engine & active job footer
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(state.engineLocation.isReady ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(state.engineLocation.displayLabel)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                    }

                    if let ext = state.externalMFluxWarning {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .foregroundStyle(.yellow)
                            Text("External GPU batch active")
                                .font(.caption2)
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
                            state.selectedTab = .queueAndModels
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(12)
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 260)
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
                        .shadow(radius: 10)
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: state.statusBanner)
        }
    }
}
