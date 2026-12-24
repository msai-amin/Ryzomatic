import Foundation
import AppKit
import PDFKit

@main struct Smoke {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = Library(root: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = try library.load()
        precondition(empty.isEmpty)
        let sample = Book(name: "Sample.txt", ext: "txt", notes: "saved")
        try "The Observatory is in Lisbon.".write(to: library.file(sample), atomically: true, encoding: .utf8)
        let document = try library.read(sample)
        let text = document.page(at: 0)?.string ?? ""
        precondition(text.contains("Lisbon"))
        let copy = Book(name: "Sample.pdf", ext: "pdf")
        precondition(document.write(to: library.file(copy)))
        let restored = try library.read(copy)
        precondition(restored.pageCount == 1)
        try library.save([sample, copy])
        let books = try library.load()
        precondition(books == [sample, copy])
        let engine = Research()
        let cars = Book(name: "Transport.txt", ext: "txt")
        try "Automobiles drive on highways and burn gasoline.".write(to: library.file(cars), atomically: true, encoding: .utf8)
        for book in [sample, copy, cars] { _ = try await engine.index(book, in: library) }
        let edges = await engine.links(sample.id)
        precondition(edges.contains { $0.id == copy.id && $0.terms.contains("lisbon") })
        if await engine.semantic {
            let results = await engine.search("cars and trucks")
            precondition(results.first?.book == cars.id)
            print("Semantic ranking passed.")
        } else { print("English embeddings unavailable; skipped semantic ranking.") }
        let scan = Book(name: "Raster.pdf", ext: "pdf")
        let image = document.page(at: 0)!.thumbnail(of: CGSize(width: 1224, height: 1584), for: .cropBox)
        let raster = PDFDocument()
        raster.insert(PDFPage(image: image)!, at: 0)
        precondition(raster.write(to: library.file(scan)))
        let recognized = try await engine.index(scan, in: library)
        precondition(recognized[0]?.contains("Lisbon") == true)
        let reopened = Research()
        let cached = try await reopened.index(scan, in: library)
        precondition(cached == recognized)
        let matches = await reopened.search("Lisbon")
        precondition(matches.first?.scanned == true && matches.first?.page == 0)
        try await reopened.remove(scan.id, in: library)
        let removed = await reopened.search("Lisbon")
        precondition(removed.isEmpty)
        print("Graph, OCR, cache and removal passed. Piper installed: \(Speech.installed)")
        precondition(!Ollama.Model(name: "sample:cloud", remote_model: nil, remote_host: nil).local)
        precondition(!Ollama.Model(name: "remote", remote_model: "remote", remote_host: nil).local)
        let speech = Speech()
        print("Library, text, PDF and model filters passed. Voices: \(speech.voices.count)")
        precondition(!speech.voices.isEmpty)
        if let name = CommandLine.arguments.dropFirst().first {
            let bundled = name == "--offline"
            let client = Ollama(bundled: bundled)
            let server = bundled ? try await Offline.launch() : nil
            defer { if server?.isRunning == true { server?.terminate(); server?.waitUntilExit() } }
            if bundled {
                precondition(Offline.available && Speech.installed)
                for _ in 0..<40 {
                    try await Task.sleep(for: .milliseconds(300))
                    if (try? await client.models())?.contains("llama3.2:1b") == true { break }
                }
                guard server?.isRunning == true else { throw LocalError("Bundled server failed") }
                let wav = root.appendingPathComponent("test.wav")
                let worker = Process()
                worker.executableURL = Speech.python
                worker.environment = ["PATH":"/usr/bin:/bin", "HOME":root.path]
                worker.arguments = ["-I", "-B", "-m", "piper", "-m", Speech.weights.path, "-f", wav.path, "--", text]
                try worker.run()
                worker.waitUntilExit()
                let bytes = try Data(contentsOf: wav)
                precondition(worker.terminationStatus == 0 && bytes.starts(with: "RIFF".utf8) && bytes.count > 1000)
                print("Bundled Piper rendered \(bytes.count) bytes.")
            }
            let answer = try await client.ask(model: bundled ? "llama3.2:1b" : name, history: [], source: text, question: "Which city is the Observatory in?")
            print("Local model answer: \(answer.prefix(120))")
            fflush(stdout)
            guard answer.localizedCaseInsensitiveContains("Lisbon") else { throw LocalError("Missing city") }
        }
    }
}
