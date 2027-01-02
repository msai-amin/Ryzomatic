import SwiftUI
import AVKit
import UniformTypeIdentifiers

private struct PlotCanvas: View {
    let data: FormulaPlot
    let mode: VisualMode
    @Binding var position: Double
    @Binding var playing: Bool

    private var index: Int { Int((position * Double(data.last)).rounded()) }
    private let mint = Color(red:0.33, green:0.88, blue:0.73)
    private let amber = Color(red:1, green:0.71, blue:0.36)
    private let ink = Color(red:0.067, green:0.106, blue:0.133)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("f(x) = " + data.expression).font(.system(.title3, design:.monospaced))
                    .lineLimit(1).truncationMode(.middle).help(data.expression)
                Spacer()
                Text(mode.label).foregroundStyle(amber)
            }.padding(.horizontal, 22).padding(.top, 16)
            GeometryReader { geo in
                let rect = CGRect(x: 80, y: 18, width: max(1, geo.size.width-120), height: max(1, geo.size.height-49))
                Canvas { context, _ in draw(in: &context, rect: rect) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                        playing = false
                        position = max(0, min(1, (event.location.x - rect.minX)/rect.width))
                    })
            }
            HStack(spacing: 18) {
                readout("x", data.x(index), .white)
                readout("f(x)", data.values[index], mint)
                if mode == .area { readout("Area ≈", data.area[index], amber) }
                if mode == .tangent { readout("Slope ≈", data.slopes[index], amber) }
            }.padding(.horizontal, 22).padding(.bottom, 16)
        }
        .foregroundStyle(.white)
        .background(ink, in: RoundedRectangle(cornerRadius: 8))
    }

    private func readout(_ name: String, _ value: Double?, _ color: Color) -> some View {
        HStack {
            Text(name).foregroundStyle(.white.opacity(0.72))
            Text(FormulaPlot.number(value)).foregroundStyle(color)
        }.font(.system(.body, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func draw(in context: inout GraphicsContext, rect: CGRect) {
        let sx = rect.width / (data.high-data.low)
        let sy = rect.height / (data.top-data.bottom)
        let zero = rect.maxY + data.bottom*sy
        func point(_ i: Int, _ value: Double) -> CGPoint {
            CGPoint(x: rect.minX + rect.width*Double(i)/Double(data.last), y: zero-sy*value)
        }
        func tick(_ value: Double) -> Text {
            Text(FormulaPlot.number(value)).font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.74))
        }
        var grid = Path()
        for i in 0...6 {
            let t = Double(i)/6, x = rect.minX+t*rect.width
            grid.move(to: .init(x:x,y:rect.minY))
            grid.addLine(to: .init(x:x,y:rect.maxY))
            context.draw(tick(data.low + t*(data.high-data.low)), at: .init(x:x, y:rect.maxY+16))
        }
        for i in 0...4 {
            let t = Double(i)/4, y = rect.maxY-t*rect.height
            grid.move(to: .init(x:rect.minX,y:y))
            grid.addLine(to: .init(x:rect.maxX,y:y))
            context.draw(tick(data.bottom + t*(data.top-data.bottom)), at: .init(x:rect.minX-9, y:y), anchor:.trailing)
        }
        context.stroke(grid, with:.color(.white.opacity(0.11)), lineWidth:1)
        context.clip(to: Path(rect.insetBy(dx:-6,dy:-6)))
        var axes = Path()
        axes.move(to: .init(x:rect.minX,y:zero))
        axes.addLine(to: .init(x:rect.maxX,y:zero))
        if data.low <= 0 && data.high >= 0 {
            let x = rect.minX-data.low*sx
            axes.move(to: .init(x:x,y:rect.minY))
            axes.addLine(to: .init(x:x,y:rect.maxY))
        }
        context.stroke(axes, with:.color(.white.opacity(0.34)), lineWidth:1)
        var whole = Path(), traced = Path()
        var start = true
        for (i, value) in data.values.enumerated() {
            guard let value else { start = true; continue }
            let p = point(i,value)
            if start { whole.move(to:p) } else { whole.addLine(to:p) }
            if i <= index {
                if start { traced.move(to:p) } else { traced.addLine(to:p) }
            }
            start = false
        }
        if mode == .area, data.area[index] != nil {
            var fill = traced
            fill.addLine(to:point(index,0))
            fill.addLine(to:point(0,0))
            fill.closeSubpath()
            context.fill(fill, with:.color(amber.opacity(0.28)))
        }
        context.stroke(whole, with:.color(mint.opacity(0.42)), lineWidth:2)
        context.stroke(traced, with:.color(mint), lineWidth:3)
        guard let value = data.values[index] else { return }
        let p = point(index,value)
        var marker = Path()
        marker.move(to:point(index,0))
        marker.addLine(to:p)
        context.stroke(marker, with:.color(.white.opacity(0.7)), style:StrokeStyle(lineWidth:1, dash:[4,3]))
        if mode == .tangent, let slope = data.slopes[index] {
            var tangent = Path()
            let gradient = slope*sy/sx
            let dx = min(rect.width, 2*rect.height/max(abs(gradient),0.001))
            tangent.move(to: .init(x:p.x-dx,y:p.y+gradient*dx))
            tangent.addLine(to: .init(x:p.x+dx,y:p.y-gradient*dx))
            context.stroke(tangent, with:.color(amber), lineWidth:2)
        }
        context.fill(Path(ellipseIn: .init(x:p.x-5, y:p.y-5, width:10, height:10)), with:.color(amber))
    }
}

