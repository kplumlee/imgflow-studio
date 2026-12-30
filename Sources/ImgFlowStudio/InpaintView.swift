import SwiftUI
import AppKit
import ImgFlowCore

struct InpaintView: View {
    @Environment(AppState.self) private var state
    @State private var brushNormalizedRadius: CGFloat = 0.045
    @State private var isEraser: Bool = false
    @State private var showComparison: Bool = true

    var body: some View {
        @Bindable var s = state
        let modelBinding = Binding<InpaintModel>(
            get: { s.inpaintModel },
            set: { newM in
                s.inpaintModel = newM
                s.inpaintSteps = newM.defaultSteps
                s.inpaintGuidance = newM.defaultGuidance
            }
        )

        HSplitView {
            // Left: Inpaint Controls
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Brush Inpainting Studio")
                        .font(.title2.bold())

                    StudioSectionCard(title: "Source Image") {
                        if let src = s.inpaintSourceURL {
                            ConditioningImageRow(labelPrefix: "", url: src) {
                                s.inpaintSourceURL = nil
                                s.inpaintStrokes = []
                                s.inpaintRedoStrokes = []
                                s.latestInpaintedURL = nil
                            }
                        } else {
                            ImageFileDropZone(
                                title: "Drop Image to Inpaint or Replace Area",
                                subtitle: "Paint over any region to remove objects, swap outfits, or replace backgrounds seamlessly",
                                allowMultiple: false
                            ) { urls in
                                if let first = urls.first {
                                    s.inpaintSourceURL = first
                                    s.inpaintStrokes = []
                                    s.inpaintRedoStrokes = []
                                    s.latestInpaintedURL = nil
                                }
                            }
                        }
                    }

                    StudioSectionCard(title: "Mask Brush Tools") {
                        HStack(spacing: 8) {
                            Picker("Tool", selection: $isEraser) {
                                Label("Brush", systemImage: "paintbrush.pointed.fill").tag(false)
                                Label("Eraser", systemImage: "eraser.fill").tag(true)
                            }
                            .pickerStyle(.segmented)
                        }

                        HStack {
                            Text("Brush Size")
                                .font(.caption)
                                .frame(width: 74, alignment: .leading)
                            Slider(value: $brushNormalizedRadius, in: 0.01...0.14)
                        }

                        HStack(spacing: 8) {
                            Button {
                                guard let last = s.inpaintStrokes.popLast() else { return }
                                s.inpaintRedoStrokes.append(last)
                            } label: {
                                Label("Undo", systemImage: "arrow.uturn.backward")
                            }
                            .disabled(s.inpaintStrokes.isEmpty)

                            Button {
                                guard let redo = s.inpaintRedoStrokes.popLast() else { return }
                                s.inpaintStrokes.append(redo)
                            } label: {
                                Label("Redo", systemImage: "arrow.uturn.forward")
                            }
                            .disabled(s.inpaintRedoStrokes.isEmpty)

                            Spacer()

                            Button("Clear Mask") {
                                s.inpaintStrokes.removeAll()
                                s.inpaintRedoStrokes.removeAll()
                            }
                            .disabled(s.inpaintStrokes.isEmpty)
                        }
                        .controlSize(.small)

                        Toggle("Invert Mask (replace everything outside brushed area)", isOn: $s.inpaintInvertMask)
                            .font(.caption)
                    }

                    StudioSectionCard(title: "What Should Fill the Brushed Area?") {
                        TextEditor(text: $s.inpaintPrompt)
                            .font(.body)
                            .frame(minHeight: 84, maxHeight: 135)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        Text("Tip: Paint slightly outside the object edges for cleaner seamless blending.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    StudioSectionCard(
                        title: "Inpaint Model & Settings",
                        trailingBadge: state.isInpaintModelInstalled(s.inpaintModel) ? "Cached Locally" : "Downloads on First Run"
                    ) {
                        Picker("Model", selection: modelBinding) {
                            ForEach(InpaintModel.allCases) { m in
                                Text("\(m.displayName)\(state.isInpaintModelInstalled(m) ? " ✓" : "")").tag(m)
                            }
                        }

                        Text(s.inpaintModel.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Picker("Quantization", selection: $s.inpaintQuantize) {
                            ForEach(QuantizationLevel.allCases) { q in Text(q.displayName).tag(q) }
                        }

                        HStack {
                            Text("Steps: \(s.inpaintSteps)")
                                .font(.callout.monospacedDigit())
                                .frame(width: 82, alignment: .leading)
                            Slider(value: Binding(
                                get: { Double(s.inpaintSteps) },
                                set: { s.inpaintSteps = Int($0.rounded()) }
                            ), in: 4...35, step: 1)
                        }

                        HStack {
                            Text(String(format: "Guidance: %.1f", s.inpaintGuidance))
                                .font(.callout.monospacedDigit())
                                .frame(width: 98, alignment: .leading)
                            Slider(value: $s.inpaintGuidance, in: 1.0...35.0, step: 0.5)
                        }

                        HStack {
                            Text("Seed")
                            TextField("Random", text: $s.inpaintSeedText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                                .onChange(of: s.inpaintSeedText) { _, val in
                                    let filtered = val.filter(\.isNumber)
                                    if filtered != val { s.inpaintSeedText = filtered }
                                }
                            Picker("Format", selection: $s.inpaintFormat) {
                                ForEach(OutputImageFormat.allCases) { f in Text(f.displayName).tag(f) }
                            }
                        }

                        Toggle("Polish Result with SeedVR2 Upscaler", isOn: $s.inpaintUseSeedVR2)
                    }

                    EngineSetupWarningBanner()

                    Button {
                        showComparison = true
                        state.enqueueInpaint()
                    } label: {
                        Label("Inpaint Masked Region (\(s.inpaintModel.shortName))", systemImage: "paintbrush.pointed.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(
                        s.inpaintSourceURL == nil ||
                        s.inpaintPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        (s.inpaintStrokes.isEmpty && !s.inpaintInvertMask) ||
                        !s.engineLocation.isReady
                    )
                }
                .padding(18)
            }
            .frame(minWidth: 395, idealWidth: 435, maxWidth: 495)

            // Right: Interactive Paint Canvas OR Before/After Result
            VStack(spacing: 12) {
                ActiveJobProgressBar()

                if let src = state.inpaintSourceURL, let after = state.latestInpaintedURL, showComparison {
                    HStack {
                        MetricPill(text: "Inpaint Result", tint: .green)
                        Spacer()
                        Button("Paint Again on Source") { showComparison = false }
                            .controlSize(.small)
                        Button("Use Result as New Source") {
                            state.inpaintSourceURL = after
                            state.inpaintStrokes = []
                            state.inpaintRedoStrokes = []
                            state.latestInpaintedURL = nil
                        }
                        .controlSize(.small)
                    }

                    BeforeAfterSlider(beforeURL: src, afterURL: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 8) {
                        Text(after.lastPathComponent).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Button("Zoom") { state.openLightbox(urls: [after, src], startAt: 0) }
                        Button("Adjust") { state.adjustSheetURL = after }
                        Button("Export…") { state.exportSheetURL = after }
                        Menu("More") {
                            Button("Animate in Video Studio") { state.sendToVideo(after) }
                            Button("Send to Upscale") { state.sendToUpscale(after) }
                            Button("Remove Background (Apple Vision)") { state.removeBackground(from: after) }
                            Divider()
                            Button("Copy Image") { state.copyImageToClipboard(after) }
                            Button("Reveal in Finder") { state.revealInFinder(after) }
                        }
                        .frame(width: 72)
                    }
                    .controlSize(.small)
                } else if let src = state.inpaintSourceURL {
                    HStack {
                        Label(
                            s.inpaintInvertMask ? "Inverted Mask Active — Brush marks areas to KEEP" : "Paint over the region you want to replace",
                            systemImage: isEraser ? "eraser.fill" : "paintbrush.pointed.fill"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        Spacer()
                        if state.latestInpaintedURL != nil {
                            Button("View Last Result") { showComparison = true }
                                .controlSize(.small)
                        }
                    }

                    InteractiveMaskCanvas(
                        imageURL: src,
                        strokes: $s.inpaintStrokes,
                        redoStrokes: $s.inpaintRedoStrokes,
                        brushNormalizedRadius: brushNormalizedRadius,
                        isEraser: isEraser,
                        invertMask: s.inpaintInvertMask
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    ContentUnavailableView(
                        "Interactive Brush Inpainting",
                        systemImage: "paintbrush.pointed",
                        description: Text("Drop any image on the left — or click Inpaint from Generate or Gallery — then paint over any object or area to seamlessly regenerate it locally with FIBO 2 or FLUX.1 Fill.")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(18)
        }
    }
}

/// Interactive SwiftUI mask-painting canvas aligned 1:1 to the displayed aspect-fit image rectangle.
private struct InteractiveMaskCanvas: View {
    let imageURL: URL
    @Binding var strokes: [MaskBrushStroke]
    @Binding var redoStrokes: [MaskBrushStroke]
    let brushNormalizedRadius: CGFloat
    let isEraser: Bool
    let invertMask: Bool

    @State private var baseImage: NSImage? = nil
    @State private var activeStroke: MaskBrushStroke? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.28)
                if let baseImage {
                    let imgRect = fittedRect(imageSize: baseImage.size, container: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: baseImage)
                            .resizable()
                            .frame(width: imgRect.width, height: imgRect.height)
                            .position(x: imgRect.midX, y: imgRect.midY)

                        Canvas { ctx, _ in
                            let all = strokes + (activeStroke.map { [$0] } ?? [])
                            let minDim = min(imgRect.width, imgRect.height)

                            ctx.drawLayer { layer in
                                if invertMask {
                                    layer.fill(Path(imgRect), with: .color(.red.opacity(0.42)))
                                }
                                for st in all where !st.points.isEmpty {
                                    let radius = max(3, st.normalizedRadius * minDim)
                                    let pts = st.points.map {
                                        CGPoint(x: imgRect.minX + $0.x * imgRect.width, y: imgRect.minY + $0.y * imgRect.height)
                                    }
                                    var path = Path()
                                    if pts.count == 1 {
                                        path.addEllipse(in: CGRect(x: pts[0].x - radius, y: pts[0].y - radius, width: radius * 2, height: radius * 2))
                                    } else {
                                        path.move(to: pts[0])
                                        for p in pts.dropFirst() { path.addLine(to: p) }
                                    }
                                    let clearsRed = invertMask ? !st.isEraser : st.isEraser
                                    if clearsRed {
                                        layer.blendMode = .clear
                                        if pts.count == 1 {
                                            layer.fill(path, with: .color(.black))
                                        } else {
                                            layer.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: radius * 2, lineCap: .round, lineJoin: .round))
                                        }
                                    } else {
                                        layer.blendMode = .normal
                                        let paintColor = Color.red.opacity(0.48)
                                        if pts.count == 1 {
                                            layer.fill(path, with: .color(paintColor))
                                        } else {
                                            layer.stroke(path, with: .color(paintColor), style: StrokeStyle(lineWidth: radius * 2, lineCap: .round, lineJoin: .round))
                                        }
                                    }
                                }
                            }
                        }
                        .allowsHitTesting(false)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                guard imgRect.width > 1, imgRect.height > 1 else { return }
                                let nx = min(1.0, max(0.0, (val.location.x - imgRect.minX) / imgRect.width))
                                let ny = min(1.0, max(0.0, (val.location.y - imgRect.minY) / imgRect.height))
                                let pt = CGPoint(x: nx, y: ny)
                                if activeStroke == nil {
                                    activeStroke = MaskBrushStroke(points: [pt], normalizedRadius: brushNormalizedRadius, isEraser: isEraser)
                                } else {
                                    activeStroke?.points.append(pt)
                                }
                            }
                            .onEnded { _ in
                                if let finished = activeStroke {
                                    strokes.append(finished)
                                    redoStrokes.removeAll()
                                    activeStroke = nil
                                }
                            }
                    )
                } else {
                    ProgressView()
                }
            }
        }
        .task(id: imageURL) {
            let u = imageURL
            let loaded: NSImage? = await Task.detached(priority: .userInitiated) {
                guard let cg = ImageProcessor().loadThumbnailCGImage(from: u, maxPixelSize: 2048) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }.value
            guard !Task.isCancelled else { return }
            baseImage = loaded
        }
    }

    private func fittedRect(imageSize: CGSize, container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, container.width > 0, container.height > 0 else {
            return .zero
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }
}
