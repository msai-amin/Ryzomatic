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
        precondition(!Ollama.Model(name: "sample:cloud", remote_model: nil, remote_host: nil).local)
        precondition(!Ollama.Model(name: "remote", remote_model: "remote", remote_host: nil).local)
        let speech = Speech()
        print("Library, text, PDF and model filters passed. Voices: \(speech.voices.count)")
        precondition(!speech.voices.isEmpty)
        if let name = CommandLine.arguments.dropFirst().first {
            let answer = try await Ollama().ask(model: name, history: [], source: text, question: "Which city is the Observatory in?")
            print("Local model answer: \(answer.prefix(120))")
            guard answer.localizedCaseInsensitiveContains("Lisbon") else { throw LocalError("Missing city") }
        }
    }
}