struct TermChart: View {
    let terms: [(String, Int)]
    init(_ text: String) {
        let stop = Set("the and for that with this are was from not but all has have its can they their will you our which when were what into these those there than also such one about".split(separator:" ").map(String.init))
        var counts: [String:Int] = [:]
        let normalized = text.lowercased()
        normalized.enumerateSubstrings(in: normalized.startIndex..., options:.byWords) { token, _, _, _ in
            if let token, token.count >= 3, token.count < 40, token.contains(where: \.isLetter), !stop.contains(token) {
                counts[token, default:0] += 1
            }
        }
        terms = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(9).map { ($0.key, $0.value) }
    }
    var body: some View {
        if let first = terms.first {
            VStack(alignment:.leading, spacing:10) {
                Text("Most frequent words").font(.headline)
                ForEach(terms.indices, id:\.self) { i in
                    let term = terms[i]
                    HStack {
                        Text(term.0).lineLimit(1).frame(width:160, alignment:.trailing).help(term.0)
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius:3)
                                .fill(Color.accentColor.opacity(1-0.05*Double(i)))
                                .frame(width:geo.size.width*Double(term.1)/Double(first.1))
                        }.frame(height:16)
                        Text("\(term.1)").monospacedDigit().frame(width:52, alignment:.trailing)
                    }.accessibilityElement(children: .combine)
                }
            }.padding(24).frame(maxWidth:.infinity, maxHeight:.infinity)
        } else {
            ContentUnavailableView("No readable words", systemImage:"text.viewfinder",
                                   description:Text("Recognize a scanned page with OCR or enter a formula in Curve."))
        }
    }
}

