import SwiftUI
import AVFoundation

@main struct VisualizationCheck {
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
            let output = try await engine.render(input)
            let asset = AVURLAsset(url:output.movie)
            let seconds = try await asset.load(.duration).seconds
            let tracks = try await asset.loadTracks(withMediaType:.video)
            guard seconds > 6, tracks.count == 1, try await asset.load(.isPlayable) else {
                throw LocalError("Invalid Manim movie.")
            }
            try Data(contentsOf:output.movie).write(to: URL(fileURLWithPath:".build/Manim-Tangent.mp4"), options:.atomic)
            print("PASS Manim video playable, \(seconds)s")
        }
    }
}
