import SwiftUI
import ImgFlowCore

struct EditView: View {
    @Environment(AppState.self) private var state

    private var editableModels: [GenerationModel] {
        GenerationModel.allCases.filter(\.supportsEdit)
    }

    var body: some View {
        @Bindable var s = state
        HSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Edit & Compose (1–10 Images)")
                        .font(.title2.bold())

                    StudioSectionCard(title: "Reference Images (\(s.editReferenceImages.count)/10)") {
                        ImageFileDropZone(
                            title: "Drop or Choose Reference Images",
                            subtitle: "Supports 1 to 10 images for FLUX 3 / FLUX.2 / Qwen 2.1 / Ideogram 4.6 editing",
                            allowMultiple: true
                        ) { urls in
                            for u in urls where !s.editReferenceImages.contains(u) && s.editReferenceImages.count < 10 {
                                s.editReferenceImages.append(u)
                            }
                        }

                        if !s.editReferenceImages.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(s.editReferenceImages, id: \.self) { url in
                                        ZStack(alignment: .topTrailing) {
                                            AsyncDiskImage(url: url, contentMode: .fill, maxPixelSize: 220)
                                                .frame(width: 92, height: 64)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                            Button {
                                                s.editReferenceImages.removeAll { $0 == url }
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .foregroundStyle(.white, .black.opacity(0.75))
                                            }
                                            .buttonStyle(.plain)
                                            .padding(3)
                                        }
                                    }
                                }
                            }
                            HStack {
                                Button("Clear All References") {
                                    s.editReferenceImages.removeAll()
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                                Spacer()
                                if let first = s.editReferenceImages.first {
                                    Button("Remove BG (Vision)") {
                                        state.removeBackground(from: first)
                                    }
                                    .controlSize(.small)
                                }
                            }
                        }
                    }

                    StudioSectionCard(title: "Edit Caption (Describe the Desired Result)") {
                        TextEditor(text: $s.editPrompt)
                            .font(.body)
                            .frame(minHeight: 100, maxHeight: 150)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        Text("Tip: Describe both what stays identical and what changes (lighting, outfit, background, material, text).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    StudioSectionCard(title: "Settings") {
                        Picker("Edit Model", selection: $s.editModel) {
                            ForEach(editableModels) { m in
                                Text("\(m.displayName)\(state.isModelInstalled(m) ? " ✓" : "")").tag(m)
                            }
                        }
                        .onChange(of: s.editModel) { _, newM in
                            s.editSteps = newM.defaultSteps
                            s.editGuidance = newM.defaultGuidance
                        }

                        Picker("Output Aspect", selection: $s.editPreset) {
                            ForEach(AspectPreset.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        if s.editPreset == .custom {
                            HStack {
                                Text("W")
                                TextField("2048", value: $s.editCustomWidth, format: .number).textFieldStyle(.roundedBorder)
                                Text("H")
                                TextField("1152", value: $s.editCustomHeight, format: .number).textFieldStyle(.roundedBorder)
                            }
                        }

                        Picker("Quantization", selection: $s.editQuantize) {
                            ForEach(QuantizationLevel.allCases) { q in Text(q.displayName).tag(q) }
                        }

                        HStack {
                            Text("Steps: \(s.editSteps)")
                                .font(.callout.monospacedDigit())
                                .frame(width: 78, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.editSteps) },
                                set: { s.editSteps = Int($0.rounded()) }
                            ), in: 2...32, step: 1)
                        }

                        if s.editModel.supportsEditGuidance {
                            HStack {
                                Text(String(format: "Guidance: %.1f", s.editGuidance))
                                    .font(.callout.monospacedDigit())
                                    .frame(width: 96, alignment: .leading)
                                Slider(value: $s.editGuidance, in: 1.0...10.0, step: 0.5)
                            }
                        }

                        HStack {
                            Text("Seed")
                            TextField("Random", text: $s.editSeedText).textFieldStyle(.roundedBorder).frame(width: 110)
                            Picker("Format", selection: $s.editFormat) {
                                ForEach(OutputImageFormat.allCases) { f in Text(f.displayName).tag(f) }
                            }
                        }

                        Toggle("Upscale Result with SeedVR2", isOn: $s.editUseSeedVR2)
                        Toggle("Live Step-by-Step Preview", isOn: $s.editLiveStepPreview)
                    }

                    Button {
                        state.enqueueEdit()
                    } label: {
                        Label("Run Edit (\(s.editModel.shortName))", systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(s.editReferenceImages.isEmpty || s.editPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !s.engineLocation.isReady)
                }
                .padding(18)
            }
            .frame(minWidth: 390, idealWidth: 430, maxWidth: 490)

            VStack(spacing: 12) {
                if let liveStep = state.liveStepPreviewURL, state.activeJob != nil {
                    ZStack(alignment: .topLeading) {
                        AsyncDiskImage(url: liveStep, contentMode: .fit, enableDragOut: false)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Label("Live Edit Preview", systemImage: "waveform.path.ecg")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(12)
                    }
                } else if let before = state.editReferenceImages.first, let after = state.latestEditedURL {
                    BeforeAfterSlider(beforeURL: before, afterURL: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack(spacing: 8) {
                        Text(after.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Button("Zoom") { state.openLightbox(urls: [after, before], startAt: 0) }
                        Button("Use as Reference") { state.editReferenceImages = [after] }
                        Button("Remove BG") { state.removeBackground(from: after) }
                        Button("Upscale") { state.sendToUpscale(after) }
                        Button("Export…") { state.exportSheetURL = after }
                        Button("Copy") { state.copyImageToClipboard(after) }
                        Button("Finder") { state.revealInFinder(after) }
                    }
                    .controlSize(.small)
                } else if let ref = state.editReferenceImages.first {
                    AsyncDiskImage(url: ref)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture(count: 2) {
                            state.openLightbox(urls: state.editReferenceImages, startAt: 0)
                        }
                } else {
                    ContentUnavailableView(
                        "Drop Images to Edit or Combine",
                        systemImage: "wand.and.stars.inverse",
                        description: Text("Add 1 to 10 reference images to relight, restyle, swap backgrounds, or compose new scenes with FLUX 3, Qwen 2.1, or Ideogram 4.6.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
