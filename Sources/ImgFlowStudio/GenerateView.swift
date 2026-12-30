import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ImgFlowCore

struct GenerateView: View {
    @Environment(AppState.self) private var state
    @State private var selectedPreviewIndex = 0
    @State private var showAdvanced = false

    var body: some View {
        @Bindable var s = state
        HSplitView {
            // Left: Controls
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Generate Image")
                        .font(.title2.bold())

                    StudioSectionCard(title: "Prompt") {
                        TextEditor(text: $s.genPrompt)
                            .font(.body)
                            .frame(minHeight: 100, maxHeight: 160)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))

                        DisclosureGroup("Negative Prompt (Optional)") {
                            TextField("Things to avoid (e.g. blurry, watermark, text)", text: $s.genNegativePrompt)
                                .textFieldStyle(.roundedBorder)
                                .padding(.top, 4)
                        }
                        .font(.caption)
                    }

                    StudioSectionCard(title: "Model & Quality") {
                        Picker("Model", selection: $s.genModel) {
                            ForEach(GenerationModel.allCases) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .onChange(of: s.genModel) { _, newModel in
                            s.genSteps = newModel.defaultSteps
                            s.genGuidance = newModel.defaultGuidance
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
                                .font(.callout)
                                .frame(width: 80, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.genSteps) },
                                set: { s.genSteps = Int($0.rounded()) }
                            ), in: 2...40, step: 1)
                        }

                        if s.genModel.supportsGuidance {
                            HStack {
                                Text(String(format: "Guidance: %.1f", s.genGuidance))
                                    .font(.callout)
                                    .frame(width: 100, alignment: .leading)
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
                            Stepper("Batch Count: \(s.genBatchCount)", value: $s.genBatchCount, in: 1...8)
                            Spacer()
                            Picker("Format", selection: $s.genFormat) {
                                ForEach(OutputImageFormat.allCases) { f in
                                    Text(f.displayName).tag(f)
                                }
                            }
                            .frame(width: 130)
                        }

                        HStack {
                            Text("Seed")
                            TextField("Random", text: $s.genSeedText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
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
                                    .font(.caption)
                                    .frame(width: 120, alignment: .leading)
                                Slider(value: Binding(
                                    get: { Double(s.genSeedVR2Res) },
                                    set: { s.genSeedVR2Res = Int(($0 / 64.0).rounded()) * 64 }
                                ), in: 1024...2560, step: 64)
                            }
                            HStack {
                                Text(String(format: "Softness: %.2f", s.genSeedVR2Softness))
                                    .font(.caption)
                                    .frame(width: 120, alignment: .leading)
                                Slider(value: $s.genSeedVR2Softness, in: 0.0...1.0, step: 0.05)
                            }
                        }
                    }

                    DisclosureGroup("Advanced (LoRA & Output Folder)", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                TextField("Optional LoRA .safetensors path", text: $s.genLoraPath)
                                    .textFieldStyle(.roundedBorder)
                                Button("Browse…") {
                                    let panel = NSOpenPanel()
                                    panel.allowedContentTypes = [.data]
                                    if panel.runModal() == .OK, let u = panel.url {
                                        s.genLoraPath = u.path
                                    }
                                }
                            }
                            if !s.genLoraPath.isEmpty {
                                HStack {
                                    Text(String(format: "LoRA Scale: %.2f", s.genLoraScale))
                                        .font(.caption)
                                    Slider(value: $s.genLoraScale, in: 0.1...1.5, step: 0.05)
                                }
                            }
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
            .frame(minWidth: 380, idealWidth: 420, maxWidth: 480)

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

                if !state.latestGeneratedURLs.isEmpty {
                    let safeIdx = min(selectedPreviewIndex, state.latestGeneratedURLs.count - 1)
                    let currentURL = state.latestGeneratedURLs[safeIdx]

                    AsyncDiskImage(url: currentURL)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    if state.latestGeneratedURLs.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(state.latestGeneratedURLs.enumerated()), id: \.offset) { idx, u in
                                    Button {
                                        selectedPreviewIndex = idx
                                    } label: {
                                        AsyncDiskImage(url: u, contentMode: .fill)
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

                    HStack {
                        Text(currentURL.lastPathComponent)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Edit") { state.sendToEdit(currentURL) }
                        Button("Upscale") { state.sendToUpscale(currentURL) }
                        Button("Copy") { state.copyImageToClipboard(currentURL) }
                        Button("Set Desktop") { state.applyDesktop(currentURL) }
                        Button("Finder") { state.revealInFinder(currentURL) }
                    }
                    .controlSize(.small)
                } else {
                    ContentUnavailableView(
                        "Ready to Create",
                        systemImage: "sparkles.rectangle.stack",
                        description: Text("Enter any prompt on the left and press ⌘↩ to generate locally with FLUX 3 Image Klein + SeedVR2-7B.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
