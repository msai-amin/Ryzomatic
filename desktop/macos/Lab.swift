import Foundation

struct Lab: Codable, Equatable {
    struct Note: Codable, Identifiable, Equatable {
        var id = UUID()
        var date = Date()
        var category: String
        var text: String
        var previous: [String] = []
        var source: Evidence?
    }
    struct Link: Codable, Identifiable, Equatable {
        var id = UUID()
        var from: String
        var to: String
        var label: String
    }
    struct Trace: Codable, Equatable {
        let query: String
        let date: Date
        let model: String
        let digest: String?
        let strict: Bool
        let options: [String:Double]
        let candidates: [Evidence]
        let profile: ModelProfile?
    }
    struct Run: Codable, Equatable {
        var traces: [Trace]?
        var documents: [String:String]?
        var titles: [String:String]?
        var libraryHash: String?
        let question: String
        var steps: [String]
        var findings: [Finding] = []
        var complete: Bool { findings.count >= steps.count }
        init(_ question: String) {
            self.question = question
            steps = Finding.parts(question) + ["What contrary results or alternative explanations concern " + question,
                "Which limitations or methodological weaknesses affect " + question, "Synthesis: " + question]
        }
        mutating func advance(_ client: Ollama, model: String, engine: Research, ids: Set<UUID>) async throws {
            guard !complete else { return }
            let task = steps[findings.count]
            let final = findings.count == steps.count - 1
            let pool: [Evidence]
            if final {
                var seen = Set<Evidence>()
                pool = findings.flatMap(\.sources).filter { seen.insert($0).inserted }
            } else {
                pool = try await client.ranked(task, engine: engine, ids: ids)
            }
            let ranked = final ? try await client.rerank(task, pool: pool) : pool
            let strict = Ollama.strict
            let digest = strict && model.isEmpty ? nil : try await client.inventory().first { $0.name == model }?.digest
            let result = try await client.grounded(model: model, question: task, scope: "Research Lab", candidates: ranked)
            try Task.checkCancellation()
            let options = strict ? Ollama.extractOptions : client.tuning?.options ?? ["temperature":0, "num_predict":600]
            traces = (traces ?? []) + [Trace(query: task, date: Date(), model: model, digest: digest, strict: strict, options: options, candidates: ranked, profile: client.tuning)]
            findings.append(result)
        }
        func replay(_ client: Ollama) async throws -> Run {
            guard let traces, !traces.isEmpty, traces.count == findings.count else { throw LocalError("This run predates complete evidence recording.") }
            var copy = self
            copy.findings = []
            let installed = try await client.inventory()
            for t in traces {
                try Task.checkCancellation()
                if client.native != nil {
                    throw LocalError("Exact replay requires a versioned local model. Apple does not expose a model digest.")
                }
                guard t.strict == Ollama.strict, let m = installed.first(where: { $0.name == t.model }), m.digest == t.digest else {
                    throw LocalError("Replay requires the recorded model version and strict mode setting.")
                }
                let session = client.withProfile(t.profile)
                let answer = try await session.grounded(model: t.model, question: t.query, scope: "Replay", candidates: t.candidates)
                copy.findings.append(answer)
            }
            return copy
        }
        func report(_ books: [Book]) -> String {
            var rows = ["# " + question, "\(findings.count)/\(steps.count) steps · AI draft, verify interpretations"]
            for finding in findings {
                rows.append("## " + finding.question)
                rows.append(finding.sources.isEmpty ? "Insufficient evidence." : finding.displayedAnswer)
                for e in finding.sources {
                    let name = books.first { $0.id == e.book }?.title ?? "Missing document"
                    rows.append("**\(name), p. \(e.page+1)**\n\n> " + e.quote.replacingOccurrences(of: "\n", with: "\n> "))
                }
            }
            return rows.joined(separator: "\n\n")
        }
    }
    var notes: [Note] = []
    var links: [Link] = []
    var run: Run?
    var reports: [Run] = []
    func digest(_ days: Int, now: Date = Date()) -> String {
        let recent = notes.filter { $0.date >= now.addingTimeInterval(-86400 * Double(days)) }
        let groups = Dictionary(grouping: recent.flatMap { Finding.keywords($0.text) }, by: { $0 })
        let words = groups.filter { $0.value.count > 1 }.keys.sorted().prefix(12)
        return (["Recurring terms: " + words.joined(separator: ", ")] + recent.map { "\($0.category) · \($0.text)" }).joined(separator: "\n")
    }
    mutating func forget(_ id: UUID) {
        links.removeAll { $0.from == Knowledge.document(id) || $0.to == Knowledge.document(id) }
        notes.removeAll { $0.source?.book == id }
        func uses(_ r: Run) -> Bool {
            r.findings.contains { $0.references(id) } ||
            r.traces?.contains { $0.candidates.contains { $0.book == id } } == true
        }
        if let r = run, uses(r) { run = nil }
        reports.removeAll(where: uses)
    }
}

