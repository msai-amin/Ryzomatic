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
    struct Run: Codable, Equatable {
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
                pool = try await engine.retrieve(task, within: ids)
            }
            let ranked = try await client.rerank(task, pool: pool)
            let result = try await client.grounded(model: model, question: task, scope: "Research Lab", candidates: ranked)
            try Task.checkCancellation()
            findings.append(result)
        }
        func report(_ books: [Book]) -> String {
            var rows = ["# " + question, "\(findings.count)/\(steps.count) steps · AI draft, verify interpretations"]
            for finding in findings {
                rows.append("## " + finding.question)
                rows.append(finding.sources.isEmpty ? "Insufficient evidence." : finding.answer)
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
        func uses(_ r: Run) -> Bool { r.findings.contains { $0.sources.contains { $0.book == id } } }
        if let r = run, uses(r) { run = nil }
        reports.removeAll(where: uses)
    }
}

extension Ollama {
    static let embedder = "all-minilm:22m"
    private struct Vectors: Decodable { let embeddings: [[Float]] }
    func rerank(_ query: String, pool: [Evidence]) async throws -> [Evidence] {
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
