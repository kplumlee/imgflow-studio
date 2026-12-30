import SwiftUI
import ImgFlowCore

struct EditView: View {
    @Environment(AppState.self) private var state

    private var editableModels: [GenerationModel] {
        GenerationModel.allCases.filter(\.supportsEdit)
    }

    private var actualOutputSizeLabel: String {
        let dims: (Int, Int)
        if state.editPreset == .custom {
            dims = state.editUseSeedVR2
                ? (min(8192, max(256, state.editCustomWidth)), min(8192, max(256, state.editCustomHeight)))
                : AspectPreset.alignedBaseSize(targetWidth: state.editCustomWidth, targetHeight: state.editCustomHeight)
        } else {
            dims = state.editUseSeedVR2 ? state.editPreset.targetUpscaledSize : state.editPreset.baseGenerationSize
        }
        return "Output \(dims.0)×\(dims.1)"
    }

    var body: some View {
        @Bindable var s = state
        let modelBinding = Binding<GenerationModel>(
            get: { s.editModel },
            set: { newM in
                s.editModel = newM
                s.editSteps = newM.defaultSteps
                s.editGuidance = newM.defaultGuidance
            }
        )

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
                            let oldFirst = s.editReferenceImages.first
                            for u in urls where !s.editReferenceImages.contains(u) && s.editReferenceImages.count < 10 {
                                s.editReferenceImages.append(u)
                            }
                            if s.editReferenceImages.first != oldFirst {
                                s.latestEditedURL = nil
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
                                                let wasFirst = (s.editReferenceImages.first == url)
                                                s.editReferenceImages.removeAll { $0 == url }
                                                if wasFirst { s.latestEditedURL = nil }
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
                                    s.latestEditedURL = nil
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                                Spacer()
                                if let first = s.editReferenceImages.first {
                                    Button("Remove BG (1st Ref)") {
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

                    StudioSectionCard(title: "Settings", trailingBadge: actualOutputSizeLabel) {
                        Picker("Edit Model", selection: modelBinding) {
                            ForEach(editableModels) { m in
                                Text("\(m.displayName)\(state.isModelInstalled(m) ? " ✓" : "")").tag(m)
                            }
                        }

                        Picker("Output Aspect", selection: $s.editPreset) {
                            ForEach(AspectPreset.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        .onChange(of: s.editPreset) { _, newP in
                            if newP != .custom {
                                s.editSeedVR2Res = newP.seedVR2ShortSide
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
                            TextField("Random", text: $s.editSeedText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                                .onChange(of: s.editSeedText) { _, val in
                                    let filtered = val.filter(\.isNumber)
                                    if filtered != val { s.editSeedText = filtered }
                                }
                            Picker("Format", selection: $s.editFormat) {
                                ForEach(OutputImageFormat.allCases) { f in Text(f.displayName).tag(f) }
                            }
                        }

                        Toggle("Upscale Result with SeedVR2", isOn: $s.editUseSeedVR2)
                        if s.editUseSeedVR2 {
                            Picker("Upscaler", selection: $s.editUpscalerModel) {
                                ForEach(UpscalerModel.allCases) { u in Text(u.displayName).tag(u) }
                            }
                        }
                        Toggle("Live Step-by-Step Preview", isOn: $s.editLiveStepPreview)
                    }

                    EngineSetupWarningBanner()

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
                ActiveJobProgressBar()

                if let liveStep = state.liveStepPreviewURL, state.activeJob != nil {
                    LiveStepPreviewPane(url: liveStep, label: "Live Edit Preview")
                } else if let before = state.editReferenceImages.first, let after = state.latestEditedURL {
                    BeforeAfterSlider(beforeURL: before, afterURL: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HStack(spacing: 8) {
                        Text(after.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Button("Zoom") { state.openLightbox(urls: [after, before], startAt: 0) }
                        Button("Use as Ref") {
                            state.editReferenceImages = [after]
                            state.latestEditedURL = nil
                        }
                        Button("Export…") { state.exportSheetURL = after }
                        Menu("More") {
                            Button("Adjust & Color Grade…") { state.adjustSheetURL = after }
                            Button("Inpaint (Brush)") { state.sendToInpaint(after) }
                            Button("Animate in Video Studio") { state.sendToVideo(after) }
                            Button("Remove Background (Apple Vision)") { state.removeBackground(from: after) }
                            Button("Send to Upscale") { state.sendToUpscale(after) }
                            Divider()
                            Button("Copy Image") { state.copyImageToClipboard(after) }
                            Button("Reveal in Finder") { state.revealInFinder(after) }
                        }
                        .frame(width: 72)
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
