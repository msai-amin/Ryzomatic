import SwiftUI
import AVFoundation
import PDFKit

@main struct VisualizationCheck {
    @MainActor static func checkBook(_ engine: VisualEngine) async throws {
        let root = Offline.root.resolvingSymlinksInPath()
        guard Offline.available, engine.manim?.resolvingSymlinksInPath() == root.appendingPathComponent("Manim/bin/python")
        else { throw LocalError("Expected the packaged Manim interpreter.") }
        let volume = root.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let output = try VisualOutput()
        let library = Library(root: output.directory)
        let book = Book(name: "Visualization Examples.txt", ext: "txt")
        try FileManager.default.copyItem(at: volume.appendingPathComponent(book.name), to: library.file(book))
        let pdf = try library.read(book)
        guard let page = pdf.page(at: 0), let text = page.string else { throw LocalError("Missing sample text") }
        let found = try await engine.scan(text)
        guard found.count == 4, let selected = pdf.findString("sin(x)", withOptions: []).first?.string,
              try await engine.scan(selected) == ["sin(x)"] else { throw LocalError("Page/selection: \(found)") }
        let terms = TermChart("The wave wave tangent wave").terms
        guard terms.count == 2, terms.first?.0 == "wave", terms.first?.1 == 3 else { throw LocalError("Word counts") }
        let image = NSImage(size: NSSize(width: 760, height: 240), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            ("y = sin(x)" as NSString).draw(at: NSPoint(x: 130, y: 70),
                withAttributes: [.font:NSFont.systemFont(ofSize: 86), .foregroundColor:NSColor.black])
            return true
        }
        guard let scanned = PDFPage(image: image) else { throw LocalError("Scanned page fixture") }
        let document = PDFDocument()
        document.insert(scanned, at: 0)
        let ocr = try withExtendedLifetime(document) { try Research.recognize(scanned) }
        guard let formula = try await engine.scan(ocr).first else { throw LocalError("OCR: \(ocr)") }
        let sine = try await engine.sample(PlotInput(formula: formula, low: 0, high: .pi))
        guard abs((sine.values[sine.last/2] ?? 0)-1) < 1e-6 else { throw LocalError("OCR formula mismatch") }
        print("PASS bundled interpreter, sample page, PDF selection, Terms and Vision OCR: \(formula)")
    }

    static func checkMovie(_ engine: VisualEngine, _ input: PlotInput) async throws {
        let output = try await engine.render(input)
        let asset = AVURLAsset(url:output.movie)
        let seconds = try await asset.load(.duration).seconds
        let tracks = try await asset.loadTracks(withMediaType:.video)
        guard seconds > 6, tracks.count == 1, try await asset.load(.isPlayable),
              try await tracks[0].load(.naturalSize) == CGSize(width:1280, height:720),
              try await asset.loadTracks(withMediaType:.audio).isEmpty else {
            throw LocalError("Invalid Manim movie.")
        }
        let frames = AVAssetImageGenerator(asset:asset)
        let first = try await frames.image(at:CMTime(seconds:1, preferredTimescale:600)).image
        let last = try await frames.image(at:CMTime(seconds:6, preferredTimescale:600)).image
        guard let a = first.dataProvider?.data, let b = last.dataProvider?.data, !CFEqual(a,b)
        else { throw LocalError("Static video.") }
        let path = ".build/Manim-\(input.mode.capitalized).mp4"
        try Data(contentsOf:output.movie).write(to: URL(fileURLWithPath:path), options:.atomic)
        print("PASS Manim \(input.mode): playable 720p, changing frames, silent export, \(seconds)s")
    }

    @MainActor static func main() async throws {
        let engine = VisualEngine()
        let source = VisualSource(title: "Calculus", location: "Selection",
                                 text: "Several functions:\nf(x) = x³ − 6x\nNext: $y = sin(x)$")
        let formulas = try await engine.scan(source.text)
        guard formulas == ["f(x) = x³ − 6x", "y = sin(x)"] else { throw LocalError("Extraction: \(formulas)") }
        let input = PlotInput(formula: formulas[0], low: -3, high: 3, mode: "tangent")
        let data = try await engine.sample(input)
        let middle = data.last/2
        guard data.values[middle] == 0, abs((data.slopes[middle] ?? 0)+6) < 0.0001,
              abs(data.area[data.last] ?? 1) < 0.0001 else { throw LocalError("Plot geometry") }
        print("PASS selected formulas, slope and signed area")
        let bundled = CommandLine.arguments.contains("--offline")
        if bundled {
            _ = NSApplication.shared
            try await checkBook(engine)
        }
        if CommandLine.arguments.contains("--ui") {
            _ = NSApplication.shared
            let window = NSWindow(contentRect: NSRect(x:0,y:0,width:788,height:552),
                                  styleMask:[.borderless], backing:.buffered, defer:false)
            let host = NSHostingView(rootView: VisualizeView(source:source))
            window.contentView = host
            window.orderFront(nil)
            defer { window.orderOut(nil) }
            try await Task.sleep(for:.seconds(1.5))
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds) else { throw LocalError("No preview") }
            host.cacheDisplay(in:host.bounds, to:rep)
            try rep.representation(using:.png, properties:[:])?.write(to:URL(fileURLWithPath:".build/visual-check.png"))
            print("PASS captured native preview")
        }
        if CommandLine.arguments.contains("--movie") {
            let job = Task { try await engine.render(input) }
            try await Task.sleep(for:.milliseconds(250))
            job.cancel()
            do {
                _ = try await job.value
                throw LocalError("Cancelled movie returned a file.")
            } catch is CancellationError { print("PASS cancellation") }
            try await checkMovie(engine, input)
            if bundled {
                try await checkMovie(engine, PlotInput(formula:"1/x", low:-2, high:2, mode:"curve"))
                try await checkMovie(engine, PlotInput(formula:"sin(x)", low:-4, high:4, mode:"area"))
            }
        }
    }
}
