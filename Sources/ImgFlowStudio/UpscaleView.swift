import SwiftUI
import ImgFlowCore

struct UpscaleView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var s = state
        HSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("SeedVR2 Diffusion Upscaler")
                        .font(.title2.bold())

                    StudioSectionCard(title: "Source Image") {
                        ImageFileDropZone(
                            title: s.upscaleInputURL?.lastPathComponent ?? "Drop or Choose Image to Upscale",
                            subtitle: "Restores fine texture & detail using SeedVR2-7B / 3B diffusion",
                            allowMultiple: false
                        ) { urls in
                            if let first = urls.first {
                                s.upscaleInputURL = first
                                s.latestUpscaledURL = nil
                            }
                        }
                    }

                    StudioSectionCard(title: "Upscaler Controls") {
                        Picker("Model", selection: $s.upscaleModel) {
                            ForEach(UpscalerModel.allCases) { u in
                                Text(u.displayName).tag(u)
                            }
                        }

                        Picker("Quantization", selection: $s.upscaleQuantize) {
                            ForEach(QuantizationLevel.allCases) { q in
                                Text(q.displayName).tag(q)
                            }
                        }

                        HStack {
                            Text("Target Short Side: \(s.upscaleShortSide)px")
                                .font(.callout)
                                .frame(width: 170, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.upscaleShortSide) },
                                set: { s.upscaleShortSide = Int(($0 / 64.0).rounded()) * 64 }
                            ), in: 1024...2560, step: 64)
                        }

                        HStack {
                            Text(String(format: "Softness: %.2f", s.upscaleSoftness))
                                .font(.callout)
                                .frame(width: 170, alignment: .leading)
                            Slider(value: $s.upscaleSoftness, in: 0.0...1.0, step: 0.05)
                        }

                        Toggle("Crop & Fit to Exact Dimensions", isOn: $s.upscaleExactFit)
                        if s.upscaleExactFit {
                            HStack {
                                Text("W")
                                TextField("5120", value: $s.upscaleExactWidth, format: .number).textFieldStyle(.roundedBorder)
                                Text("H")
                                TextField("1440", value: $s.upscaleExactHeight, format: .number).textFieldStyle(.roundedBorder)
                                Button("My Display") {
                                    let d = DisplayResolutionHelper.mainDisplayPixelSize()
                                    s.upscaleExactWidth = d.width
                                    s.upscaleExactHeight = d.height
                                }
                                .controlSize(.small)
                            }
                        }

                        Picker("Output Format", selection: $s.upscaleFormat) {
                            ForEach(OutputImageFormat.allCases) { f in Text(f.displayName).tag(f) }
                        }
                    }

                    Button {
                        state.enqueueUpscale()
                    } label: {
                        Label("Upscale with \(s.upscaleModel.rawValue.uppercased())", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(s.upscaleInputURL == nil || !s.engineLocation.isReady)
                }
                .padding(18)
            }
            .frame(minWidth: 380, idealWidth: 420, maxWidth: 480)

            VStack(spacing: 12) {
                if let before = state.upscaleInputURL, let after = state.latestUpscaledURL {
                    BeforeAfterSlider(beforeURL: before, afterURL: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack {
                        Text(after.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Copy") { state.copyImageToClipboard(after) }
                        Button("Set Desktop") { state.applyDesktop(after) }
                        Button("Finder") { state.revealInFinder(after) }
                    }
                    .controlSize(.small)
                } else if let input = state.upscaleInputURL {
                    AsyncDiskImage(url: input)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    ContentUnavailableView(
                        "Drop Any Image to Super-Resolve",
                        systemImage: "sparkles.tv",
                        description: Text("SeedVR2-7B diffusion upscaling adds genuine photographic detail to low-res photos, screenshots, and renders.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
