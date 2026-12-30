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
                        if let src = s.upscaleInputURL {
                            ConditioningImageRow(labelPrefix: "", url: src) {
                                s.upscaleInputURL = nil
                                s.latestUpscaledURL = nil
                            }
                        } else {
                            ImageFileDropZone(
                                title: "Drop or Choose Image to Upscale",
                                subtitle: "Restores fine texture & detail using SeedVR2-7B / 3B diffusion",
                                allowMultiple: false
                            ) { urls in
                                if let first = urls.first {
                                    s.upscaleInputURL = first
                                    s.latestUpscaledURL = nil
                                }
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
                                .font(.callout.monospacedDigit())
                                .frame(width: 174, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.upscaleShortSide) },
                                set: { s.upscaleShortSide = Int(($0 / 64.0).rounded()) * 64 }
                            ), in: 1024...2560, step: 64)
                        }

                        HStack {
                            Text(String(format: "Softness: %.2f", s.upscaleSoftness))
                                .font(.callout.monospacedDigit())
                                .frame(width: 174, alignment: .leading)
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

                    EngineSetupWarningBanner()

                    Button {
                        state.enqueueUpscale()
                    } label: {
                        Label("Upscale with \(s.upscaleModel == .seedvr2_7b ? "SeedVR2-7B" : "SeedVR2-3B")", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(s.upscaleInputURL == nil || !s.engineLocation.isReady)

                    if let src = s.upscaleInputURL {
                        Button {
                            state.removeBackground(from: src)
                        } label: {
                            Label("Instant Remove Background (Apple Vision)", systemImage: "person.and.background.dotted")
                                .frame(maxWidth: .infinity)
                        }
                        .controlSize(.regular)
                    }
                }
                .padding(18)
            }
            .frame(minWidth: 390, idealWidth: 430, maxWidth: 490)

            VStack(spacing: 12) {
                ActiveJobProgressBar()

                if let before = state.upscaleInputURL, let after = state.latestUpscaledURL {
                    BeforeAfterSlider(beforeURL: before, afterURL: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack(spacing: 8) {
                        Text(after.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Button("Zoom") { state.openLightbox(urls: [after, before], startAt: 0) }
                        Button("Export…") { state.exportSheetURL = after }
                        Button("Set Desktop") { state.applyDesktop(after) }
                        Menu("More") {
                            Button("Adjust & Color Grade…") { state.adjustSheetURL = after }
                            Button("Inpaint (Brush)") { state.sendToInpaint(after) }
                            Button("Animate in Video Studio") { state.sendToVideo(after) }
                            Button("Remove Background (Apple Vision)") { state.removeBackground(from: after) }
                            Divider()
                            Button("Copy Image") { state.copyImageToClipboard(after) }
                            Button("Reveal in Finder") { state.revealInFinder(after) }
                        }
                        .frame(width: 72)
                    }
                    .controlSize(.small)
                } else if let input = state.upscaleInputURL {
                    AsyncDiskImage(url: input)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture(count: 2) {
                            state.openLightbox(urls: [input], startAt: 0)
                        }
                } else {
                    ContentUnavailableView(
                        "Drop Any Image to Super-Resolve",
                        systemImage: "sparkles.tv",
                        description: Text("SeedVR2-7B diffusion upscaling adds real photographic detail to low-res photos, renders, and screenshots — or isolate subjects instantly with Apple Vision.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
