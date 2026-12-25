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
        var span: String?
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
        var sample = [false,true].flatMap { flag -> [(Int,Dataset.Question)] in
            let group = pairs.filter { $0.1.is_impossible == flag }
            return (0..<250).map { group[$0 * group.count / 250] }
        }
        let round = CommandLine.arguments.contains("--calibration") ? "calibration" : CommandLine.arguments.contains("--holdout") ? "holdout" : ""
        if !round.isEmpty {
            let previous = Set(sample.map { $0.0 })
            let calibration = round == "calibration"
            sample = []
            for flag in [false, true] {
                let group = pairs.filter { !previous.contains($0.0) && ($0.0 % 5 == 0) == calibration && $0.1.is_impossible == flag }
                let count = calibration ? 50 : 250
                guard group.count >= count else { throw LocalError("Insufficient unseen questions") }
                sample += (0..<count).map { group[$0 * group.count / count] }
            }
        }
        if CommandLine.arguments.contains("--fresh") {
            var excluded = Set(sample.map { $0.0 })
            let original = excluded
            for flag in [false,true] {
                for residue in [true,false] {
                    let group = pairs.filter { !original.contains($0.0) && ($0.0 % 5 == 0) == residue && $0.1.is_impossible == flag }
                    let n = residue ? 50 : 250
                    for i in 0..<n { excluded.insert(group[i * group.count / n].0) }
                }
            }
            sample = []
            for flag in [false,true] {
                let group = pairs.filter { !excluded.contains($0.0) && $0.1.is_impossible == flag }
                guard group.count >= 250 else { throw LocalError("Not enough fresh questions") }
                sample += (0..<250).map { group[$0 * group.count / 250] }
            }
        }
        let finalRound = CommandLine.arguments.contains("--final")
        if finalRound {
            let freshRoot = root.appendingPathComponent("fresh/llama3.2-1b.json")
            let fresh = try JSONDecoder().decode([Row].self, from: Data(contentsOf: freshRoot))
            let old = root.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("921/data")
            var excluded = Set(fresh.map { $0.id })
            for split in ["holdout","calibration"] {
                let path = old.appendingPathComponent(split + "/llama3.2-1b.json")
                let rows = try JSONDecoder().decode([Row].self, from: Data(contentsOf: path))
                excluded.formUnion(rows.map { $0.id })
            }
            excluded.formUnion(sample.map { $0.1.id })
            sample = []
            for flag in [false,true] {
                let group = pairs.filter { !excluded.contains($0.1.id) && $0.1.is_impossible == flag }
                guard group.count >= 250 else { throw LocalError("Insufficient remaining questions") }
                sample += (0..<250).map { group[$0 * group.count / 250] }
            }
        }
        let release926 = CommandLine.arguments.contains("--926")
        let next = release926 || CommandLine.arguments.contains("--925")
        let current = next || CommandLine.arguments.contains("--924")
        let frozen = current || CommandLine.arguments.contains("--frozen")
        if frozen {
            let ids = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: release926 ? "questions926.json" : next ? "questions925.json" : current ? "questions924.json" : "questions923.json")))
            let byID = Dictionary(uniqueKeysWithValues: pairs.map { ($0.1.id,$0) })
            sample = ids.compactMap { byID[$0] }
            guard Set(ids).count == (next ? 3000 : current ? 2000 : 1000), sample.count == ids.count else { throw LocalError("Invalid frozen set") }
        }
        let trial = CommandLine.arguments.contains("--trial")
        if trial {
            guard round == "calibration" else { throw LocalError("Trials require calibration split") }
            sample = Array(sample.prefix(10)) + Array(sample.suffix(10))
        }
        let shortlist = CommandLine.arguments.contains("--shortlist")
        if shortlist {
            guard CommandLine.arguments.contains("--925"), !trial else { throw LocalError("Shortlist requires historical development prompts") }
            let articles = try JSONDecoder().decode(Dataset.self,from:Data(contentsOf:file)).data
            let groups = articles.enumerated().flatMap { i,article in article.paragraphs.map { _ in i } }
            sample = sample.filter { groups[$0.0] % 5 < 2 }
            guard sample.count >= 1000 else { throw LocalError("Insufficient development prompts") }
        }
        let only4 = CommandLine.arguments.contains("--only4")
        let resultsRoot = trial ? root.appendingPathComponent("trial") : frozen ? root.appendingPathComponent("frozen") : finalRound ? root.appendingPathComponent("final") : CommandLine.arguments.contains("--fresh") ? root.appendingPathComponent("fresh") : round.isEmpty ? root : root.appendingPathComponent(only4 ? round + "-template" : round)
        try FileManager.default.createDirectory(at: resultsRoot, withIntermediateDirectories: true)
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
                    try JSONEncoder().encode(ranks).write(to: resultsRoot.appendingPathComponent("retrieval.json"),options:.atomic)
                    print("Progress retrieval",ranks.count)
                    fflush(stdout)
                }
            }
            print("SCORE top ten",ranks.values.filter { $0 > 0 }.count,"of",ranks.count)
            return
        }
        let server = try await Offline.launch(home: root.appendingPathComponent(trial ? "TrialServer" : only4 ? "Server4" : "Server"))
        defer { if server.isRunning { server.terminate() } }
        let client = Ollama(bundled: true)
        for _ in 0..<100 {
            if (try? await client.models().contains("qwen3:8b")) == true { break }
            try await Task.sleep(for: .milliseconds(300))
        }
        let names = CommandLine.arguments.contains("--pro-only") ? ["qwen3:8b"] : CommandLine.arguments.contains("--std-only") ? ["llama3.2:1b"] : trial ? ["llama3.2:1b","qwen3:1.7b","gemma3:4b","qwen3:8b","qwen3:14b","llama3.1:8b"] : only4 || CommandLine.arguments.contains("--stock4") ? ["qwen3:4b"] : ["llama3.2:1b","qwen3:8b"]
        let requested = CommandLine.arguments.last ?? ""
        if shortlist {
            let installed = try await client.models()
            guard ["qwen3:14b","qwen3:4b","qwen3:1.7b","gemma3:12b"].contains(requested),
                  installed.contains(requested) else { throw LocalError("Requested local model unavailable") }
        }
        for model in shortlist ? [requested] : names {
            if trial, !(try await client.models()).contains(model) { print("Missing",model); continue }
            var peak = 0
            let url = resultsRoot.appendingPathComponent(model.replacingOccurrences(of: ":", with: "-") + ".json")
            var results = (try? JSONDecoder().decode([Row].self, from: Data(contentsOf: url))) ?? []
            guard results.map(\.id) == sample.prefix(results.count).map({ $0.1.id }) else { throw LocalError("Mismatched checkpoint") }
            for (index,q) in sample.dropFirst(results.count) {
                let evidence = Evidence(book: UUID(), page: index, quote: pages[index].context, scanned: false)
                let begin = Date()
                let answer = try await client.proposeSpan(model: model, question: q.question, scope: "SQuAD 2.0", candidates: [evidence])
                peak = max(peak,ProcessInfo.processInfo.thermalState.rawValue)
                let refused = answer.sources.isEmpty
                let traced = !refused && answer.sources == [evidence] && evidence.quote.contains(answer.answer)
                let correct = q.is_impossible ? refused : !refused && q.answers.contains { normalized($0.text) == normalized(answer.answer) }
                results.append(.init(id: q.id, index: index, impossible: q.is_impossible, refused: refused, correct: correct, traced: traced, duration: Date().timeIntervalSince(begin), span: refused ? nil : answer.answer))
                if results.count % 10 == 0 { try JSONEncoder().encode(results).write(to: url, options: .atomic) }
                if results.count % 100 == 0 { print("Progress", model, results.count); fflush(stdout) }
            }
            try JSONEncoder().encode(results).write(to: url, options:.atomic)
            if trial || shortlist {
                let bytes = try await client.send("ps",method:"GET")
                let ps = try JSONSerialization.jsonObject(with: bytes) as? [String:Any]
                let loaded = (ps?["models"] as? [[String:Any]])?.first { $0["name"] as? String == model }
                print("Trial",model,"bytes",loaded?["size"] ?? 0,"thermal",peak,"seconds",results.reduce(0) { $0+$1.duration })
                _ = try await client.send("generate", body: JSONSerialization.data(withJSONObject:["model":model,"keep_alive":0]))
            }
            print("SCORE", model, "answerable exact", results.filter { !$0.impossible && $0.correct }.count,
                  "refusal", results.filter { $0.impossible && $0.refused }.count, "traced", results.filter(\.traced).count,
                  "returned", results.filter { !$0.refused }.count)
            fflush(stdout)
        }
    }
}
