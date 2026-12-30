import SwiftUI
import ImgFlowCore

struct QueueAndModelsView: View {
    @Environment(AppState.self) private var state
    @State private var showInstallLog = false
    @State private var pendingDeleteModel: CachedModelStatus? = nil

    var body: some View {
        @Bindable var s = state
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // MARK: - Live Queue & History
                HStack {
                    Text("GPU Job Queue & History")
                        .font(.title2.bold())
                    Spacer()
                    if state.activeJob != nil {
                        Button("Cancel Active", role: .destructive) { state.cancelActiveJob() }
                            .controlSize(.small)
                    }
                    Button("Clear Completed") { state.clearFinishedJobs() }
                        .controlSize(.small)
                        .disabled(!state.hasFinishedJobs)
                }

                if let ext = state.externalMFluxWarning {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("External mflux GPU batch detected")
                                .font(.callout.weight(.semibold))
                            Text(ext)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Button("Re-check") { state.refreshEnvironment() }
                            .controlSize(.small)
                    }
                    .padding(12)
                    .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                }

                if state.jobs.isEmpty {
                    Text("No jobs yet. Start a Generate, Edit, Upscale, 24H Wallpaper, or Video Studio job from the sidebar.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                } else {
                    VStack(spacing: 10) {
                        ForEach(state.jobs) { job in
                            JobRowCard(
                                job: job,
                                onRemove: { state.removeQueuedJob(id: job.id) },
                                onRetry: { state.retryJob(job) },
                                onLoadSettings: { state.loadJobSettings(job) },
                                onReveal: { state.revealInFinder($0) },
                                onInspect: { urls in
                                    if case .video = job.kind, let first = urls.first {
                                        state.latestVideoURL = first
                                        state.selectedTab = .video
                                    } else {
                                        state.openLightbox(urls: urls)
                                    }
                                }
                            )
                        }
                    }
                }

                Divider()

                // MARK: - Hardware, Engine & Runtime Settings
                Text("MLX Engines, Hardware & Storage")
                    .font(.title2.bold())

                StudioSectionCard(title: "Apple Silicon Runtime & Performance") {
                    HStack {
                        Circle()
                            .fill(state.engineLocation.isReady ? Color.green : Color.orange)
                            .frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.engineLocation.displayLabel)
                                .font(.headline)
                            Text(state.hardware.summaryLabel)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            if let bin = state.engineLocation.binDirectory {
                                Text(bin.path)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        Spacer()
                        Button("Setup Wizard…") {
                            state.showOnboarding = true
                        }
                        .controlSize(.regular)
                        Button(state.isInstallingEngine ? "Installing…" : (state.engineLocation.isReady ? "Update Engine" : "Install MLX Engine")) {
                            showInstallLog = true
                            state.installOrUpdateEngine()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(state.isInstallingEngine || state.isInstallingVideoEngine || state.downloadingModelKey != nil)
                    }

                    Divider()

                    HStack {
                        Circle()
                            .fill(state.videoEngineLocation.isReady ? Color.green : Color.orange)
                            .frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.videoEngineLocation.displayLabel)
                                .font(.callout.weight(.semibold))
                            Text("LTX-2 (Synced Audio + Video) & Wan 2.2 (Cinema T2V / I2V)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(state.isInstallingVideoEngine ? "Installing…" : (state.videoEngineLocation.isReady ? "Update Video Engine" : "Install Video Engine")) {
                            showInstallLog = true
                            state.installOrUpdateVideoEngine()
                        }
                        .controlSize(.regular)
                        .disabled(state.isInstallingEngine || state.isInstallingVideoEngine || state.downloadingModelKey != nil)
                    }

                    Divider()

                    Toggle("Low-RAM Mode (--low-ram & tiled VAE where supported — recommended on 16–24 GB Macs)", isOn: $s.lowRAMMode)
                        .font(.callout)
                    Toggle("Play subtle completion chime when GPU jobs finish", isOn: $s.playCompletionSound)
                        .font(.callout)

                    if !state.engineInstallLog.isEmpty {
                        DisclosureGroup("Install & Download Log", isExpanded: $showInstallLog) {
                            MonospaceLogBox(lines: state.engineInstallLog, height: 110)
                                .padding(.top, 4)
                        }
                        .font(.caption)
                    }
                }

                StudioSectionCard(title: "Folders & Hugging Face Token") {
                    folderRow("Model Cache (HF_HOME)", url: state.cacheDirectory) { newURL in
                        state.cacheDirectory = newURL
                        state.refreshEnvironment()
                    }
                    folderRow("AI Generated Output", url: state.outputDirectory) { newURL in
                        state.outputDirectory = newURL
                        state.refreshGallery()
                    }
                    folderRow("24H Wallpapers Folder", url: state.wallpaperDirectory) { newURL in
                        state.wallpaperDirectory = newURL
                        state.refreshGallery()
                    }
                    folderRow("24H Wallpaper Stills Folder", url: state.stillsDirectory) { newURL in
                        state.stillsDirectory = newURL
                    }
                    folderRow("Generated Videos Folder", url: state.videoDirectory) { newURL in
                        state.videoDirectory = newURL
                        state.refreshGallery()
                    }

                    Divider()

                    HStack {
                        SecureField("Optional Hugging Face Token (for gated models)", text: $s.hfTokenInput)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: s.hfTokenInput) { _, _ in
                                s.hfTokenSaved = false
                            }
                        Button("Save to Keychain") {
                            state.saveHFToken()
                        }
                        if state.hfTokenSaved {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }

                if !state.savedPresets.isEmpty {
                    StudioSectionCard(title: "Saved Prompt Presets (\(state.savedPresets.count))") {
                        VStack(spacing: 8) {
                            ForEach(state.savedPresets) { preset in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.name).font(.callout.weight(.medium))
                                        Text(preset.prompt).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    MetricPill(text: preset.model.shortName)
                                    Button("Load") {
                                        state.applySavedPreset(preset)
                                        state.selectedTab = .generate
                                    }
                                    .controlSize(.small)
                                    Button(role: .destructive) {
                                        state.deleteSavedPreset(preset)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }

                let cacheLabel = ByteCountFormatter.string(fromByteCount: state.totalCacheSizeBytes, countStyle: .file)
                let freeLabel = state.freeDiskBytes.map { " · \(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) free" } ?? ""
                StudioSectionCard(title: "Model Manager (\(cacheLabel) cached\(freeLabel))", trailingBadge: "Image Downloads: \(state.genQuantize.shortLabel)") {
                    VStack(spacing: 10) {
                        ForEach(state.cachedModels) { m in
                            HStack(spacing: 10) {
                                Image(systemName: m.isInstalled ? "checkmark.circle.fill" : "arrow.down.circle")
                                    .foregroundStyle(m.isInstalled ? .green : .secondary)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(m.name).font(.callout.weight(.medium))
                                        MetricPill(text: m.categoryTag, tint: .accentColor)
                                        MetricPill(
                                            text: "\(m.recommendedMinRAMGB) GB+",
                                            tint: state.hardware.memoryGB >= m.recommendedMinRAMGB ? .green : .orange
                                        )
                                    }
                                    Text(m.subtitle).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(m.formattedSize)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(m.isInstalled ? .primary : .secondary)
                                if state.downloadingModelKey == m.modelKey {
                                    HStack(spacing: 6) {
                                        ProgressView(value: state.modelDownloadProgress)
                                            .frame(width: 72)
                                        Text("\(Int(state.modelDownloadProgress * 100))%")
                                            .font(.caption2.monospacedDigit())
                                        Button("Stop") { state.cancelModelDownload() }
                                            .controlSize(.mini)
                                    }
                                } else if let cachePath = m.cachePath, m.isInstalled {
                                    Button {
                                        state.revealInFinder(cachePath)
                                    } label: {
                                        Image(systemName: "folder")
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Reveal model folder in Finder")

                                    Button(role: .destructive) {
                                        pendingDeleteModel = m
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Delete cached model files to free disk space")
                                } else {
                                    let engineOK = m.isVideoModel ? state.videoEngineLocation.isReady : state.engineLocation.isReady
                                    Button("Download") {
                                        showInstallLog = true
                                        state.downloadModel(modelKey: m.modelKey, displayName: m.name, isVideo: m.isVideoModel)
                                    }
                                    .controlSize(.small)
                                    .disabled(!engineOK || state.downloadingModelKey != nil || state.isInstallingEngine || state.isInstallingVideoEngine)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                    Text("Models download automatically to your Model Cache folder the first time you select them, or click Download above to pre-cache.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .confirmationDialog(
            deleteDialogTitle,
            isPresented: Binding(
                get: { pendingDeleteModel != nil },
                set: { if !$0 { pendingDeleteModel = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Cached Model", role: .destructive) {
                if let m = pendingDeleteModel {
                    state.deleteCachedModel(m)
                }
                pendingDeleteModel = nil
            }
            Button("Cancel", role: .cancel) { pendingDeleteModel = nil }
        }
    }

    private var deleteDialogTitle: String {
        guard let m = pendingDeleteModel else { return "" }
        if m.sharesCacheWithOtherVariant {
            return "Delete shared SeedVR2 cache folder (\(m.formattedSize))? This removes both SeedVR2-7B and SeedVR2-3B weights."
        }
        return "Delete cached files for \(m.name) (\(m.formattedSize))?"
    }

    private func folderRow(_ label: String, url: URL, onPick: @escaping (URL) -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption.weight(.semibold))
                Text(url.path).font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Choose…") {
                if let picked = chooseDirectoryPanel(title: label, current: url) {
                    onPick(picked)
                }
            }
            .controlSize(.small)
        }
    }
}

private struct JobRowCard: View {
    let job: StudioJob
    let onRemove: () -> Void
    let onRetry: () -> Void
    let onLoadSettings: () -> Void
    let onReveal: (URL) -> Void
    let onInspect: ([URL]) -> Void
    @State private var showLog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(job.kind.badge)
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.2), in: Capsule())
                Text(job.kind.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer()
                if let dur = job.durationSeconds {
                    Text(String(format: "%.1fs", dur))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                statusLabel
            }

            if case .running(let stage, let progress) = job.status {
                HStack {
                    Text(stage).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(progress * 100))%").font(.caption.monospacedDigit())
                }
                ProgressView(value: progress)
            }

            if case .failed(let msg) = job.status {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            HStack {
                if case .queued = job.status {
                    Button("Remove", role: .destructive) { onRemove() }
                        .controlSize(.small)
                }
                if case .completed(let urls) = job.status, let first = urls.first {
                    Button("Inspect") { onInspect(urls) }
                        .controlSize(.small)
                    Button("Reveal Output") { onReveal(first) }
                        .controlSize(.small)
                }
                if case .failed = job.status {
                    Button("Retry") { onRetry() }
                        .controlSize(.small)
                } else if case .cancelled = job.status {
                    Button("Retry") { onRetry() }
                        .controlSize(.small)
                }
                if job.status.isTerminal {
                    Button("Load Settings") { onLoadSettings() }
                        .controlSize(.small)
                }
                Spacer()
                if !job.logTail.isEmpty {
                    Button(showLog ? "Hide Log" : "Show Log") { showLog.toggle() }
                        .font(.caption)
                        .buttonStyle(.borderless)
                }
            }

            if showLog {
                MonospaceLogBox(lines: job.logTail, height: 100)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch job.status {
        case .queued:
            Text("Queued").font(.caption).foregroundStyle(.secondary)
        case .running:
            Text("Running").font(.caption.bold()).foregroundStyle(.blue)
        case .completed(let urls):
            Text("Done (\(urls.count))").font(.caption.bold()).foregroundStyle(.green)
        case .failed:
            Text("Failed").font(.caption.bold()).foregroundStyle(.red)
        case .cancelled:
            Text("Cancelled").font(.caption.bold()).foregroundStyle(.orange)
        }
    }
}
