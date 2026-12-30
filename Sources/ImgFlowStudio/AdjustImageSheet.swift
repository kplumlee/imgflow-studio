import SwiftUI
import AppKit
import ImgFlowCore

/// Real-time GPU CoreImage photo finishing & color grading studio sheet (non-destructive save).
struct AdjustImageSheet: View {
    @Environment(AppState.self) private var state
    let sourceURL: URL
    let onDismiss: () -> Void

    @State private var adjustments = PhotoAdjustments()
    @State private var selectedLook: FilmLookPreset = .original
    @State private var previewImage: NSImage? = nil
    @State private var originalImage: NSImage? = nil
    @State private var showOriginal = false
    @State private var saveFormat: OutputImageFormat = .png
    @State private var isSaving = false

    var body: some View {
        HSplitView {
            // Left: Live Graded Preview
            VStack(spacing: 10) {
                HStack {
                    Text("Photo Finishing & Color Grading")
                        .font(.headline)
                    Spacer()
                    Button {
                        showOriginal.toggle()
                    } label: {
                        Label(showOriginal ? "Showing Original" : "Compare Original", systemImage: "eye")
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                }

                ZStack {
                    Color.black.opacity(0.32)
                    if let img = (showOriginal ? originalImage : previewImage) ?? originalImage {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(16)
            .frame(minWidth: 540)

            // Right: Film Looks + Sliders
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    StudioSectionCard(title: "1-Click Film Looks") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], spacing: 6) {
                            ForEach(FilmLookPreset.allCases) { look in
                                Button {
                                    selectedLook = look
                                    adjustments = look.adjustments
                                } label: {
                                    Text(look.rawValue)
                                        .font(.caption.weight(selectedLook == look ? .semibold : .regular))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(
                                            selectedLook == look ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.1),
                                            in: RoundedRectangle(cornerRadius: 8)
                                        )
                                        .foregroundStyle(selectedLook == look ? Color.accentColor : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Toggle("Apple Auto-Enhance", isOn: $adjustments.autoEnhance)
                            .font(.callout)
                    }

                    StudioSectionCard(title: "Light & Color") {
                        sliderRow("Exposure", value: $adjustments.exposure, range: -1.8...1.8, format: "%+.2f EV")
                        sliderRow("Contrast", value: $adjustments.contrast, range: 0.6...1.5, format: "%.2f")
                        sliderRow("Saturation", value: $adjustments.saturation, range: 0.0...1.8, format: "%.2f")
                        sliderRow("Vibrance", value: $adjustments.vibrance, range: -0.8...1.0, format: "%+.2f")
                        sliderRow("Warmth", value: $adjustments.warmth, range: -1800...1800, format: "%+.0f K")
                    }

                    StudioSectionCard(title: "Detail & Finish") {
                        sliderRow("Sharpness", value: $adjustments.sharpness, range: 0.0...1.5, format: "%.2f")
                        sliderRow("Vignette", value: $adjustments.vignette, range: 0.0...1.5, format: "%.2f")
                    }

                    HStack {
                        Picker("Format", selection: $saveFormat) {
                            ForEach(OutputImageFormat.allCases) { f in Text(f.displayName).tag(f) }
                        }
                        Spacer()
                        Button("Reset") {
                            selectedLook = .original
                            adjustments = PhotoAdjustments()
                        }
                        .controlSize(.small)
                    }

                    HStack {
                        Button("Cancel") { onDismiss() }
                            .keyboardShortcut(.escape, modifiers: [])
                            .disabled(isSaving)
                        Spacer()
                        Button(isSaving ? "Saving…" : "Save Adjusted Copy") {
                            saveCopy()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSaving)
                    }
                }
                .padding(16)
            }
            .frame(minWidth: 310, idealWidth: 340, maxWidth: 380)
        }
        .frame(minWidth: 900, minHeight: 620)
        .interactiveDismissDisabled(isSaving)
        .task(id: sourceURL) {
            let u = sourceURL
            let orig: NSImage? = await Task.detached(priority: .userInitiated) {
                guard let cg = ImageProcessor().loadThumbnailCGImage(from: u, maxPixelSize: 1400) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }.value
            guard !Task.isCancelled else { return }
            originalImage = orig
            previewImage = orig
        }
        .task(id: adjustments) {
            let u = sourceURL
            let adj = adjustments
            let graded: NSImage? = await Task.detached(priority: .userInitiated) {
                guard let cg = ImageProcessor().renderAdjustedPreviewCGImage(source: u, adjustments: adj, maxPixelSize: 1400) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }.value
            guard !Task.isCancelled else { return }
            previewImage = graded
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func saveCopy() {
        isSaving = true
        let src = sourceURL
        let adj = adjustments
        let fmt = saveFormat
        let outDir = state.outputDirectory

        Task.detached(priority: .userInitiated) {
            do {
                let stem = src.deletingPathExtension().lastPathComponent
                let stamp = Int(Date().timeIntervalSince1970) % 10000
                let dest = outDir.appendingPathComponent("\(stem)_graded_\(stamp).\(fmt.rawValue)")
                try ImageProcessor().applyPhotoAdjustments(source: src, adjustments: adj, destination: dest, format: fmt)
                StudioImageCache.shared.invalidate(url: dest)
                await MainActor.run {
                    state.latestGeneratedURLs = [dest]
                    state.refreshGallery()
                    state.showBanner("Saved graded copy: \(dest.lastPathComponent)")
                    onDismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    state.showBanner("Save failed: \(error.localizedDescription)")
                }
            }
        }
    }
}
