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

    var body: some View {
        @Bindable var s = state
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
                                    .disabled(newPresetName.trimmingCharacters(in: .whitespaces).isEmpty)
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

                        // One-click Style Modifiers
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
                        trailingBadge: state.isModelInstalled(s.genModel) ? "Cached Locally" : "Downloads on First Run"
                    ) {
                        Picker("Model", selection: $s.genModel) {
                            ForEach(GenerationModel.allCases) { m in
                                Text("\(m.displayName)\(state.isModelInstalled(m) ? " ✓" : "")").tag(m)
                            }
                        }
                        .onChange(of: s.genModel) { _, newModel in
                            s.genSteps = newModel.defaultSteps
                            s.genGuidance = newModel.defaultGuidance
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

                    StudioSectionCard(title: "Dimensions & Batch") {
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

                    // Optional Image-to-Image for models that support it
                    if s.genModel.supportsImg2Img {
                        StudioSectionCard(title: "Image-to-Image (Optional)") {
                            if let initImg = s.genInitImage {
                                HStack(spacing: 10) {
                                    AsyncDiskImage(url: initImg, contentMode: .fill, maxPixelSize: 200, enableDragOut: false)
                                        .frame(width: 56, height: 42)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(initImg.lastPathComponent).font(.caption.weight(.medium)).lineLimit(1)
                                        Text(String(format: "Strength: %.0f%%", s.genInitStrength * 100))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Clear") { s.genInitImage = nil }
                                        .controlSize(.small)
                                }
                                Slider(value: $s.genInitStrength, in: 0.1...0.95, step: 0.05)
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

                    if !s.engineLocation.isReady {
                        HStack {
                            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.orange)
                            Text("MLX Engine not set up yet.")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Button("Run 1-Click Setup…") {
                                state.showOnboarding = true
                            }
                            .controlSize(.small)
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        state.enqueueGenerate()
                    } label: {
                        Label("Generate (\(s.genModel.shortName)\(s.genUseSeedVR2 ? " + SeedVR2" : ""))", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(s.genPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !s.engineLocation.isReady)
                }
                .padding(18)
            }
            .frame(minWidth: 395, idealWidth: 435, maxWidth: 495)

            // Right: Live Preview Canvas
            VStack(spacing: 12) {
                if let active = state.activeJob, case .running(let stage, let prog) = active.status {
                    HStack(spacing: 12) {
                        ProgressView(value: prog)
                            .frame(maxWidth: .infinity)
                        Text("\(stage) — \(Int(prog * 100))%")
                            .font(.caption.monospacedDigit())
                        Button("Cancel") { state.cancelActiveJob() }
                            .controlSize(.small)
                    }
                    .padding(10)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                }

                if let liveStep = state.liveStepPreviewURL, state.activeJob != nil {
                    ZStack(alignment: .topLeading) {
                        AsyncDiskImage(url: liveStep, contentMode: .fit, enableDragOut: false)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Label("Live Step Preview", systemImage: "waveform.path.ecg")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(12)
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
                        Button("Remove BG") { state.removeBackground(from: currentURL) }
                        Button("Edit") { state.sendToEdit(currentURL) }
                        Button("Upscale") { state.sendToUpscale(currentURL) }
                        Button("Export…") { state.exportSheetURL = currentURL }
                        Button("Copy") { state.copyImageToClipboard(currentURL) }
                        Button("Finder") { state.revealInFinder(currentURL) }
                    }
                    .controlSize(.small)
                } else {
                    VStack(spacing: 16) {
                        ContentUnavailableView(
                            "Ready to Create",
                            systemImage: "sparkles.rectangle.stack",
                            description: Text("Write any prompt, pick a Starter Recipe, or stack Style Modifiers — then press ⌘↩ to generate locally on \(state.hardware.summaryLabel).")
                        )

                        // Quick clickable starter cards
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], spacing: 10) {
                            ForEach(StarterRecipe.curated.prefix(4)) { recipe in
                                Button {
                                    state.applyStarterRecipe(recipe)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            MetricPill(text: recipe.category, tint: .accentColor)
                                            Spacer()
                                            Text(recipe.model.shortName)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(recipe.title)
                                            .font(.callout.weight(.semibold))
                                            .lineLimit(1)
                                        Text(recipe.prompt)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: 660)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
