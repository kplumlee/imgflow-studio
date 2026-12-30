import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ImgFlowCore

// MARK: - Zoom & Pan Image Lightbox

struct ImageLightboxSheet: View {
    @Environment(AppState.self) private var state
    let urls: [URL]
    @State var currentIndex: Int
    let onDismiss: () -> Void

    @State private var zoom: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero
    @State private var dimensionsLabel: String = ""

    private var currentURL: URL {
        urls[min(max(0, currentIndex), max(0, urls.count - 1))]
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top bar
            HStack(spacing: 12) {
                Text(currentURL.lastPathComponent)
                    .font(.headline)
                    .lineLimit(1)
                if !dimensionsLabel.isEmpty {
                    MetricPill(text: dimensionsLabel)
                }
                if urls.count > 1 {
                    MetricPill(text: "\(currentIndex + 1) / \(urls.count)")
                }
                Spacer()

                HStack(spacing: 4) {
                    Button { setZoom(1.0) } label: { Text("Fit") }
                    Button { setZoom(2.0) } label: { Text("200%") }
                    Button { setZoom(4.0) } label: { Text("400%") }
                    Button { setZoom(max(0.5, zoom - 0.5)) } label: { Image(systemName: "minus.magnifyingglass") }
                    Button { setZoom(min(6.0, zoom + 0.5)) } label: { Image(systemName: "plus.magnifyingglass") }
                }
                .controlSize(.small)

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)

            Divider()

            // Zoomable Canvas
            ZStack {
                Color.black.opacity(0.92)

                AsyncDiskImage(url: currentURL, contentMode: .fit, maxPixelSize: nil, enableDragOut: false)
                    .scaleEffect(zoom)
                    .offset(offset)
                    .gesture(
                        DragGesture()
                            .onChanged { val in
                                guard zoom > 1.0 else { return }
                                offset = CGSize(
                                    width: dragStartOffset.width + val.translation.width,
                                    height: dragStartOffset.height + val.translation.height
                                )
                            }
                            .onEnded { _ in
                                dragStartOffset = offset
                            }
                    )
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                zoom = min(6.0, max(0.5, value))
                            }
                    )
                    .onTapGesture(count: 2) {
                        setZoom(zoom > 1.1 ? 1.0 : 2.0)
                    }