extension Ollama {
    static let embedder = "all-minilm:22m"
    private struct Vectors: Decodable { let embeddings: [[Float]] }
    func rerank(_ query: String, pool: [Evidence]) async throws -> [Evidence] {
        if !pool.isEmpty, researchAssets, (!bundled || !Offline.includesModels) {
            return Array(try await CrossEncoder.shared.rank(query,pool).prefix(6))
        }
        guard !pool.isEmpty, bundled else { return pool }
        let texts = ([query] + pool.map(\.quote)).map { String($0.prefix(450)) }
        let payload = try JSONSerialization.data(withJSONObject: ["model": Self.embedder, "input": texts, "truncate": true])
        let data = try await send("embed", body: payload)
        let vectors = try JSONDecoder().decode(Vectors.self, from: data).embeddings
        guard vectors.count == texts.count, let first = vectors.first, !first.isEmpty else { throw LocalError("Invalid MiniLM response") }
        let scores = vectors.dropFirst().map { vector in zip(first, vector).reduce(Float.zero) { $0 + $1.0 * $1.1 } }
        return pool.indices.sorted { scores[$0] > scores[$1] }.prefix(6).map { pool[$0] }
    }
}

struct QuitJournal: Codable {
    let books: [Book]
    let workspace: Workspace
    let previousWorkspace: String?
    static func file(_ library: Library) -> URL { library.root.appendingPathComponent("pending-quit.json") }

    static func persist(_ books: [Book], _ workspace: Workspace, in library: Library) throws {
        let target = library.root.appendingPathComponent("workspace.json")
        let snapshot = QuitJournal(books:books,workspace:workspace,previousWorkspace:try? Maintenance.hash(target))
        let file = file(library)
        try JSONEncoder().encode(snapshot).write(to:file,options:.atomic)
        try library.save(books)
        try workspace.save(library)
        guard try library.load()==books, try Workspace.load(library)==workspace else {
            throw LocalError("Could not verify the saved workspace.")
        }
        try FileManager.default.removeItem(at:file)
    }

    static func recover(_ library: Library) throws {
        let file = file(library)
        guard FileManager.default.fileExists(atPath:file.path) else { return }
        let snapshot = try JSONDecoder().decode(Self.self,from:Data(contentsOf:file))
        let target = library.root.appendingPathComponent("workspace.json")
        // Complete only a split write. Never roll back a newer workspace.
        if try library.load()==snapshot.books, (try? Maintenance.hash(target))==snapshot.previousWorkspace {
            try snapshot.workspace.save(library)
        }
        try FileManager.default.removeItem(at:file)
    }
}

enum Recovery {
    static func read<T: Decodable>(_ type: T.Type, at url: URL) throws -> T? {
        let fm = FileManager.default
        let backup = url.appendingPathExtension("backup")
        func decode(_ file: URL) throws -> T { try JSONDecoder().decode(type, from: Data(contentsOf: file)) }
        if !fm.fileExists(atPath: url.path) && !fm.fileExists(atPath: backup.path) { return nil }
        do { return try decode(url) }
        catch {
            let recovered = try decode(backup)
            if fm.fileExists(atPath: url.path) {
                try fm.copyItem(at: url, to: url.appendingPathExtension(UUID().uuidString + ".damaged"))
            }
            try Data(contentsOf: backup).write(to: url, options: .atomic)
            return recovered
        }
    }
    static func write<T: Codable>(_ value: T, at url: URL) throws {
        let data = try JSONEncoder().encode(value)
        let previous = try? Data(contentsOf: url)
        if previous == data { return }
        if let previous, (try? JSONDecoder().decode(T.self, from: previous)) != nil {
            try previous.write(to: url.appendingPathExtension("backup"), options: .atomic)
        }
        try data.write(to: url, options: .atomic)
    }
}