@MainActor
struct VisualizeView: View {
    let source: VisualSource
    private let engine = VisualEngine()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var input = PlotInput()
    @State private var formulas: [String] = []
    @State private var pageFormulas: [String] = []
    @State private var mode: VisualMode = .curve
    @State private var plot: FormulaPlot?
    @State private var scanning = true
    @State private var position = 0.64
    @State private var playing = false
    @State private var error = ""
    @State private var renderTask: Task<Void, Never>?
    @State private var movie: VisualOutput?
    @State private var player: AVPlayer?
    @State private var exportError = ""
    private var busy: Bool { renderTask != nil }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(systemName:"function").font(.title2).foregroundStyle(.tint)
                Text("Visualize").font(.title2.bold())
                Divider().frame(height:18)
                Text(source.title).lineLimit(1).truncationMode(.middle)
                Text(source.location).foregroundStyle(.secondary).fixedSize()
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let player, let movie {
                VideoPlayer(player: player).aspectRatio(16/9, contentMode:.fit)
                HStack {
                    Button("Back to plot", systemImage:"chevron.left") { closeMovie() }
                    Spacer()
                    Button("Save MP4", systemImage:"square.and.arrow.down") { save(movie.movie) }
                        .buttonStyle(.borderedProminent)
                }
            } else if scanning {
                ProgressView("Reading formulas").frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                Picker("Visualization", selection: $mode) {
                    ForEach(VisualMode.allCases, id:\.self) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().disabled(busy)
                if mode == .terms {
                    TermChart(source.text)
                } else {
                    if !formulas.isEmpty || !pageFormulas.isEmpty {
                        matches.disabled(busy)
                    }
                    controls.disabled(busy)
                    if let plot {
                        PlotCanvas(data:plot, mode:mode, position:$position, playing:$playing)
                        playback
                    } else if !error.isEmpty || input.formula.isEmpty {
                        ContentUnavailableView(input.formula.isEmpty ? "No formula selected" : "Check the formula",
                                               systemImage:"function", description:Text(error.isEmpty
                                                   ? "No plottable function found. Choose a page formula or enter a function of x." : error))
                    } else {
                        ProgressView().frame(maxWidth:.infinity, maxHeight:.infinity)
                    }
                }
            }
            if !exportError.isEmpty { Text(exportError).foregroundStyle(.red).lineLimit(2) }
        }
        .padding(20).frame(width: 830, height: 586).background(.background)
        .task {
            do {
                formulas = try await engine.scan(source.text)
                if let first = formulas.first {
                    input.formula = first
                } else if source.pageText != nil && source.text.count <= 220 {
                    input.formula = source.text.split(whereSeparator:\.isNewline).joined(separator:" ")
                }
                if let page = source.pageText, page != source.text {
                    let all = try await engine.scan(page)
                    pageFormulas = all.filter { !formulas.contains($0) }
                }
            } catch { self.error = error.localizedDescription }
            scanning = false
        }
        .task(id: input) { await refresh() }
        .task(id: playing) {
            guard playing else { return }
            if position >= 1 { position = 0 }
            let start = ProcessInfo.processInfo.systemUptime
            let initial = position
            while !Task.isCancelled && position < 1 {
                do { try await Task.sleep(for:.milliseconds(32)) } catch { return }
                position = min(1, initial+(ProcessInfo.processInfo.systemUptime-start)/6)
            }
            if !Task.isCancelled { playing = false }
        }
        .onChange(of:mode) { playing = false; exportError = "" }
        .onDisappear { renderTask?.cancel(); closeMovie() }
    }

    private var matches: some View {
        ScrollView(.horizontal,showsIndicators:true) {
            HStack(spacing:8) {
                if !formulas.isEmpty {
                    Text(source.pageText == nil ? "Page" : "Selected").font(.caption.bold()).foregroundStyle(.secondary)
                    choices(formulas)
                }
                if !pageFormulas.isEmpty {
                    Divider()
                    Text("Page").font(.caption.bold()).foregroundStyle(.secondary)
                    choices(pageFormulas)
                }
            }.padding(.vertical,4)
        }.frame(height:40)
    }

    private func choices(_ items: [String]) -> some View {
        ForEach(items,id:\.self) { text in
            Button { input.formula = text } label: {
                HStack {
                    if input.formula == text { Image(systemName:"checkmark") }
                    Text(text).lineLimit(1).truncationMode(.middle).frame(maxWidth:280)
                }
            }.help(text).font(.system(.body,design:.monospaced))
        }
    }

    private var controls: some View {
        HStack(spacing:8) {
            Menu {
                if !formulas.isEmpty || !pageFormulas.isEmpty {
                    Section("From the book") {
                        ForEach(formulas + pageFormulas, id:\.self) { expression in
                            Button(String(expression.prefix(72))) { input.formula = expression }
                        }
                    }
                }
                Section("Examples") {
                    ForEach(["x² − 4", "sin(x)", "x³ − 6x", "exp(-x²)", "1/x"], id:\.self) { example in
                        Button(example) { input.formula = example }
                    }
                }
            } label: { Image(systemName:"list.bullet") }
                .frame(width:42).help("Page formulas and examples").accessibilityLabel("Page formulas and examples")
            TextField("f(x) = x² − 4", text:$input.formula).font(.system(.body,design:.monospaced))
                .accessibilityLabel("Formula")
            Text("x").foregroundStyle(.secondary)
            TextField("From", value:$input.low, format:.number).frame(width:68).accessibilityLabel("Minimum x")
            Text("to").foregroundStyle(.secondary)
            TextField("To", value:$input.high, format:.number).frame(width:68).accessibilityLabel("Maximum x")
            Button { input.low = -5; input.high = 5 } label: { Image(systemName:"arrow.counterclockwise") }
                .help("Reset x range").accessibilityLabel("Reset x range")
        }.textFieldStyle(.roundedBorder).controlSize(.large)
    }

    private var playback: some View {
        HStack {
            Button { playing.toggle() } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill").frame(width:16)
            }.help(playing ? "Pause" : "Play").accessibilityLabel(playing ? "Pause" : "Play")
            Slider(value:$position, in:0...1, onEditingChanged:{ if $0 { playing = false } })
                .accessibilityLabel("Position on curve")
            if busy {
                ProgressView().controlSize(.small)
                Text("Rendering with Manim").foregroundStyle(.secondary)
                Button("Cancel") { renderTask?.cancel() }
            } else if engine.canRender {
                Button("Render with Manim", systemImage:"film") { render() }.buttonStyle(.borderedProminent)
            } else {
                Text(Offline.available ? "Manim missing. Reinstall the offline app." : "Manim not installed")
                    .foregroundStyle(.secondary).help("Check the visualization runtime.")
            }
        }
    }

    private func refresh() async {
        playing = false
        plot = nil
        error = ""
        exportError = ""
        guard !input.formula.isEmpty else { return }
        guard input.formula.count <= 220 else { error = "Choose a shorter formula."; return }
        do {
            try await Task.sleep(for:.milliseconds(220))
            let result = try await engine.sample(input)
            try Task.checkCancellation()
            position = 0.64
            plot = result
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func render() {
        playing = false
        var request = input
        request.mode = mode.rawValue
        renderTask = Task {
            defer { renderTask = nil }
            do {
                let output = try await engine.render(request)
                try Task.checkCancellation()
                movie = output
                let video = AVPlayer(url:output.movie)
                player = video
                if !reduceMotion { video.play() }
            } catch { if !Task.isCancelled { exportError = error.localizedDescription } }
        }
    }

    private func closeMovie() {
        player?.pause()
        player = nil
        movie = nil
    }

    private func save(_ url: URL) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = "\(source.title) - \(mode.label).mp4"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try Data(contentsOf:url, options:.mappedIfSafe).write(to:destination, options:.atomic)
            exportError = ""
        } catch { exportError = error.localizedDescription }
    }
}
