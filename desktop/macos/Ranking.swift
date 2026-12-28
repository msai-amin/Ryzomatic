import Foundation

actor CrossEncoder {
    static let shared = CrossEncoder(script: "Ranker/rerank.py")
    static let verifier = CrossEncoder(script: "Verifier/verify.py")
    private let script: String
    private init(script: String) { self.script = script }
    private var worker: Process?
    private var idle: Task<Void,Never>?
    private var generation = 0
    private func unload(_ token: Int) {
        guard generation == token else { return }
        try? input.fileHandleForWriting.close()
        worker = nil
    }
    private func scheduleUnload() {
        generation += 1
        let token = generation
        idle?.cancel()
        idle = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(180)) } catch { return }
            await self?.unload(token)
        }
    }
    private var input = Pipe()
    private var output = Pipe()

    private func start() throws {
        let child = Process()
        input = Pipe()
        output = Pipe()
        child.executableURL = Offline.root.appendingPathComponent("Piper/runtime/bin/python")
        child.arguments = ["-I","-B",Offline.root.appendingPathComponent(script).path]
        child.standardInput = input
        child.standardOutput = output
        signal(SIGPIPE, SIG_IGN)
        try OwnedWorkers.shared.run(child)
        worker = child
    }

    func exchange(_ payload: Data) throws -> Data {

        try Task.checkCancellation()
        if worker?.isRunning != true { try start() }
        defer { scheduleUnload() }

        try input.fileHandleForWriting.write(contentsOf: payload + Data([10]))
        var data = Data()
        while data.count < 32000 {
            let block = output.fileHandleForReading.availableData
            guard !block.isEmpty else {
                throw LocalError("Offline inference worker stopped. Verify offline files in Settings.")
            }
            data.append(block)
            if data.last == 10 { break }
        }
        try Task.checkCancellation()
        return data
    }

    func rank(_ question: String, _ pool: [Evidence]) throws -> [Evidence] {
        guard !pool.isEmpty else { return [] }
        let payload = try JSONSerialization.data(withJSONObject: [String(question.prefix(600)),pool.map { String(PageLayout.searchText($0.quote).prefix(1500)) }])
        let scores = try JSONDecoder().decode([Double].self, from: exchange(payload))
        guard scores.count == pool.count else { throw LocalError("Incomplete reranking response.") }
        try Task.checkCancellation()
        let terms = Finding.keywords(question)
        let tokens = pool.map { Finding.keywords($0.quote) }
        var frequency: [String:Int] = [:]
        for row in tokens {
            for t in terms.intersection(row) { frequency[t,default:0] += 1 }
        }
        let weights = frequency.mapValues { log(Double(pool.count+1) / Double($0+1)) }
        let total = max(1,weights.values.reduce(0,+))
        let strict28 = Ollama.strict28
        let fused = pool.indices.map { i in
            let match = tokens[i].intersection(terms).reduce(0.0) { $0 + weights[$1,default:0] }
            let origin = pool[i].origin
            let labels = origin?.cells?.map { $0.label }.joined(separator:" ") ?? ""
            let cellMatch = Finding.keywords(labels).intersection(terms).count
            let quality = Double(origin?.confidence ?? 1)
            let adjustment = strict28 ? min(1.5, Double(cellMatch)*0.4) - 2*max(0,0.85-quality) : 0
            return scores[i] + adjustment + 1.2 * match / total + 0.8 / (1 + Double(i)/6)
        }
        let ordered = pool.indices.filter { scores[$0] > -10 }.sorted {
            fused[$0] == fused[$1] ? $0 < $1 : fused[$0] > fused[$1]
        }
        var seen = Set<String>()
        var preferred: [Evidence] = [], deferred: [Evidence] = []
        var sources = Set<String>()
        let compare = question.lowercased().firstMatch(of:#/\b(versus|compare|contrast|across|vs)\b/#) != nil
        for i in ordered {
            let key = PageLayout.searchText(pool[i].quote).lowercased()
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            let source = pool[i].origin?.digest ?? pool[i].book.uuidString
            if compare && !sources.insert(source).inserted { deferred.append(pool[i]) }
            else { preferred.append(pool[i]) }
        }
        return Array((preferred + deferred).prefix(10))
    }
}

extension Ollama {
    func ranked(_ query: String, engine: Research, ids: Set<UUID>, pages: Range<Int>? = nil) async throws -> [Evidence] {
        var candidates = try await engine.expanded(query, within: ids, pages: pages)
        if bundled && Self.strict28 {
            // Include complementary passages even when a different section won the page.
            let supplements = await engine.companions(query, for: candidates, pages: pages)
            candidates += supplements
        }
        if !bundled { return Array(candidates.prefix(10)) }
        return try await CrossEncoder.shared.rank(query, candidates)
    }
}
