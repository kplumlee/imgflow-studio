import SwiftUI
import AppKit
import ImgFlowCore

struct VideoView: View {
    @Environment(AppState.self) private var state
    @State private var showAdvanced = false

    private var alignedDims: (width: Int, height: Int) {
        let raw = state.vidAspectPreset == .custom ? (state.vidCustomWidth, state.vidCustomHeight) : state.vidAspectPreset.dimensions
        return state.vidModel.alignedDimensions(width: raw.0, height: raw.1)
    }

    private var alignedFrames: Int {
        state.vidModel.alignedFrameCount(state.vidNumFrames)
    }

    private var effectiveFPS: Int {
        state.vidModel.family == .ltx2 ? state.vidFPS : 16
    }

    private var durationSeconds: Double {
        Double(alignedFrames) / Double(max(1, effectiveFPS))
    }

    var body: some View {
        @Bindable var s = state
        let modelBinding = Binding<VideoModel>(
            get: { s.vidModel },
            set: { newModel in
                s.vidModel = newModel
                s.vidSteps = newModel.defaultSteps
                s.vidCFGScale = newModel.defaultGuidance
                if newModel == .ltx2Distilled {
                    s.vidLTXPipeline = .distilled
                } else if newModel == .ltx2Dev {
                    s.vidLTXPipeline = .devTwoStage
                }
            }
        )

        HSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Video Studio (MLX)")
                            .font(.title2.bold())
                        Spacer()
                        Menu {
                            ForEach(VideoStarterRecipe.curated) { recipe in
                                Button("\(recipe.category): \(recipe.title)") {
                                    state.applyVideoStarterRecipe(recipe)
                                }
                            }
                        } label: {
                            Label("Recipes", systemImage: "film.stack")
                        }
                        .controlSize(.small)
                    }

                    if !state.videoEngineLocation.isReady {
                        StudioSectionCard(title: "One-Click Video Engine Setup") {
                            Text("Install the self-contained MLX Video Engine (LTX-2 with synced audio + Wan 2.2) using the bundled uv runtime. Zero Terminal, zero git, zero Ollama.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack {
                                Button(state.isInstallingVideoEngine ? "Installing MLX Video Engine…" : "Install MLX Video Engine Now") {
                                    state.installOrUpdateVideoEngine()
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(state.isInstallingVideoEngine)
                                if state.isInstallingVideoEngine {
                                    ProgressView().controlSize(.small)
                                }
                            }
                            if state.isInstallingVideoEngine && !state.engineInstallLog.isEmpty {
                                MonospaceLogBox(lines: state.engineInstallLog, height: 96)
                            }
                        }
                    }

                    StudioSectionCard(title: "Prompt") {
                        TextEditor(text: $s.vidPrompt)
                            .font(.body)
                            .frame(minHeight: 88, maxHeight: 140)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))

                        if s.vidModel.family == .ltx2 {
                            Toggle("Auto-Enhance Prompt with Gemma", isOn: $s.vidEnhancePrompt)
                                .font(.caption)
                        }

