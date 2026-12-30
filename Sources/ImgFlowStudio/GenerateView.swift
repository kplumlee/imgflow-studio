import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ImgFlowCore

struct GenerateView: View {
    @Environment(AppState.self) private var state
    @State private var selectedPreviewIndex = 0
    @State private var showAdvanced = false
    @State private var showSavePresetPopover = false
    @State private var newPresetName = ""

    private var actualOutputSizeLabel: String {
        let dims: (Int, Int)
        if state.genPreset == .custom {
            dims = state.genUseSeedVR2
                ? (min(8192, max(256, state.genCustomWidth)), min(8192, max(256, state.genCustomHeight)))
                : AspectPreset.alignedBaseSize(targetWidth: state.genCustomWidth, targetHeight: state.genCustomHeight)
        } else {
            dims = state.genUseSeedVR2 ? state.genPreset.targetUpscaledSize : state.genPreset.baseGenerationSize
        }
        return "Output \(dims.0)×\(dims.1)"
    }

    var body: some View {
        @Bindable var s = state
        let modelBinding = Binding<GenerationModel>(
            get: { s.genModel },
            set: { newModel in
                s.genModel = newModel
                s.genSteps = newModel.defaultSteps
                s.genGuidance = newModel.defaultGuidance
            }
        )

        HSplitView {
            // Left: Controls
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Generate Image")
                            .font(.title2.bold())
                        Spacer()
                        Menu {
                            Section("Starter Recipes") {
                                ForEach(StarterRecipe.curated) { recipe in
                                    Button("\(recipe.category): \(recipe.title)") {
                                        state.applyStarterRecipe(recipe)
                                    }
                                }
                            }
                            if !state.savedPresets.isEmpty {
                                Section("Your Saved Presets") {
                                    ForEach(state.savedPresets) { preset in
                                        Button(preset.name) {
                                            state.applySavedPreset(preset)
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Recipes", systemImage: "sparkles.rectangle.stack")
                        }
                        .controlSize(.small)

                        Button {
                            newPresetName = String(s.genPrompt.prefix(28)).trimmingCharacters(in: .whitespacesAndNewlines)
                            showSavePresetPopover = true
                        } label: {
                            Image(systemName: "bookmark.fill")
                        }
                        .controlSize(.small)
                        .disabled(s.genPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Save current prompt & settings as a reusable preset")
                        .popover(isPresented: $showSavePresetPopover) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Save Prompt Preset").font(.headline)
                                TextField("Preset name", text: $newPresetName)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 240)
                                HStack {
                                    Spacer()
                                    Button("Save") {
                                        state.saveCurrentPromptPreset(named: newPresetName)
                                        showSavePresetPopover = false
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                            .padding(14)
                        }
                    }

                    StudioSectionCard(title: "Prompt") {
                        TextEditor(text: $s.genPrompt)
                            .font(.body)
                            .frame(minHeight: 96, maxHeight: 155)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(PromptStyleModifier.curated) { mod in
                                    Button {
                                        state.applyStyleModifier(mod)
                                    } label: {
                                        Label(mod.name, systemImage: mod.icon)
                                            .font(.caption2.weight(.medium))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(.secondary.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Append: \(mod.suffix)")
                                }
                            }
                        }

                        if s.genModel.supportsNegativePrompt {
                            DisclosureGroup("Negative Prompt (Supported by \(s.genModel.shortName))") {
                                TextField("Things to avoid (e.g. blurry, watermark, distorted hands)", text: $s.genNegativePrompt)
                                    .textFieldStyle(.roundedBorder)
                                    .padding(.top, 4)
                            }
                            .font(.caption)
                        }
                    }

                    StudioSectionCard(
                        title: "Model & Quality",
                        trailingBadge: s.genCompareMode ? "\(s.genCompareModels.count) Selected" : (state.isModelInstalled(s.genModel) ? "Cached Locally" : "Downloads on First Run")
                    ) {
                        Toggle("Compare Models Side-by-Side (Same Prompt & Seed)", isOn: $s.genCompareMode)
                            .font(.callout.weight(.medium))

                        if s.genCompareMode {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 6)], spacing: 6) {
                                ForEach(GenerationModel.allCases) { m in
                                    let picked = s.genCompareModels.contains(m)
                                    Button {
                                        if picked {
                                            s.genCompareModels.remove(m)
                                        } else if s.genCompareModels.count < 4 {
                                            s.genCompareModels.insert(m)
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(picked ? Color.accentColor : .secondary)
                                            Text(m.shortName)
                                                .font(.caption)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(picked ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Text("Pick 2 to 4 models to render side-by-side with the exact same seed.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Model", selection: modelBinding) {
                                ForEach(GenerationModel.allCases) { m in
                                    Text("\(m.displayName)\(state.isModelInstalled(m) ? " ✓" : "")").tag(m)
                                }
                            }

                            HStack(spacing: 6) {
                                MetricPill(text: s.genModel.categoryTag, tint: .accentColor)
                                MetricPill(
                                    text: "\(s.genModel.recommendedMinRAMGB) GB+ RAM",
                                    tint: state.hardware.memoryGB >= s.genModel.recommendedMinRAMGB ? .green : .orange
                                )
                                if s.genModel.supportsImg2Img {
                                    MetricPill(text: "Img2Img", tint: .purple)
                                }
                                if s.genModel.supportsLoRA {
                                    MetricPill(text: "LoRA", tint: .teal)
                                }
                            }

                            Text(s.genModel.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Picker("Quantization", selection: $s.genQuantize) {
                            ForEach(QuantizationLevel.allCases) { q in
                                Text(q.displayName).tag(q)
                            }
                        }

                        HStack {
                            Text("Steps: \(s.genSteps)")
                                .font(.callout.monospacedDigit())
                                .frame(width: 82, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.genSteps) },
                                set: { s.genSteps = Int($0.rounded()) }
                            ), in: 2...40, step: 1)
                        }

                        if s.genModel.supportsGuidance {
                            HStack {
                                Text(String(format: "Guidance: %.1f", s.genGuidance))
                                    .font(.callout.monospacedDigit())
                                    .frame(width: 102, alignment: .leading)
                                Slider(value: $s.genGuidance, in: 1.0...10.0, step: 0.5)
                            }
                        }
                    }

                    StudioSectionCard(title: "Dimensions & Batch", trailingBadge: actualOutputSizeLabel) {
                        Picker("Aspect Preset", selection: $s.genPreset) {
                            ForEach(AspectPreset.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        .onChange(of: s.genPreset) { _, newPreset in
                            if newPreset != .custom {
                                s.genSeedVR2Res = newPreset.seedVR2ShortSide
                            }
                        }

                        if s.genPreset == .custom {
                            HStack {
                                Text("Width")
                                TextField("2048", value: $s.genCustomWidth, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                Text("Height")
                                TextField("1152", value: $s.genCustomHeight, format: .number)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }

                        HStack {
                            Stepper("Batch: \(s.genBatchCount)", value: $s.genBatchCount, in: 1...8)
                            Spacer()
                            Picker("Format", selection: $s.genFormat) {
                                ForEach(OutputImageFormat.allCases) { f in
                                    Text(f.displayName).tag(f)
                                }
                            }
                            .frame(width: 132)
                        }
                        if s.genBatchCount > 1 {
                            Text("Single-load batching: model loads once and generates all \(s.genBatchCount) seeds back-to-back.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        HStack {
                            Text("Seed")
                            TextField("Random", text: $s.genSeedText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 112)
                                .onChange(of: s.genSeedText) { _, val in
                                    let filtered = val.filter(\.isNumber)
                                    if filtered != val { s.genSeedText = filtered }
                                }
                            Button {
                                s.genSeedText = String(Int.random(in: 1000...999_999))
                            } label: {
                                Image(systemName: "dice")
                            }
                            .help("Generate random seed")
                            Button("Clear") { s.genSeedText = "" }
                                .buttonStyle(.borderless)
                                .font(.caption)
                        }
                    }

                    if s.genModel.supportsImg2Img {
                        StudioSectionCard(title: "Image-to-Image (Optional)") {
                            if let initImg = s.genInitImage {
                                ConditioningImageRow(
                                    labelPrefix: "",
                                    url: initImg,
                                    strength: $s.genInitStrength,
                                    range: 0.1...0.95
                                ) {
                                    s.genInitImage = nil
                                }
                            } else {
                                ImageFileDropZone(
                                    title: "Drop Init Image (Img2Img)",
                                    subtitle: "Supported by \(s.genModel.shortName) — guide composition from an existing photo",
                                    allowMultiple: false
                                ) { urls in
                                    s.genInitImage = urls.first
                                }
                            }
                        }
                    }

                    StudioSectionCard(title: "SeedVR2 Diffusion Upscaler") {
                        Toggle("Upscale with SeedVR2 (Super-Resolution)", isOn: $s.genUseSeedVR2)
                        if s.genUseSeedVR2 {
                            Picker("Upscaler", selection: $s.genUpscalerModel) {
                                ForEach(UpscalerModel.allCases) { u in
                                    Text(u.displayName).tag(u)
                                }
                            }
                            HStack {
                                Text("Short Side: \(s.genSeedVR2Res)px")
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 124, alignment: .leading)
                                Slider(value: Binding(
                                    get: { Double(s.genSeedVR2Res) },
                                    set: { s.genSeedVR2Res = Int(($0 / 64.0).rounded()) * 64 }
                                ), in: 1024...2560, step: 64)
                            }
                            HStack {
                                Text(String(format: "Softness: %.2f", s.genSeedVR2Softness))
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 124, alignment: .leading)
                                Slider(value: $s.genSeedVR2Softness, in: 0.0...1.0, step: 0.05)
                            }
                        }
                    }

                    DisclosureGroup("Advanced (Multi-LoRA, Live Preview & Folder)", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Live Step-by-Step Preview (slower VAE decode per step)", isOn: $s.genLiveStepPreview)
                                .font(.caption)

                            if s.genModel.supportsLoRA {
                                Divider()
                                HStack {
                                    Text("LoRA Stack (\(s.genLoRAs.count))").font(.caption.weight(.semibold))
                                    Spacer()
                                    Button("Add LoRA…") {
                                        let panel = NSOpenPanel()
                                        panel.allowedContentTypes = [.data]
                                        if panel.runModal() == .OK, let u = panel.url {
                                            s.genLoRAs.append(LoRASpec(path: u.path, scale: 0.8))
                                        }
                                    }
                                    .controlSize(.small)
                                }
                                ForEach($s.genLoRAs) { $lora in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Toggle("", isOn: $lora.isEnabled).labelsHidden()
                                            Text(lora.displayName).font(.caption).lineLimit(1)
                                            Spacer()
                                            Text(String(format: "%.2f", lora.scale)).font(.caption2.monospacedDigit())
                                            Button {
                                                s.genLoRAs.removeAll { $0.id == lora.id }
                                            } label: {
                                                Image(systemName: "trash").font(.caption)
                                            }
                                            .buttonStyle(.borderless)
                                        }
                                        Slider(value: $lora.scale, in: 0.05...1.5, step: 0.05)
                                    }
                                }
                            }

                            Divider()
                            HStack {
                                Text("Save to: \(s.outputDirectory.lastPathComponent)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Change Folder…") {
                                    if let dir = chooseDirectoryPanel(title: "Choose Output Folder", current: s.outputDirectory) {
                                        s.outputDirectory = dir
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))

                    EngineSetupWarningBanner()

                    Button {
                        state.enqueueGenerate()
                    } label: {
                        Label(
                            s.genCompareMode
                                ? "Compare \(s.genCompareModels.count) Models Side-by-Side"
                                : "Generate (\(s.genModel.shortName)\(s.genUseSeedVR2 ? " + SeedVR2" : ""))",
                            systemImage: s.genCompareMode ? "square.grid.2x2.fill" : "sparkles"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(
                        s.genPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        !s.engineLocation.isReady ||
                        (s.genCompareMode && s.genCompareModels.count < 2)
                    )
                }
                .padding(18)
            }
            .frame(minWidth: 395, idealWidth: 435, maxWidth: 495)

            // Right: Live Preview Canvas
            VStack(spacing: 12) {
                ActiveJobProgressBar()

                if let liveStep = state.liveStepPreviewURL, state.activeJob != nil {
                    LiveStepPreviewPane(url: liveStep, label: "Live Step Preview")
                } else if state.genCompareMode && !state.latestCompareResults.isEmpty {
                    HStack {
                        MetricPill(text: "Model Bakeoff (\(state.latestCompareResults.count) Models)", tint: .accentColor)
                        Spacer()
                        Button("Clear Comparison") { state.latestCompareResults.removeAll() }
                            .controlSize(.small)
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(Array(state.latestCompareResults.enumerated()), id: \.offset) { idx, pair in
                                VStack(alignment: .leading, spacing: 6) {
                                    ZStack(alignment: .topLeading) {
                                        AsyncDiskImage(url: pair.url, contentMode: .fit, maxPixelSize: 1200)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 250)
                                            .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 10))
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                            .onTapGesture(count: 2) {
                                                state.openLightbox(urls: state.latestCompareResults.map(\.url), startAt: idx)
                                            }
                                        MetricPill(text: pair.model.shortName, tint: .accentColor)
                                            .padding(8)
                                    }
                                    HStack(spacing: 6) {
                                        Button("Zoom") { state.openLightbox(urls: state.latestCompareResults.map(\.url), startAt: idx) }
                                        Button("Upscale") { state.sendToUpscale(pair.url) }
                                        Button("Adjust") { state.adjustSheetURL = pair.url }
                                        Button("Animate") { state.sendToVideo(pair.url) }
                                        Spacer()
                                        Button {
                                            state.toggleFavorite(pair.url)
                                        } label: {
                                            Image(systemName: state.isFavorite(pair.url) ? "star.fill" : "star")
                                                .foregroundStyle(state.isFavorite(pair.url) ? .yellow : .secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .controlSize(.mini)
                                }
                                .padding(8)
                                .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                } else if !state.latestGeneratedURLs.isEmpty {
                    let safeIdx = min(selectedPreviewIndex, state.latestGeneratedURLs.count - 1)
                    let currentURL = state.latestGeneratedURLs[safeIdx]

                    AsyncDiskImage(url: currentURL)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture(count: 2) {
                            state.openLightbox(urls: state.latestGeneratedURLs, startAt: safeIdx)
                        }

                    if state.latestGeneratedURLs.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(state.latestGeneratedURLs.enumerated()), id: \.offset) { idx, u in
                                    Button {
                                        selectedPreviewIndex = idx
                                    } label: {
                                        AsyncDiskImage(url: u, contentMode: .fill, maxPixelSize: 220)
                                            .frame(width: 96, height: 60)
                                            .clipShape(RoundedRectangle(cornerRadius: 6))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6)
                                                    .stroke(idx == safeIdx ? Color.accentColor : .clear, lineWidth: 2)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Text(currentURL.lastPathComponent)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Zoom") { state.openLightbox(urls: state.latestGeneratedURLs, startAt: safeIdx) }
                        Button("Edit") { state.sendToEdit(currentURL) }
                        Button("Animate") { state.sendToVideo(currentURL) }
                        Button("Export…") { state.exportSheetURL = currentURL }
                        Menu("More") {
                            Button("Adjust & Color Grade…") { state.adjustSheetURL = currentURL }
                            Button("Inpaint (Brush)") { state.sendToInpaint(currentURL) }
                            Button("Remove Background (Apple Vision)") { state.removeBackground(from: currentURL) }
                            Button("Send to Upscale") { state.sendToUpscale(currentURL) }
                            Button(state.isFavorite(currentURL) ? "Remove Favorite ★" : "Add to Favorites ☆") { state.toggleFavorite(currentURL) }
                            Button("Set as Desktop Wallpaper") { state.applyDesktop(currentURL) }
                            Divider()
                            Button("Copy Image") { state.copyImageToClipboard(currentURL) }
                            Button("Reveal in Finder") { state.revealInFinder(currentURL) }
                        }
                        .frame(width: 72)
                    }
                    .controlSize(.small)
                } else {
                    VStack(spacing: 16) {
                        ContentUnavailableView(
                            "Ready to Create",
                            systemImage: "sparkles.rectangle.stack",
                            description: Text("Write any prompt, pick a Starter Recipe, or stack Style Modifiers — then press ⌘↩ to generate locally on \(state.hardware.summaryLabel).")
                        )

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], spacing: 10) {
                            ForEach(StarterRecipe.curated.prefix(4)) { recipe in
                                StarterRecipeCard(
                                    category: recipe.category,
                                    modelLabel: recipe.model.shortName,
                                    title: recipe.title,
                                    prompt: recipe.prompt
                                ) {
                                    state.applyStarterRecipe(recipe)
                                }
                            }
                        }
                        .frame(maxWidth: 660)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
        .onChange(of: state.latestGeneratedURLs) { _, _ in
            selectedPreviewIndex = 0
        }
    }
}
