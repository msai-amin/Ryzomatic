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
    var audit: [String]? = nil
    var category: String?
    var signals: ConfidenceSignals?
    var origin: CitationOrigin?
    var reviewSources: [Evidence]? = nil
    var reason: String {
        if let explanation { return explanation }
        if candidates == 0 { return "No passages retrieved" }
        if accepted { return agreement ? "Exact span confirmed" : "Independent reader span only" }
        return scores?.verdict == "Contradicted" ? "Possible false premise or conflict" : "No sufficiently confident span"
    }
}

struct ConfidenceSignals: Codable, Equatable {
    let answerability, relevance, support, opposition: Double?
}

struct SpanDecision: Decodable {
    struct Alternative: Decodable { let index: Int; let span: String }
    let second: Int?
    let counterpoint: Int?
    let audit: [String]?
    let category: String
    let alternatives: [Alternative]?
    let index: Int
    let answer, span, reason: String
    let confidence: Double
    let generated, extracted: Bool?
    let answerability, relevance, support, opposition: Double?
    let margin: Double
}

extension CrossEncoder {
    func assess(_ rows: [Project.Insight]) throws -> [Project.Insight] {
        try rows.flatMap { row -> [Project.Insight] in
            guard !row.sources.isEmpty else { return [row] }
            let claim = row.text.replacing(#/\[@[^\]]+\]/#, with: "")
            let parts = claim.replacing(#/;\s+|,\s+(?:but|whereas|while)\s+/#, with: "\n").split(separator: "\n")
            return try parts.map { part in
                let unit = String(part)
                let scores = try row.sources.map { try classify(unit, evidence: $0.quote, scientific: true) }
                let labels = Set(scores.map(\.verdict))
                let label = labels.contains("Supported") && labels.contains("Contradicted") ? "Conflicting studies" :
                    scores.max { max($0.contradiction,$0.entailment) < max($1.contradiction,$1.entailment) }!.verdict
                let flags = Integrity.issues(unit, row.sources.map(\.quote).joined(separator: " "))
                let heading = [Integrity.section(unit), label, row.title] + flags
                return Project.Insight(title: heading.joined(separator: " · "), text: unit, sources: row.sources)
            }


        }
    }

    func classify(_ claim: String, evidence: String, scientific: Bool = false) throws -> InferenceScores {
        let payload = try JSONSerialization.data(withJSONObject: ["strict30": Ollama.strict30, "strict29": Ollama.strict29, "strict28": Ollama.strict28, "scientific": scientific, "claim": String(claim.prefix(800)), "text": String(evidence.prefix(1800))])
        return try JSONDecoder().decode(InferenceScores.self, from: exchange(payload))
    }

    func preflight(_ query: String, _ candidates: [Evidence], strict27: Bool) throws -> [String] {
        let payload: [String:Any] = ["screen":true, "strict30": Ollama.strict30, "strict29": Ollama.strict29, "strict28":Ollama.strict28, "strict27":strict27, "query":String(query.prefix(800)),
                                     "texts":candidates.prefix(10).map { String($0.quote.prefix(1800)) }]
        return try JSONDecoder().decode([String].self,from:exchange(JSONSerialization.data(withJSONObject:payload)))
    }

    func verify(_ question: String, candidates: [Evidence], proposal: String, strict27: Bool = false) throws -> (SpanDecision, InferenceScores) {
        let payload: [String:Any] = ["query": String(question.prefix(800)), "proposed": proposal, "strict30": Ollama.strict30, "strict29": Ollama.strict29, "strict28":Ollama.strict28, "strict27":strict27,
                                      "books": candidates.prefix(10).map { $0.book.uuidString },
                                      "academic": candidates.prefix(10).map { ["PDFKit","OCR"].contains($0.origin?.method ?? "") },
                                      "digests": candidates.prefix(10).map { $0.origin?.digest ?? "" },
                                      "texts": candidates.prefix(10).map { String($0.quote.prefix(1800)) }]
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
                                   scores: nil, agreement: false, accepted: false, category: "Insufficient")]
            return result
        }
        let strict27 = Self.strict28 || Self.strict && UserDefaults.standard.bool(forKey: "strictAcademic27")
        let reasons = try await CrossEncoder.verifier.preflight(question, candidates, strict27: strict27)
        guard reasons.count == min(candidates.count, 10) else { throw LocalError("Incomplete premise check.") }
        let admissible = zip(candidates,reasons).compactMap { $1.isEmpty ? $0 : nil }
        let draft = try await proposeSpan(model: model, question: question, scope: scope, candidates: admissible)
        let proposal = draft.direct == true ? draft.answer : ""
        let (decision, scores) = try await CrossEncoder.verifier.verify(question, candidates: candidates,
                                                                      proposal: proposal, strict27: strict27)
        guard candidates.prefix(10).indices.contains(decision.index) else { throw LocalError("Invalid verification source.") }
        var source = candidates[decision.index]
        if source.origin != nil && !decision.answer.isEmpty { source.mark(decision.answer, question:question) }
        let ambiguousAnchor = Self.strict28 && source.origin != nil && !decision.answer.isEmpty && source.literalRange == nil
        let accepted = !ambiguousAnchor && !decision.answer.isEmpty && decision.answer == decision.span &&
            source.quote.prefix(1800).range(of: decision.answer, options: .literal) != nil
        if accepted {
            var sources = [source]
            if decision.category == "Corrected" || decision.category == "Verified" {
                guard let second = decision.second, candidates.prefix(10).indices.contains(second),
                      candidates[second].book != source.book,
                      let firstHash=source.origin?.digest, let secondHash=candidates[second].origin?.digest,
                      !firstHash.isEmpty, !secondHash.isEmpty, firstHash != secondHash,
                      candidates[second].quote.contains(decision.answer) else { return result }
                var corroboration = candidates[second]
                corroboration.mark(decision.answer, question:question)
                if Self.strict30 && corroboration.literalRange == nil {
                    result.checks = [.init(question: question, candidates: candidates.count, rank: second + 1,
                        margin: decision.margin, scores: scores, agreement: false, accepted: false,
                        explanation: "The corroborating passage has no unique answer location.",
                        audit: decision.audit, category: "Insufficient evidence", origin: corroboration.origin,
                        reviewSources: [source, corroboration])]
                    return result
                }
                sources.append(corroboration)
            }
            let label = decision.category == "Qualified" ? "Possible outcome: " : decision.category == "Corrected" ? "Correction: " : ""
            result = Finding(question: question, scope: scope, answer: label + decision.answer, sources: sources, direct: true)
        }
        var reason = ambiguousAnchor ? "Answer repeated without a unique source location" : decision.reason
        for alternative in decision.alternatives ?? [] where candidates.prefix(10).indices.contains(alternative.index) {
            let e = candidates[alternative.index]
            if e.quote.contains(alternative.span) {
                reason += " · p. \(e.page+1): \(alternative.span.prefix(120))"
            }
        }
        let signals = ConfidenceSignals(answerability: decision.answerability, relevance: decision.relevance,
                                        support: decision.support, opposition: decision.opposition)
        // A rejected premise may have evidence against it, never evidence for an answer.
        var review: [Evidence]?
        if strict27 && !accepted && ["Contradicted", "Ambiguous"].contains(decision.category) {
            var indices = [decision.index]
            if let other = decision.counterpoint { indices.append(other) }
            indices += decision.alternatives?.map(\.index) ?? []
            var seen = Set<Int>()
            review = indices.filter { candidates.prefix(10).indices.contains($0) && seen.insert($0).inserted }
                .map { candidates[$0] }
        }
        var outcome = ambiguousAnchor ? "Ambiguous" : decision.category
        if Self.strict30 {
            if !accepted && outcome != "Contradicted" { outcome = "Insufficient evidence" }
            if outcome == "Corrected" { outcome = "Contradicted" }
        }
        result.checks = [.init(question: question, candidates: candidates.count, rank: decision.index + 1,
                               margin: decision.margin, scores: scores,
                               agreement: decision.generated == true && decision.extracted == true,
                               accepted: accepted, confidence: !accepted || decision.category == "Corrected" ? nil : decision.confidence, explanation: reason,
                               audit: decision.audit, category: outcome, signals: signals, origin: source.origin,
                               reviewSources: review)]
        return result
    }
}
