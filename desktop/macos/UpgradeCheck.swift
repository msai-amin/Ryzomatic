import Foundation

@main struct UpgradeCheck {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let lib = Library(root: root)
        let old = try lib.load()
        if CommandLine.arguments.last == "--seed" {
            guard old.isEmpty else { throw LocalError("Fixture folder must be empty") }
            let book = Book(name: "Test.txt", ext: "txt", notes: "Old note")
            let text = "Reading improved recall."
            try text.write(to: lib.file(book), atomically: true, encoding: .utf8)
            try lib.save([book])
            var desk = Workspace()
            let e = Evidence(book: book.id, page: 0, quote: text, scanned: false)
            let finding = Finding(question: "What changed?", scope: "Library", answer: "Recall", sources: [e])
            var project = Project()
            project.records[book.id] = .init(stage: .included)
            project.manuscript = "Draft"
            project.snapshot()
            desk.projects = [project]
            desk.lab = Lab()
            desk.lab?.run = .init(finding.question)
            desk.lab?.run?.findings = [finding]
            desk.findings = [finding]
            try desk.save(lib)
            return
        }
        let desk = try Workspace.load(lib)
        guard let book = old.first, book.notes == "Old note",
              desk.projects?.first?.versions.first?.text == "Draft",
              desk.projects?.first?.records[book.id]?.stage == .included,
              desk.lab?.run?.findings == desk.findings, let quote = desk.findings.first?.sources.first?.quote,
              try String(contentsOf: lib.file(book), encoding: .utf8) == quote else { throw LocalError("Upgrade lost state") }
        try desk.save(lib)
        try lib.save(old)
        guard try Workspace.load(lib) == desk, try lib.load() == old else { throw LocalError("Upgrade round trip failed") }
        print("Upgrade preserved document, project, history, screening, note and evidence.")
    }
}
