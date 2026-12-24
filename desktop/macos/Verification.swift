import Foundation

struct InferenceScores: Codable, Equatable {
    let entailment, neutral, contradiction: Double
    var verdict: String {
        if contradiction >= 0.65 { return "Contradicted" }
        if entailment >= 0.65 { return "Supported" }
        return "Insufficient evidence"
    }
}

struct EvidenceCheck: Codable, Equatable {
    let question: String
    let candidates: Int
    let rank: Int?
    let margin: Double?
    let scores: InferenceScores?
    let agreement: Bool
    let accepted: Bool
    var confidence: Double?
    var explanation: String?
    var reason: String {
        if let explanation { return explanation }
        if candidates == 0 { return "No passages retrieved" }
        if accepted { return agreement ? "Exact span confirmed" : "Independent reader span only" }
        return scores?.verdict == "Contradicted" ? "Possible false premise or conflict" : "No sufficiently confident span"
    }
}

struct SpanDecision: Decodable {
    let index: Int
    let answer, span, reason: String
    let confidence: Double
    let generated, extracted: Bool?
    let margin: Double
}

extension CrossEncoder {
    func assess(_ rows: [Project.Insight]) throws -> [Project.Insight] {
        try rows.map { row in
            guard let source = row.sources.first else { return row }
            let claim = row.text.replacing(#/\[@[^\]]+\]/#, with: "")
            let scores = try classify(claim, evidence: source.quote)
            return Project.Insight(id: row.id, title: scores.verdict + " (NLI) · " + row.title,
                                   text: row.text, sources: row.sources)
        }
    }

    func classify(_ claim: String, evidence: String) throws -> InferenceScores {
        let payload = try JSONEncoder().encode(["claim": String(claim.prefix(800)), "text": String(evidence.prefix(1800))])
        return try JSONDecoder().decode(InferenceScores.self, from: exchange(payload))
    }

    func verify(_ question: String, candidates: [Evidence], proposal: String) throws -> (SpanDecision, InferenceScores) {
        let payload: [String:Any] = ["query": String(question.prefix(800)), "proposed": proposal,
                                      "texts": candidates.prefix(4).map { String($0.quote.prefix(1800)) }]
        let data = try exchange(JSONSerialization.data(withJSONObject: payload))
        let decoder = JSONDecoder()
        return try (decoder.decode(SpanDecision.self, from: data), decoder.decode(InferenceScores.self, from: data))
    }
}

extension Ollama {
    func extract(model: String, question: String, scope: String, candidates: [Evidence]) async throws -> Finding {
        var result = Finding(question: question, scope: scope, answer: Self.refusal, sources: [])
        guard !candidates.isEmpty else {
            result.checks = [.init(question: question, candidates: 0, rank: nil, margin: nil,
                                   scores: nil, agreement: false, accepted: false)]
            return result
        }
        let draft = try await proposeSpan(model: model, question: question, scope: scope, candidates: candidates)
        let proposal = draft.direct == true ? draft.answer : ""
        let (decision, scores) = try await CrossEncoder.verifier.verify(question, candidates: candidates, proposal: proposal)
        guard candidates.prefix(4).indices.contains(decision.index) else { throw LocalError("Invalid verification source.") }
        let source = candidates[decision.index]
        let accepted = !decision.answer.isEmpty && decision.answer == decision.span &&
            source.quote.prefix(1800).range(of: decision.answer, options: .literal) != nil
        if accepted {
            result = Finding(question: question, scope: scope, answer: decision.answer, sources: [source], direct: true)
        }
        result.checks = [.init(question: question, candidates: candidates.count, rank: decision.index + 1,
                               margin: decision.margin, scores: scores,
                               agreement: decision.generated == true && decision.extracted == true,
                               accepted: accepted, confidence: decision.confidence, explanation: decision.reason)]
        return result
    }
}
