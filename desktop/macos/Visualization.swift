import Foundation

struct VisualSource: Identifiable {
    let id = UUID()
    let title, location, text: String
    var pageText: String? = nil
}

enum VisualMode: String, CaseIterable {
    case curve, tangent, area, terms
    var label: String { self == .area ? "Signed area" : rawValue.capitalized }
}

struct PlotInput: Encodable, Equatable, Sendable {
    var formula = ""
    var low = -5.0
    var high = 5.0
    var mode = "curve"
}

struct FormulaPlot: Decodable, Sendable {
    let expression: String
    let low, high, bottom, top: Double
    let values, slopes, area: [Double?]
    var last: Int { values.count - 1 }
    func x(_ index: Int) -> Double {
        low + (high-low) * Double(index) / Double(last)
    }
    static func number(_ value: Double?) -> String {
        guard let value else { return "Undefined" }
        return String(format: "%.5g", abs(value) < 1e-12 ? 0 : value)
    }
}

// Keep intermediate frames and any source text private to a single invocation.
// A successful movie owns this directory until the player closes.
final class VisualOutput: Sendable {
    let directory: URL
    var movie: URL { directory.appendingPathComponent("visualization.mp4") }

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Ryzomatic-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

struct VisualEngine: Sendable {
    let resources: URL
    init(resources: URL = Offline.root) { self.resources = resources }

    private var bundledManim: URL { resources.appendingPathComponent("Manim/bin/python") }
    private var offlineEdition: Bool {
        FileManager.default.fileExists(atPath: resources.appendingPathComponent("Ollama/ollama").path)
    }
    var manim: URL? {
        if FileManager.default.isExecutableFile(atPath: bundledManim.path) { return bundledManim }
        guard !offlineEdition else { return nil }
        let local = URL.applicationSupportDirectory.appendingPathComponent("Ryzomatic Tools/Manim/bin/python")
        return FileManager.default.isExecutableFile(atPath: local.path) ? local : nil
    }
    var canRender: Bool { manim != nil }

    private struct Request: Encodable {
        var action: String
        var text: String?
        var formula: String?
        var low, high: Double?
        var mode: String?
    }
    private struct Response: Decodable {
        let formulas: [String]?
        let error: String?
        let ready: Bool?
    }

    func scan(_ text: String) async throws -> [String] {
        let request = Request(action: "scan", text: String(text.prefix(24_000)))
        let (data, _) = try await run(request)
        return try JSONDecoder().decode(Response.self, from: data).formulas ?? []
    }

    func sample(_ input: PlotInput) async throws -> FormulaPlot {
        let request = Request(action: "sample", formula: input.formula, low: input.low, high: input.high)
        let (data, _) = try await run(request)
        return try JSONDecoder().decode(FormulaPlot.self, from: data)
    }

    func render(_ input: PlotInput) async throws -> VisualOutput {
        let request = Request(action: "movie", formula: input.formula, low: input.low,
                              high: input.high, mode: input.mode)
        let (data, output) = try await run(request)
        guard try JSONDecoder().decode(Response.self, from: data).ready == true,
              FileManager.default.fileExists(atPath: output.movie.path) else {
            throw LocalError("Manim did not produce a movie.")
        }
        return output
    }

    func renderFigure(_ png: Data, page: Int) async throws -> VisualOutput {
        let (data, output) = try await run(Request(action:"figure",text:"Source page \(page+1)"),figure:png)
        guard try JSONDecoder().decode(Response.self,from:data).ready == true,
              FileManager.default.fileExists(atPath:output.movie.path) else { throw LocalError("No figure movie.") }
        return output
    }

    private func run(_ request: Request, figure: Data? = nil) async throws -> (Data, VisualOutput) {
        let movie = request.action == "movie" || request.action == "figure"
        let bundled = resources.appendingPathComponent("Piper/runtime/bin/python")
        let python = manim ?? (FileManager.default.isExecutableFile(atPath: bundled.path)
                              ? bundled : URL(fileURLWithPath: "/usr/bin/python3"))
        guard !movie || canRender else { throw LocalError("The Manim runtime is missing.") }
        let script = resources.appendingPathComponent("visualize.py")
        let input = try JSONEncoder().encode(request)
        let child = Process()
        let worker = Task.detached(priority: .userInitiated) {
            let output = try VisualOutput()
            if let figure { try figure.write(to:output.directory.appendingPathComponent("figure.png")) }
            let file = output.directory.appendingPathComponent("input.json")
            try input.write(to: file)
            let source = try FileHandle(forReadingFrom: file)
            defer { try? source.close() }
            try FileManager.default.removeItem(at: file)
            let pipe = Pipe()
            child.executableURL = python
            child.arguments = ["-IB", script.path]
            child.currentDirectoryURL = output.directory
            child.standardInput = source
            child.standardOutput = pipe
            child.standardError = FileHandle.nullDevice
            child.environment = ["PATH": "/usr/bin:/bin",
                                 "HOME": output.directory.path, "TMPDIR": output.directory.path,
                                 "LANG": "en_US.UTF-8", "OPENBLAS_NUM_THREADS": "1"]
            try Task.checkCancellation()
            try OwnedWorkers.shared.run(child)
            let timeout = DispatchWorkItem { if child.isRunning { child.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + (movie ? 180 : 15), execute: timeout)
            defer { timeout.cancel() }
            if Task.isCancelled && child.isRunning { child.terminate() }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            child.waitUntilExit()
            try Task.checkCancellation()
            guard child.terminationStatus == 0 else {
                throw LocalError(movie ? "Manim could not render the clip. Check the local Manim installation."
                                       : "The local formula sampler could not run. Check the Python installation.")
            }
            if let error = try JSONDecoder().decode(Response.self, from: data).error {
                throw LocalError(error)
            }
            return (data, output)
        }
        return try await withTaskCancellationHandler {
            let result = try await worker.value
            try Task.checkCancellation()
            return result
        } onCancel: {
            worker.cancel()
            if child.isRunning { child.terminate() }
        }
    }
}
