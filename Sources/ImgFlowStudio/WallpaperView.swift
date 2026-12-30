import SwiftUI
import ImgFlowCore

struct WallpaperView: View {
    @Environment(AppState.self) private var state

    private var editableModels: [GenerationModel] {
        GenerationModel.allCases.filter(\.supportsEdit)
    }

    var body: some View {
        @Bindable var s = state
        let modelBinding = Binding<GenerationModel>(
            get: { s.wpModel },
            set: { newM in
                s.wpModel = newM
                s.wpSteps = newM.defaultSteps
            }
        )

        HSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("24-Hour Dynamic Wallpaper Studio")
                        .font(.title2.bold())

                    StudioSectionCard(title: "Scene Identity") {
                        TextField("Scene Name (e.g. 191 Alpine Starlight Peak)", text: $s.wpSceneName)
                            .textFieldStyle(.roundedBorder)

                        Text("Core Scene Description (without time-of-day words)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $s.wpBaseDescription)
                            .font(.body)
                            .frame(minHeight: 82, maxHeight: 132)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))

                        Picker("Lighting Style Template", selection: $s.wpStyleTemplate) {
                            ForEach(WallpaperStyleTemplate.allCases) { t in
                                Text(t.rawValue).tag(t)
                            }
                        }
                        .onChange(of: s.wpStyleTemplate) { _, tpl in
                            s.wpDawnMood = tpl.defaultDawn
                            s.wpSunsetMood = tpl.defaultSunset
                            s.wpNightMood = tpl.defaultNight
                        }
                    }

                    StudioSectionCard(title: "Display & Cycle") {
                        HStack {
                            Text("Target")
                            TextField("5120", value: $s.wpTargetWidth, format: .number).textFieldStyle(.roundedBorder).frame(width: 75)
                            Text("×")
                            TextField("1440", value: $s.wpTargetHeight, format: .number).textFieldStyle(.roundedBorder).frame(width: 75)
                            Button("Detect Display") {
                                let d = DisplayResolutionHelper.mainDisplayPixelSize()
                                s.wpTargetWidth = d.width
                                s.wpTargetHeight = d.height
                            }
                            .controlSize(.small)
                        }

                        Picker("Schedule", selection: $s.wpPhaseCount) {
                            ForEach(WallpaperPhaseCount.allCases) { c in Text(c.displayName).tag(c) }
                        }

                        Picker("Model", selection: modelBinding) {
                            ForEach(editableModels) { m in Text(m.displayName).tag(m) }
                        }

                        HStack {
                            Picker("Quant", selection: $s.wpQuantize) {
                                ForEach(QuantizationLevel.allCases) { q in Text(q.shortLabel).tag(q) }
                            }
                            Text("Steps: \(s.wpSteps)").monospacedDigit()
                            Stepper("", value: $s.wpSteps, in: 4...32).labelsHidden()
                        }

                        HStack {
                            Text("Seed")
                            TextField("Random", text: $s.wpSeedText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                                .onChange(of: s.wpSeedText) { _, val in
                                    let filtered = val.filter(\.isNumber)
                                    if filtered != val { s.wpSeedText = filtered }
                                }
                            Spacer()
                            if s.wpUseSeedVR2 {
                                Picker("Upscaler", selection: $s.wpUpscalerModel) {
                                    ForEach(UpscalerModel.allCases) { u in
                                        Text(u == .seedvr2_7b ? "SeedVR2-7B" : "SeedVR2-3B").tag(u)
                                    }
                                }
                                .frame(width: 170)
                            }
                        }

                        Toggle("Diffusion-Upscale Every Frame with SeedVR2", isOn: $s.wpUseSeedVR2)
                        Toggle("Auto-Sync to System Settings → Your Photos", isOn: $s.wpSyncSystemSettings)
                        Toggle("Apply to Desktop Immediately on Finish", isOn: $s.wpApplyImmediately)
                    }

                    DisclosureGroup("Customize Dawn / Sunset / Night Lighting") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Dawn").font(.caption.bold())
                            TextField("Dawn lighting", text: $s.wpDawnMood, axis: .vertical).textFieldStyle(.roundedBorder)
                            Text("Sunset").font(.caption.bold())
                            TextField("Sunset lighting", text: $s.wpSunsetMood, axis: .vertical).textFieldStyle(.roundedBorder)
                            Text("Night").font(.caption.bold())
                            TextField("Night lighting", text: $s.wpNightMood, axis: .vertical).textFieldStyle(.roundedBorder)
                        }
                        .padding(.top, 6)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))

                    EngineSetupWarningBanner()

                    Button {
                        state.enqueueWallpaper()
                    } label: {
                        Label("Build Native 24H Dynamic Wallpaper", systemImage: "sun.and.horizon.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(
                        s.wpSceneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        s.wpBaseDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        !s.engineLocation.isReady
                    )

                    Button("Sync Existing Folder to System Settings…") {
                        state.syncSystemWallpapers(reopen: true)
                    }
                    .controlSize(.small)
                }
                .padding(18)
            }
            .frame(minWidth: 400, idealWidth: 440, maxWidth: 500)

            VStack(spacing: 14) {
                ActiveJobProgressBar()

                if let heic = state.latestWallpaperHEIC {
                    Text(heic.lastPathComponent)
                        .font(.headline)

                    DynamicWallpaperPlayer(url: heic, height: 280)

                    HStack {
                        Button("Set as Desktop Wallpaper") { state.applyDesktop(heic) }
                            .buttonStyle(.borderedProminent)
                        Button("Zoom Stills") {
                            state.openLightbox(urls: state.latestWallpaperStills.isEmpty ? [heic] : state.latestWallpaperStills)
                        }
                        Button("Reveal in Finder") { state.revealInFinder(heic) }
                    }

                    if !state.latestWallpaperStills.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(Array(state.latestWallpaperStills.enumerated()), id: \.offset) { idx, url in
                                    VStack(alignment: .leading, spacing: 4) {
                                        AsyncDiskImage(url: url, contentMode: .fill, maxPixelSize: 380)
                                            .frame(width: 190, height: 84)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                            .onTapGesture {
                                                state.openLightbox(urls: state.latestWallpaperStills, startAt: idx)
                                            }
                                        Text(url.deletingPathExtension().lastPathComponent)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                    Spacer()
                } else {
                    ContentUnavailableView(
                        "Native macOS 24-Hour Dynamic Wallpapers",
                        systemImage: "sun.and.horizon",
                        description: Text("Generates pixel-aligned Dawn, Day, Sunset, and Night frames, diffusion-upscales to \(s.wpTargetWidth)×\(s.wpTargetHeight), and packs a native macOS Dynamic HEIC wallpaper that shifts automatically all day with zero background app.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}
