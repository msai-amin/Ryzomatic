import Foundation

actor CrossEncoder {
    static let shared = CrossEncoder(script: "Ranker/rerank.py")
    static let verifier = CrossEncoder(script: "Verifier/verify.py")
    private let script: String
    private init(script: String) { self.script = script }
    private var worker: Process?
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
        let payload = try JSONSerialization.data(withJSONObject: [String(question.prefix(600)),pool.map { String($0.quote.prefix(1500)) }])
        let scores = try JSONDecoder().decode([Double].self, from: exchange(payload))
        guard scores.count == pool.count else { throw LocalError("Incomplete reranking response.") }
        try Task.checkCancellation()
        let ordered = pool.indices.filter { scores[$0] > -8 }.sorted { scores[$0] > scores[$1] }
        return ordered.prefix(10).map { pool[$0] }
    }
}

extension Ollama {
    func ranked(_ query: String, engine: Research, ids: Set<UUID>) async throws -> [Evidence] {
        let candidates = try await engine.expanded(query, within: ids)
        if !bundled { return Array(candidates.prefix(10)) }
        return try await CrossEncoder.shared.rank(query, candidates)
    }
}