                if urls.count > 1 {
                    HStack {
                        Button {
                            step(-1)
                        } label: {
                            Image(systemName: "chevron.left.circle.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.leftArrow, modifiers: [])

                        Spacer()

                        Button {
                            step(1)
                        } label: {
                            Image(systemName: "chevron.right.circle.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.rightArrow, modifiers: [])
                    }
                    .padding(.horizontal, 20)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            Divider()

            // Bottom Action Bar
            HStack(spacing: 10) {
                Button("Remove Background") {
                    state.removeBackground(from: currentURL)
                }
                Button("Send to Edit") {
                    state.sendToEdit(currentURL)
                    onDismiss()
                }
                Button("Send to Upscale") {
                    state.sendToUpscale(currentURL)
                    onDismiss()
                }
                Button("Export…") {
                    state.exportSheetURL = currentURL
                }
                Spacer()
                Button("Copy") { state.copyImageToClipboard(currentURL) }
                Button("Set Desktop") { state.applyDesktop(currentURL) }
                Button("Reveal in Finder") { state.revealInFinder(currentURL) }
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .frame(minWidth: 960, minHeight: 680)
        .task(id: currentURL) {
            let target = currentURL
            let info = await Task.detached { ImageProcessor().inspectImage(at: target) }.value
            dimensionsLabel = info.width > 0 ? "\(info.width)×\(info.height)" : ""
        }
    }

    private func setZoom(_ value: CGFloat) {
        withAnimation(.spring(duration: 0.25, bounce: 0.0)) {
            zoom = value
            if value <= 1.01 {
                offset = .zero
                dragStartOffset = .zero
            }
        }
    }

    private func step(_ delta: Int) {
        guard !urls.isEmpty else { return }
        currentIndex = (currentIndex + delta + urls.count) % urls.count
        setZoom(1.0)
    }
}

// MARK: - Quick Export & Resize Sheet

struct ExportImageSheet: View {
    @Environment(AppState.self) private var state
    let sourceURL: URL
    let onDismiss: () -> Void

    @State private var format: OutputImageFormat = .png
    @State private var quality: Double = 0.94
    @State private var resizeEnabled = false
    @State private var targetWidth: Int = 2048
    @State private var targetHeight: Int = 1152
    @State private var originalWidth: Int = 0
    @State private var originalHeight: Int = 0
    @State private var isExporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Export & Convert Image")
                    .font(.title3.bold())
                Spacer()
                if originalWidth > 0 {
                    MetricPill(text: "Source \(originalWidth)×\(originalHeight)")
                }
            }

            HStack(spacing: 14) {
                AsyncDiskImage(url: sourceURL, contentMode: .fit, maxPixelSize: 480, enableDragOut: false)
                    .frame(width: 140, height: 100)
                    .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 8) {
                    Text(sourceURL.lastPathComponent)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)

                    Picker("Format", selection: $format) {
                        ForEach(OutputImageFormat.allCases) { f in
                            Text(f.displayName).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)

                    if format == .jpeg || format == .heic {
                        HStack {
                            Text("Quality: \(Int(quality * 100))%")
                                .font(.caption.monospacedDigit())
                                .frame(width: 90, alignment: .leading)
                            Slider(value: $quality, in: 0.5...1.0, step: 0.02)
                        }
                    }
                }
            }

            StudioSectionCard(title: "Resolution") {
                Toggle("Resize & Crop to Custom Pixel Dimensions", isOn: $resizeEnabled)
                if resizeEnabled {
                    HStack {
                        Text("W")
                        TextField("Width", value: $targetWidth, format: .number).textFieldStyle(.roundedBorder)
                        Text("×")
                        Text("H")
                        TextField("Height", value: $targetHeight, format: .number).textFieldStyle(.roundedBorder)
                    }
                    HStack(spacing: 6) {
                        quickSizeButton("4K 16:9", 3840, 2160)
                        quickSizeButton("5K 32:9", 5120, 1440)
                        quickSizeButton("2K Square", 2048, 2048)
                        quickSizeButton("1080p", 1920, 1080)
                    }
                }
            }

            HStack {
                Button("Cancel") { onDismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
                Spacer()
                Button(isExporting ? "Exporting…" : "Save As…") {
                    runExport()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isExporting)
            }
        }
        .padding(20)
        .frame(width: 480)
        .task(id: sourceURL) {
            let u = sourceURL
            let info = await Task.detached { ImageProcessor().inspectImage(at: u) }.value
            originalWidth = info.width
            originalHeight = info.height
            if info.width > 0 {
                targetWidth = info.width
                targetHeight = info.height
            }
        }
    }

    private func quickSizeButton(_ label: String, _ w: Int, _ h: Int) -> some View {
        Button(label) {
            targetWidth = w
            targetHeight = h
        }
        .controlSize(.small)
    }

    private func runExport() {
        let panel = NSSavePanel()
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem).\(format.rawValue)"
        let ut: UTType = switch format {
        case .png: .png
        case .jpeg: .jpeg
        case .heic: .heic
        case .tiff: .tiff
        }
        panel.allowedContentTypes = [ut]
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        isExporting = true
        let src = sourceURL
        let fmt = format
        let q = quality
        let doResize = resizeEnabled
        let w = max(64, targetWidth)
        let h = max(64, targetHeight)

        Task.detached(priority: .userInitiated) {
            do {
                let proc = ImageProcessor()
                if doResize {
                    try proc.resizeAndExport(source: src, destination: dest, targetWidth: w, targetHeight: h, format: fmt, quality: q, preserveMetadataFrom: src)
                } else {
                    try proc.convertImage(source: src, destination: dest, format: fmt, quality: q)
                }
                await MainActor.run {
                    state.showBanner("Exported \(dest.lastPathComponent)")
                    state.revealInFinder(dest)
                    onDismiss()
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    state.showBanner("Export failed: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - First-Run Zero-Tech-Knowledge Setup Wizard (for shared Macs without Ollama/Python/Homebrew)

struct OnboardingSheet: View {
    @Environment(AppState.self) private var state
    let onDismiss: () -> Void

    @State private var starterModel: GenerationModel = .flux3Klein
    @State private var alsoDownloadUpscaler: Bool = false

    private var recommendedStarter: GenerationModel {
        state.hardware.memoryGB >= 24 ? .flux3Klein : .flux2Klein4B
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to ImgFlow Studio")
                        .font(.title2.bold())
                    Text("100% local Apple Silicon AI studio. No Ollama, no Homebrew, no Terminal, and no cloud account required.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            StudioSectionCard(title: "Your Mac (Auto-Configured)") {
                HStack {
                    Image(systemName: "cpu")
                        .foregroundStyle(.tint)
                    Text(state.hardware.summaryLabel)
                        .font(.callout.weight(.semibold))
                    Spacer()
                    MetricPill(
                        text: state.hardware.recommendedLowRAM ? "Low-RAM Auto-Enabled" : "Full Speed Ready",
                        tint: state.hardware.recommendedLowRAM ? .orange : .green
                    )
                }
                let freeStr = state.freeDiskBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Checking…"
                Text("Quantization: \(state.hardware.defaultQuantization().displayName) · Free disk space: \(freeStr)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            StudioSectionCard(title: "Starter AI Model Bundle") {
                Picker("Starter Model", selection: $starterModel) {
                    Text("FLUX 3 Image Klein — Flagship Realism (~10 GB)").tag(GenerationModel.flux3Klein)
                    Text("FLUX.2 Klein 4B — Fast 4-Step (~8.6 GB)").tag(GenerationModel.flux2Klein4B)
                    Text("DreamLite — Lightweight for 16 GB Macs (~5 GB)").tag(GenerationModel.dreamlite)
                    Text("Ideogram 4.6 — Typography & Posters").tag(GenerationModel.ideogram46)
                }
                Toggle("Also download SeedVR2 Super-Resolution Upscaler (recommended for 4K / 5K sharpness)", isOn: $alsoDownloadUpscaler)
                    .font(.caption)
            }

            StudioSectionCard(title: "Automatic Setup Progress") {
                VStack(alignment: .leading, spacing: 8) {
                    setupStepRow(step: 1, title: "Install Self-Contained Python 3.12 + Apple MLX Engine (via bundled uv)")
                    setupStepRow(step: 2, title: "Download \(starterModel.shortName) AI Weights Locally")
                    setupStepRow(step: 3, title: "Verify Apple Silicon GPU Runtime")
                }

                if state.downloadingModelKey != nil {
                    HStack {
                        ProgressView(value: state.modelDownloadProgress)
                        Text("\(Int(state.modelDownloadProgress * 100))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 38, alignment: .trailing)
                    }
                    .padding(.top, 4)
                }

                if !state.setupStatusMessage.isEmpty {
                    Text(state.setupStatusMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(state.setupStepIndex == 4 ? .green : .secondary)
                }

                if !state.engineInstallLog.isEmpty {
                    ScrollView {
                        Text(state.engineInstallLog.joined(separator: "\n"))
                            .font(.caption2.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 100)
                    .padding(8)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                }
            }

            HStack {
                if state.isInstallingEngine || state.downloadingModelKey != nil {
                    Button("Cancel Setup", role: .destructive) {
                        state.cancelModelDownload()
                    }
                } else {
                    Button("Close") { onDismiss() }
                }
                Spacer()
                if state.setupStepIndex == 4 {
                    Button("Start Creating") {
                        if state.genPrompt.isEmpty, let first = StarterRecipe.curated.first {
                            state.applyStarterRecipe(first)
                        }
                        onDismiss()
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(state.isInstallingEngine ? "Setting Up…" : "Set Up Everything Automatically") {
                        state.runFullAutomaticSetup(starterModel: starterModel, alsoDownloadUpscaler: alsoDownloadUpscaler)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.isInstallingEngine || state.downloadingModelKey != nil)
                }
            }
        }
        .padding(24)
        .frame(width: 590)
        .onAppear {
            starterModel = recommendedStarter
            alsoDownloadUpscaler = state.hardware.memoryGB >= 32
        }
    }

    private func setupStepRow(step: Int, title: String) -> some View {
        HStack(spacing: 8) {
            if state.setupStepIndex > step || (step == 1 && state.engineLocation.isReady && state.setupStepIndex == 0) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else if state.setupStepIndex == step {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "circle").foregroundStyle(.secondary)
            }
            Text(title)
                .font(.caption.weight(state.setupStepIndex == step ? .semibold : .regular))
                .foregroundStyle(state.setupStepIndex >= step ? .primary : .secondary)
        }
    }
}
