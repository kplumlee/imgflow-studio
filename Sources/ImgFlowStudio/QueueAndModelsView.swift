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
                    Text("No jobs yet. Start a Generate, Edit, Upscale, or 24H Wallpaper job from the sidebar.")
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
                                onReveal: { state.revealInFinder($0) },
                                onInspect: { state.openLightbox(urls: $0) }
                            )
                        }
                    }
                }

                Divider()

                // MARK: - Hardware, Engine & Runtime Settings
                Text("MLX Engine, Hardware & Storage")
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
                        .disabled(state.isInstallingEngine)
                    }

                    Divider()

                    Toggle("Low-RAM Mode (--low-ram & tiled VAE where supported — recommended on 16–24 GB Macs)", isOn: $s.lowRAMMode)
                        .font(.callout)
                    Toggle("Play subtle completion chime when GPU jobs finish", isOn: $s.playCompletionSound)
                        .font(.callout)

                    if showInstallLog || !state.engineInstallLog.isEmpty {
                        ScrollView {
                            Text(state.engineInstallLog.joined(separator: "\n"))
                                .font(.caption2.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(height: 110)
                        .padding(8)
                        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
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

                    Divider()

                    HStack {
                        SecureField("Optional Hugging Face Token (for gated models)", text: $s.hfTokenInput)
                            .textFieldStyle(.roundedBorder)
                        Button("Save to Keychain") {
                            state.saveHFToken()
                        }
                        if state.hfTokenSaved {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }

                // MARK: - Saved Prompt Presets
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

                // MARK: - Model Manager
                let cacheLabel = ByteCountFormatter.string(fromByteCount: state.totalCacheSizeBytes, countStyle: .file)
                let freeLabel = state.freeDiskBytes.map { " · \(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) free" } ?? ""
                StudioSectionCard(title: "Model Manager (\(cacheLabel) cached\(freeLabel))") {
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
                                    Button("Download") {
                                        state.downloadModel(modelKey: m.modelKey, displayName: m.name)
                                    }
                                    .controlSize(.small)
                                    .disabled(!state.engineLocation.isReady || state.downloadingModelKey != nil || state.isInstallingEngine)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                    Text("Models download automatically to your Model Cache folder the first time you select them.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .confirmationDialog(
            "Delete cached files for \(pendingDeleteModel?.name ?? "") (\(pendingDeleteModel?.formattedSize ?? ""))?",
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
                Spacer()
                if !job.logTail.isEmpty {
                    Button(showLog ? "Hide Log" : "Show Log") { showLog.toggle() }
                        .font(.caption)
                        .buttonStyle(.borderless)
                }
            }

            if showLog {
                ScrollView {
                    Text(job.logTail.joined(separator: "\n"))
                        .font(.caption2.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 100)
                .padding(6)
                .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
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
