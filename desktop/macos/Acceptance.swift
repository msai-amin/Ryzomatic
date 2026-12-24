import AppKit
import Metal

enum Acceptance {
    static func require(_ ok: Bool, _ message: String) throws {
        if !ok { throw LocalError(message) }
    }
    static func fixtures(_ base: URL) async throws {
        let root = base.appendingPathComponent("Acceptance")
        let library = Library(root: root)
        let lease = LibraryLease()
        try lease.claim(root)
        defer { withExtendedLifetime(lease) {} }
        do { try LibraryLease().claim(root); throw CocoaError(.fileLocking) } catch is LocalError {}
        var books = [Book]()
        for n in 0..<1000 {
            let b = Book(name: "Study \(n).txt", ext: "txt", notes: "Testing \(n)")
            try "Trial \(n) studied daily reading and recall. The change was 24 percent."
                .write(to: library.file(b), atomically: true, encoding: .utf8)
            books.append(b)
        }
        books[0].resume = .init(page: 0, offset: 5, title: "Listening")
        try library.save(books)
        var desk = Workspace()
        desk.favorites.insert(books[0].id)
        desk.projects = [Project()]
        desk.lab = Lab()
        desk.lab?.notes = [.init(category: "Interest", text: "Learning")]
        try desk.save(library)
        let timer = ContinuousClock()
        let begin = timer.now
        let loaded = try library.load()
        let reopened = try Workspace.load(library)
        try require(loaded == books && reopened == desk, "Metadata mismatch")
        print("METRIC metadata 1000:", begin.duration(to: timer.now))
        let engine = Research()
        let index = timer.now
        for b in books { _ = try await engine.index(b, in: library) }
        print("METRIC cold index 1000:", index.duration(to: timer.now))
        let fresh = Research()
        let cached = timer.now
        for b in books { _ = try await fresh.index(b, in: library) }
        print("METRIC cached index 1000:", cached.duration(to: timer.now))
        let search = timer.now
        let hits = await fresh.search("reading recall")
        try require(!hits.isEmpty, "Empty library search")
        print("METRIC search:", search.duration(to: timer.now))
        let copy = try Maintenance.snapshot(library, books: books, desk: desk, into: base)
        let id = try Maintenance.restore(copy, into: base)
        let restored = Library(root: base.appendingPathComponent(id.uuidString))
        try require(try restored.load() == books && Workspace.load(restored) == desk, "Restore changed metadata")
        for b in books {
            try require(FileManager.default.contentsEqual(atPath: library.file(b).path, andPath: restored.file(b).path), "Restore changed document")
        }
        try Data("corrupt".utf8).write(to: Library(root: copy).file(books[8]))
        do { _ = try Maintenance.restore(copy, into: base); throw CocoaError(.fileReadCorruptFile) } catch is LocalError {}
        try library.save(Array(books.dropLast()))
        try Data("partial".utf8).write(to: library.index)
        try require(try library.load() == books, "Interrupted index recovery failed")
        let old = try JSONDecoder().decode(Book.self, from: Data("""
        {"id":"\(books[0].id)","name":"Study.txt","ext":"txt","page":0,"notes":"old","messages":[]}
        """.utf8))
        try require(old.resume == nil && old.notes == "old", "Upgrade lost data")
        let target = library.file(books[1])
        try FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: library.file(books[0]), to: target)
        let stats = try Maintenance.storage(library, books: Array(books.prefix(2)), compact: true)
        try require(stats.contains("1 duplicate") && FileManager.default.contentsEqual(atPath: target.path, andPath: library.file(books[0]).path), "Duplicate cleanup altered data")
        fflush(stdout)
        print("METRIC restore 1000/1000, library lock, tamper rejection, interrupted write, upgrade and duplicate checks passed")
        try require(Pronunciations().spoken("Fig. 2 ≤ 4").split(whereSeparator: \.isWhitespace).joined(separator: " ") == "Figure 2 less than or equal to 4", "Speech expansion failed")
        let passage = "Reading improved recall by 12.5%."
        let fixtures = [("Reading improved recall by 12.5%.", true), ("Reading improved recall by 12.6%.", false),
                        ("Reading improved recall by -12.5%.", false), ("Reading reduced recall.", false),
                        ("“Reading improved recall”", true), ("“Reading improved scores”", false)]
        for (answer, expected) in fixtures {
            try require(Finding.precision(answer, [passage]) == expected, "Incorrect check: " + answer)
        }
        print("METRIC six evidence checks passed; Metal device:", MTLCreateSystemDefaultDevice()?.name ?? "unavailable")
        let resources = base.appendingPathComponent("MockBundle")
        let cache = base.appendingPathComponent("MockCache")
        try FileManager.default.createDirectory(at: resources.appendingPathComponent("models"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let blob = resources.appendingPathComponent("models/fixture")
        let destination = cache.appendingPathComponent("fixture")
        let imported = cache.appendingPathComponent("imported")
        try Data("owned".utf8).write(to: imported)
        try Data("original".utf8).write(to: blob)
        try Data("broken".utf8).write(to: destination)
        try JSONEncoder().encode(["models/fixture":Maintenance.hash(blob)]).write(to: resources.appendingPathComponent("Checksums.json"))
        do {
            _ = try Maintenance.verifyModels(root: resources, cache: cache, repair: false)
            throw CocoaError(.fileReadCorruptFile)
        } catch is LocalError {}
        _ = try Maintenance.verifyModels(root: resources, cache: cache, repair: true)
        _ = try Maintenance.verifyModels(root: resources, cache: cache, repair: false)
        try require(try Data(contentsOf: imported) == Data("owned".utf8), "Repair affected imported model")
        print("METRIC cache rejection, repair and preservation passed")
        fflush(stdout)
    }

    static func compare(_ client: Ollama, cache: URL) async throws {
        let count = try Maintenance.verifyModels(root: Offline.root, cache: cache, repair: false)
        print("METRIC offline resources verified:", count)
        let evidence = Evidence(book: UUID(), page: 2, quote: "The Observatory is in Lisbon. Daily reading improved recall by 20 percent.", scanned: false)
        let tasks = [("Which city is the Observatory in?", "Lisbon"), ("What improved recall?", "reading")]
        for model in try await client.models() where ["llama3.2:1b","qwen3:8b"].contains(model) {
            var correct = 0, traced = 0, total = 0
            let start = ContinuousClock.now
            for (q, expected) in tasks {
                let result = try await client.grounded(model: model, question: q, scope: "fixture", candidates: [evidence])
                if result.answer.localizedCaseInsensitiveContains(expected) { correct += 1 }
                total += result.sources.count
                traced += result.sources.filter { $0 == evidence && $0.locate(in: evidence.quote) != nil }.count
            }
            let missing = try await client.grounded(model: model, question: "Unknown", scope: "fixture", candidates: [])
            try require(missing.sources.isEmpty && missing.answer.contains("Not enough"), "Missing evidence not reported")
            print("METRIC", model, "correct \(correct)/2, traceable \(traced)/\(total), elapsed", start.duration(to: .now))
            try require(total > 0 && traced == total, "Untraceable fixture")
            fflush(stdout)
        }
    }
}