                        if s.vidModel.supportsNegativePrompt {
                            DisclosureGroup("Negative Prompt (Optional)") {
                                TextField("blurry, jitter, distorted motion, watermark", text: $s.vidNegativePrompt)
                                    .textFieldStyle(.roundedBorder)
                                    .padding(.top, 4)
                            }
                            .font(.caption)
                        }
                    }

                    StudioSectionCard(
                        title: "Video Model & Pipeline",
                        trailingBadge: state.isVideoModelInstalled(s.vidModel) ? "Cached Locally" : "Downloads on Run"
                    ) {
                        Picker("Model", selection: modelBinding) {
                            ForEach(VideoModel.allCases) { m in
                                Text("\(m.displayName)\(state.isVideoModelInstalled(m) ? " ✓" : "")").tag(m)
                            }
                        }

                        HStack(spacing: 6) {
                            MetricPill(text: s.vidModel.categoryTag, tint: .accentColor)
                            MetricPill(
                                text: "\(s.vidModel.recommendedMinRAMGB) GB+ RAM",
                                tint: state.hardware.memoryGB >= s.vidModel.recommendedMinRAMGB ? .green : .orange
                            )
                            if s.vidModel.supportsAudio {
                                MetricPill(text: "Synced Audio", tint: .purple)
                            }
                        }

                        Text(s.vidModel.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if s.vidModel.family == .ltx2 {
                            Toggle("Generate Synchronized Audio", isOn: $s.vidEnableAudio)
                                .font(.callout)

                            if s.vidModel == .ltx2Dev {
                                Picker("LTX-2 Pipeline", selection: $s.vidLTXPipeline) {
                                    ForEach(LTX2Pipeline.allCases.filter { $0 != .distilled }) { p in
                                        Text(p.displayName).tag(p)
                                    }
                                }
                            }
                        } else {
                            Picker("Wan 2.2 Scheduler", selection: $s.vidWanScheduler) {
                                ForEach(WanScheduler.allCases) { sc in
                                    Text(sc.displayName).tag(sc)
                                }
                            }
                        }
                    }

                    StudioSectionCard(
                        title: "Resolution & Duration",
                        trailingBadge: String(format: "%dx%d · %d frames (%.1fs @ %dfps)", alignedDims.width, alignedDims.height, alignedFrames, durationSeconds, effectiveFPS)
                    ) {
                        Picker("Resolution", selection: $s.vidAspectPreset) {
                            ForEach(VideoAspectPreset.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        if s.vidAspectPreset == .custom {
                            HStack {
                                Text("W")
                                TextField("768", value: $s.vidCustomWidth, format: .number).textFieldStyle(.roundedBorder)
                                Text("H")
                                TextField("512", value: $s.vidCustomHeight, format: .number).textFieldStyle(.roundedBorder)
                            }
                        }

                        HStack {
                            Text("Frames: \(alignedFrames)")
                                .font(.callout.monospacedDigit())
                                .frame(width: 96, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.vidNumFrames) },
                                set: { s.vidNumFrames = Int($0.rounded()) }
                            ), in: 25...161, step: 8)
                        }

                        HStack {
                            if s.vidModel.family == .ltx2 {
                                Picker("FPS", selection: $s.vidFPS) {
                                    Text("16 fps").tag(16)
                                    Text("24 fps").tag(24)
                                    Text("30 fps").tag(30)
                                }
                                .frame(width: 118)
                            }
                            Spacer()
                            Text("Seed")
                            TextField("Random", text: $s.vidSeedText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 95)
                                .onChange(of: s.vidSeedText) { _, val in
                                    let filtered = val.filter(\.isNumber)
                                    if filtered != val { s.vidSeedText = filtered }
                                }
                            Button {
                                s.vidSeedText = String(Int.random(in: 1000...999_999))
                            } label: {
                                Image(systemName: "dice")
                            }
                        }

                        if s.vidModel != .ltx2Distilled {
                            HStack {
                                Text("Steps: \(s.vidSteps)")
                                    .font(.callout.monospacedDigit())
                                    .frame(width: 82, alignment: .leading)
                                Slider(value: Binding(
                                    get: { Double(s.vidSteps) },
                                    set: { s.vidSteps = Int($0.rounded()) }
                                ), in: 8...60, step: 2)
                            }
                            HStack {
                                Text(String(format: "CFG: %.1f", s.vidCFGScale))
                                    .font(.callout.monospacedDigit())
                                    .frame(width: 82, alignment: .leading)
                                Slider(value: $s.vidCFGScale, in: 1.0...10.0, step: 0.5)
                            }
                        }
                    }

                    StudioSectionCard(
                        title: s.vidModel.requiresStartImage ? "Start Frame (Required for A14B I2V)" : "Image-to-Video Conditioning (Optional)"
                    ) {
                        if let startImg = s.vidStartImage {
                            ConditioningImageRow(
                                labelPrefix: "Start: ",
                                url: startImg,
                                strength: s.vidModel.family == .ltx2 ? $s.vidStartStrength : nil,
                                range: 0.2...1.0
                            ) {
                                s.vidStartImage = nil
                            }
                        } else {
                            ImageFileDropZone(
                                title: "Drop Start Frame Image",
                                subtitle: "Animate any photo or FLUX 3 still into motion video",
                                allowMultiple: false
                            ) { urls in
                                s.vidStartImage = urls.first
                            }
                        }

                        if s.vidModel.supportsEndImage {
                            Divider()
                            if let endImg = s.vidEndImage {
                                ConditioningImageRow(
                                    labelPrefix: "End: ",
                                    url: endImg,
                                    strength: $s.vidEndStrength,
                                    range: 0.2...1.0
                                ) {
                                    s.vidEndImage = nil
                                }
                            } else {
                                Button("Add Optional End Frame (Morph Transition)…") {
                                    let panel = NSOpenPanel()
                                    panel.allowedContentTypes = [.image]
                                    if panel.runModal() == .OK { s.vidEndImage = panel.url }
                                }
                                .controlSize(.small)
                            }
                        }
                    }

                    DisclosureGroup("Advanced (Memory Tiling, LoRA & Repo Override)", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            Picker("VAE Memory Tiling", selection: $s.vidTiling) {
                                ForEach(VideoTilingMode.allCases) { t in Text(t.displayName).tag(t) }
                            }
                            if s.vidModel.family == .wan2 {
                                Stepper("Trim First Chunks: \(s.vidTrimFirstFrames)", value: $s.vidTrimFirstFrames, in: 0...2)
                                    .font(.caption)
                            }
                            HStack {
                                TextField("Optional LoRA .safetensors path", text: $s.vidLoraPath)
                                    .textFieldStyle(.roundedBorder)
                                Button("Browse…") {
                                    let panel = NSOpenPanel()
                                    panel.allowedContentTypes = [.data]
                                    if panel.runModal() == .OK, let u = panel.url { s.vidLoraPath = u.path }
                                }
                            }
                            if !s.vidLoraPath.isEmpty {
                                HStack {
                                    Text(String(format: "LoRA Strength: %.2f", s.vidLoraStrength)).font(.caption.monospacedDigit())
                                    Slider(value: $s.vidLoraStrength, in: 0.1...1.5, step: 0.05)
                                }
                            }
                            TextField("Custom HF Repo or Local Model Dir (Optional)", text: $s.vidCustomRepo)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                            HStack {
                                Text("Save to: \(s.videoDirectory.lastPathComponent)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Change Folder…") {
                                    if let dir = chooseDirectoryPanel(title: "Choose Videos Folder", current: s.videoDirectory) {
                                        s.videoDirectory = dir
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))

                    if s.vidModel.requiresStartImage && s.vidStartImage == nil {
                        Label("\(s.vidModel.shortName) requires a Start Frame image above.", systemImage: "photo.badge.plus")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Button {
                        state.enqueueVideo()
                    } label: {
                        Label(
                            "Generate Video (\(s.vidModel.shortName)\(s.vidModel.supportsAudio && s.vidEnableAudio ? " + Audio" : ""))",
                            systemImage: "play.rectangle.fill"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(
                        s.vidPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        !s.videoEngineLocation.isReady ||
                        (s.vidModel.requiresStartImage && s.vidStartImage == nil)
                    )
                }
                .padding(18)
            }
            .frame(minWidth: 400, idealWidth: 440, maxWidth: 500)

            // Right: Native AVKit Video Player Canvas
            VStack(spacing: 12) {
                ActiveJobProgressBar()

                if let videoURL = state.latestVideoURL {
                    InspectorVideoPlayer(url: videoURL, autoplay: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    HStack(spacing: 8) {
                        Text(videoURL.lastPathComponent)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Extract Still Frame") {
                            state.extractFrameFromVideo(videoURL)
                        }
                        Button("Open in QuickTime") {
                            NSWorkspace.shared.open(videoURL)
                        }
                        Button("Reveal in Finder") {
                            state.revealInFinder(videoURL)
                        }
                    }
                    .controlSize(.small)
                } else {
                    VStack(spacing: 16) {
                        ContentUnavailableView(
                            "Local Apple Silicon Video Studio",
                            systemImage: "film.stack",
                            description: Text("Generate synchronized Audio + Video with LTX-2 or cinematic 720p motion with Wan 2.2 — directly on \(state.hardware.summaryLabel). Click Animate on any generated image to bring it to life.")
                        )

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
                            ForEach(VideoStarterRecipe.curated) { recipe in
                                StarterRecipeCard(
                                    category: recipe.category,
                                    modelLabel: recipe.model.shortName,
                                    title: recipe.title,
                                    prompt: recipe.prompt
                                ) {
                                    state.applyVideoStarterRecipe(recipe)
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
    }
}
