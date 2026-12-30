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
                            subtitle: "Supports 1 to 10 images for FLUX 3 / FLUX.2 / Qwen editing",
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
                                            AsyncDiskImage(url: url, contentMode: .fill)
                                                .frame(width: 90, height: 64)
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
                            Button("Clear All References") {
                                s.editReferenceImages.removeAll()
                            }
                            .font(.caption)
                            .buttonStyle(.borderless)
                        }
                    }

                    StudioSectionCard(title: "Edit Caption (Describe the Desired Result)") {
                        TextEditor(text: $s.editPrompt)
                            .font(.body)
                            .frame(minHeight: 100, maxHeight: 150)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        Text("Tip: FLUX 3 Edit works best with a full caption describing what stays the same and what changes.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    StudioSectionCard(title: "Settings") {
                        Picker("Edit Model", selection: $s.editModel) {
                            ForEach(editableModels) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .onChange(of: s.editModel) { _, newM in s.editSteps = newM.defaultSteps }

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
                            Text("Steps: \(s.editSteps)").frame(width: 75, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.editSteps) },
                                set: { s.editSteps = Int($0.rounded()) }
                            ), in: 2...32, step: 1)
                        }

                        HStack {
                            Text("Seed")
                            TextField("Random", text: $s.editSeedText).textFieldStyle(.roundedBorder).frame(width: 110)
                            Picker("Format", selection: $s.editFormat) {
                                ForEach(OutputImageFormat.allCases) { f in Text(f.displayName).tag(f) }
                            }
                        }

                        Toggle("Upscale Result with SeedVR2-7B", isOn: $s.editUseSeedVR2)
                    }

                    Button {
                        state.enqueueEdit()
                    } label: {
                        Label("Run Edit", systemImage: "wand.and.stars")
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
            .frame(minWidth: 380, idealWidth: 420, maxWidth: 480)

            VStack(spacing: 12) {
                if let before = state.editReferenceImages.first, let after = state.latestEditedURL {
                    BeforeAfterSlider(beforeURL: before, afterURL: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack {
                        Text(after.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Use Result as Reference") {
                            state.editReferenceImages = [after]
                        }
                        Button("Upscale") { state.sendToUpscale(after) }
                        Button("Copy") { state.copyImageToClipboard(after) }
                        Button("Finder") { state.revealInFinder(after) }
                    }
                    .controlSize(.small)
                } else if let ref = state.editReferenceImages.first {
                    AsyncDiskImage(url: ref)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    ContentUnavailableView(
                        "Drop Images to Edit or Combine",
                        systemImage: "wand.and.stars.inverse",
                        description: Text("Add 1 to 10 reference images to relight, restyle, swap backgrounds, or compose new scenes with FLUX 3 Edit.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
