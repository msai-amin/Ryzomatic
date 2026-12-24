import Foundation

@main struct Evaluation {
    struct Dataset: Decodable {
        struct Article: Decodable { let paragraphs: [Paragraph] }
        struct Paragraph: Decodable { let context: String; let qas: [Question] }
        struct Question: Decodable {
            struct Answer: Decodable { let text: String }
            let id: String, question: String, answers: [Answer], is_impossible: Bool
        }
        let data: [Article]
    }
    struct Row: Codable {
        let id: String, index: Int, impossible: Bool, refused: Bool, correct: Bool, traced: Bool
        let duration: Double
    }
    static func normalized(_ text: String) -> String {
        text.lowercased().filter { !$0.isPunctuation }.split(whereSeparator: \.isWhitespace)
            .filter { !["a","an","the"].contains(String($0)) }.joined(separator: " ")
    }
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let file = root.appendingPathComponent("dev-v2.0.json")
        guard try Maintenance.hash(file) == "80a5225e94905956a6446d296ca1093975c4d3b3260f1d6c8f68bc2ab77182d8" else { throw LocalError("Unexpected dataset revision") }
        let pages = try JSONDecoder().decode(Dataset.self, from: Data(contentsOf: file)).data.flatMap(\.paragraphs)
        let pairs = pages.enumerated().flatMap { i,p in p.qas.map { (i,$0) } }.sorted { $0.1.id < $1.1.id }
        let sample = [false,true].flatMap { flag -> [(Int,Dataset.Question)] in
            let group = pairs.filter { $0.1.is_impossible == flag }
            return (0..<250).map { group[$0 * group.count / 250] }
        }
        print("Dataset:", pages.count, "passages", sample.count, "questions")
        if CommandLine.arguments.contains("--retrieval") {
            let engine = Research()
            let library = Library(root: root.appendingPathComponent("Corpus"))
            _ = try library.load()
            var ids = Set<UUID>()
            for (i,p) in pages.enumerated() {
                var b = Book(name: "Passage \(i).txt", ext: "txt")
                b.id = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d",i+1))!
                ids.insert(b.id)
                if !FileManager.default.fileExists(atPath: library.file(b).path) {
                    try p.context.write(to: library.file(b), atomically: true, encoding: .utf8)
                }
                _ = try await engine.index(b, in: library)
            }
            var ranks: [String:Int] = [:]
            for (index, q) in sample where !q.is_impossible {
                let expected = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d",index+1))!
                let results = try await CrossEncoder.shared.rank(q.question, engine.expanded(q.question, within: ids))
                ranks[q.id] = results.firstIndex { $0.book == expected }.map { $0 + 1 } ?? 0
                if ranks.count % 25 == 0 {
                    try JSONEncoder().encode(ranks).write(to: root.appendingPathComponent("retrieval.json"),options:.atomic)
                    print("Progress retrieval",ranks.count)
                    fflush(stdout)
                }
            }
            print("SCORE top ten",ranks.values.filter { $0 > 0 }.count,"of",ranks.count)
            return
        }
        let server = try await Offline.launch(home: root.appendingPathComponent("Server"))
        defer { if server.isRunning { server.terminate() } }
        let client = Ollama(bundled: true)
        for _ in 0..<100 {
            if (try? await client.models().contains("qwen3:8b")) == true { break }
            try await Task.sleep(for: .milliseconds(300))
        }
        for model in ["llama3.2:1b","qwen3:8b"] {
            let url = root.appendingPathComponent(model.replacingOccurrences(of: ":", with: "-") + ".json")
            var results = (try? JSONDecoder().decode([Row].self, from: Data(contentsOf: url))) ?? []
            for (index,q) in sample.dropFirst(results.count) {
                let evidence = Evidence(book: UUID(), page: index, quote: pages[index].context, scanned: false)
                let begin = Date()
                let answer = try await client.extract(model: model, question: q.question, scope: "SQuAD 2.0", candidates: [evidence])
                let refused = answer.sources.isEmpty
                let traced = !refused && answer.sources == [evidence] && evidence.quote.contains(answer.answer)
                let correct = q.is_impossible ? refused : !refused && q.answers.contains { normalized($0.text) == normalized(answer.answer) }
                results.append(.init(id: q.id, index: index, impossible: q.is_impossible, refused: refused, correct: correct, traced: traced, duration: Date().timeIntervalSince(begin)))
                if results.count % 10 == 0 { try JSONEncoder().encode(results).write(to: url, options: .atomic) }
                if results.count % 100 == 0 { print("Progress", model, results.count); fflush(stdout) }
            }
            print("SCORE", model, "answerable exact", results.filter { !$0.impossible && $0.correct }.count,
                  "refusal", results.filter { $0.impossible && $0.refused }.count, "traced", results.filter(\.traced).count,
                  "returned", results.filter { !$0.refused }.count)
            fflush(stdout)
        }
    }
}
