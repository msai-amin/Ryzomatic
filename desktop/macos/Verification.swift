import Foundation
import NaturalLanguage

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
    var corroboratingSources: [Evidence]? = nil
    var comparison:TrialComparison.Report? = nil
    var comparisonLinks:[TrialLink]? = nil
    var reconstruction:TrialReconstruction? = nil
    var studyScope:TrialReconstruction? = nil
    var cohort:TrialReconstruction? = nil
    var statistics:TrialReconstruction? = nil
    var canExpand: Bool? = nil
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

// Match the head of a count phrase, not a noun elsewhere in the sentence.
// Keep specific roles distinct: an author is not necessarily a rater.
struct CountEntity {
    let name:String
    private static let people:Set<String>=["annotator","participant","evaluator","speaker","author","patient","worker","user","person"]
    private static let objects:Set<String>=["sample","example","sentence","document","item","image","tweet","character","word","token","table","question","record","pair","report","task","model","layer","parameter","feature","article","dataset","language","trial","response","rating","label","instance","observation","review","experiment","evaluation","gpu","class","group"]
    private static func head(_ phrase:Substring) -> String? {
        let words=phrase.prefix(80).split(whereSeparator:{ !$0.isLetter })
        for (i,word) in words.prefix(5).enumerated() {
            if ["of","on","and","for","by","with","from","in","were","was","per","to"].contains(word) { break }
            let key=word=="classes" ? "class" : String(word.dropLast(word.hasSuffix("s") ? 1 : 0))
            if key=="human", let next=words.dropFirst(i+1).first,
               ["annotators","reviewers","evaluators","judges","ratings","evaluation","evaluations","subjects","raters"].contains(next) { continue }
            switch key {
            case "human","people","individual":return "person"
            case "subject","volunteer":return "participant"
            case "judge","rater","assessor","reviewer":return "evaluator"
            case "annotator","speaker","user","patient","worker","participant","author":return key
            case "training","test","validation","unique","distinct","different","total","random","such","additional":continue
            default:
                if Self.objects.contains(key) {
                    if !word.hasSuffix("s"), i+1<words.count, words[i+1].hasSuffix("s") { continue }
                    return key
                }
            }
        }
        return nil
    }
    init?(_ question:String) {
        guard let intro=question.lowercased().firstMatch(of:#/\b(?:how many|number of)\s+(?:of (?:the )?)?([^?.,;]+)/#),
              let value=Self.head(intro.1) else { return nil }
        name=value
    }
    func supports(_ number:Substring,in text:String) -> Bool {
        let prefix=text[..<number.startIndex].suffix(65)
        let tail=text[number.endIndex...].prefix(80)
        if tail.contains(#/^\s*(?:%|percent\b|per cent\b)/#) { return false }
        let local=tail.prefix(while:{ !",.;:!?()".contains($0) && !$0.isNumber })
        let label=prefix.firstMatch(of:#/([\p{L} -]+?)\s*(?:[:=(]|(?:was|were|totaled|numbered))\s*$/#)
        guard let noun=Self.head(local) ?? label.flatMap({Self.head($0.1)}) else { return false }
        return name==noun || (name=="person" && Self.people.contains(noun))
    }
    static func occurrences(_ number:String,in text:String) -> [Substring] {
        text.matches(of:#/\b\d+(?:,\d{3})*(?:\.\d+)?(?!\w|[.,]\d)/#)
            .filter { $0.output==number }
            .map(\.output)
    }
    func matches(_ number:String,in text:String) -> Bool {
        let values=Self.occurrences(number,in:text)
        return !values.isEmpty && values.allSatisfy { supports($0,in:text) }
    }
}

enum AnswerBoundary {
    static func fullTextCandidate(_ question:String) -> Bool {
        question.lowercased().contains(#/^(?:how many layers|(?:which|what) features)\b/#)
    }

    static func fullTextPhrase(_ answer:String, question:String, quote:String) -> String? {
        guard fullTextCandidate(question), !answer.isEmpty,
              quote.components(separatedBy:answer).count==2,
              let hit=quote.range(of:answer,options:.literal),
              hit.lowerBound==quote.startIndex || !quote[quote.index(before:hit.lowerBound)].isLetter &&
                  !quote[quote.index(before:hit.lowerBound)].isNumber else { return nil }
        if question.lowercased().hasPrefix("how many layers") {
            guard answer.wholeMatch(of:#/(?:[1-9]\d*|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)/#) != nil,
                  let suffix=quote[hit.upperBound...].prefixMatch(of:#/ (?:[A-Z][A-Z0-9-]+ |hidden |recurrent |convolutional |attention )?layers?\b/#)
            else { return nil }
            return answer+suffix.output
        }
        guard let list=answer.wholeMatch(of:#/([^\n.;]+) as features/#),
              list.1.contains(",") || list.1.contains(" and "),
              quote[..<hit.lowerBound].suffix(32).contains(#/\b(?:extracted|used|selected|included|employed) $/#)
        else { return nil }
        return String(list.1)
    }

    static func eligible(_ question:String) -> Bool {
        question.lowercased().hasPrefix("which ")
    }

    static func phrase(_ answer:String, question:String, quote:String) -> String? {
        if let span=fullTextPhrase(answer,question:question,quote:quote) { return span }
        guard eligible(question), !answer.isEmpty else { return nil }
        let query=question.split(separator:" ").dropFirst()
        // A short label can recur even when the complete measurement is unique.
        if let head=query.first, head.count>=2, head.allSatisfy(\.isUppercase),
           let noun=query.dropFirst().first, noun.hasSuffix("s"),
           answer.allSatisfy({ $0.isLetter || $0.isNumber }) {
            let phrase=answer+" "+head+" "+noun
            if quote.components(separatedBy:phrase).count==2,
               let range=quote.range(of:phrase,options:.literal),
               range.lowerBound==quote.startIndex || quote[quote.index(before:range.lowerBound)].isWhitespace,
               range.upperBound==quote.endIndex || !quote[range.upperBound].isLetter { return phrase }
        }
        guard quote.components(separatedBy:answer).count==2,
              let hit=quote.range(of:answer,options:.literal),
              hit.lowerBound==quote.startIndex || !quote[quote.index(before:hit.lowerBound)].isLetter else { return nil }
        let tail=quote[hit.upperBound...]
        // Omit a redundant initialism only when the literal expansion names the method.
        if let match=answer.wholeMatch(of:#/([A-Za-z]+(?: [A-Za-z]+){2,}) \(([A-Z]{3,})\)/#),
           match.1.split(separator:" ").compactMap(\.first).map(String.init).joined()==match.2,
           question.lowercased().hasPrefix("which method "), tail.hasPrefix(" method ") {
            return String(match.1)
        }
        // Complete the requested noun, never synthesize or bridge missing words.
        guard let head=query.first, !answer.contains("\n"), answer.split(separator:" ").count<=5,
              !answer.lowercased().hasSuffix(head.lowercased()),
              let next=tail.prefixMatch(of:#/ ([A-Za-z]+)(?: ([A-Za-z]+))?/#) else { return nil }
        let word=next.1.lowercased()
        if word==head.lowercased(),
           (word.hasSuffix("s") || word.hasSuffix("tion") ||
            (word.hasSuffix("ing") && query.dropFirst().first?.lowercased()=="method")) {
            return answer+" "+next.1
        }
        return nil
    }

    static func refine(_ original:Finding) async throws -> Finding {
        guard original.direct==true, original.sources.count==1, var source=original.sources.first,
              source.origin?.cells?.isEmpty != false, var check=original.checks?.first,
              original.checks?.count==1, check.accepted,
              let phrase=phrase(original.answer,question:original.question,quote:source.quote),
              source.quote.prefix(1800).range(of:phrase,options:.literal) != nil else { return original }
        let priorRange=source.literalRange
        source.mark(phrase,question:original.question)
        if let priorRange, source.literalRange?.location != priorRange.location { return original }
        guard source.literalRange != nil,
              try await EvidenceRelation.rejection(original.question,answer:phrase,passage:source.quote)==nil else { return original }
        check.audit=(check.audit ?? [])+["Adjusted literal boundary from: "+original.answer]
        check.confidence=nil
        return Finding(id:original.id,question:original.question,scope:original.scope,answer:phrase,
                       sources:[source],direct:true,checks:[check])
    }
}

// These questions need a relation, not just a shared term or an isolated score.
enum ScientificClaim {
    case comparison(target:String, metric:String?)
    case automatic(subject:String, verb:String, object:String)

    init?(_ question:String) {
        let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
            .replacing(#/[?.]+$/#,with:"")
        if let match=q.firstMatch(of:#/^how (?:do|does|did|would|will|can)\b.+?\bcompare (?:with|to|against) (.+)$/#) {
            let metric=q.firstMatch(of:#/\b(?:accuracy|precision|recall|latency|runtime|speed|cost|memory|throughput|error rate)\b/#)
            self = .comparison(target:String(match.1),metric:metric.map{String($0.output)})
        } else if let match=q.firstMatch(of:#/^(?:does|do|did|can|will) (.+?) automatically ([a-z]+) (.+)$/#) {
            self = .automatic(subject:String(match.1),verb:String(match.2),object:String(match.3))
        } else { return nil }
    }

    private func local(_ answer:String, in passage:String) -> String? {
        let text=passage.lowercased(), span=answer.lowercased()
        let split=#/(?:[.!?;]\s+|,\s+(?:whereas|but|while)\s+)/#
        guard !span.isEmpty, !span.contains(split), let at=text.range(of:span) else { return nil }
        let start=text[..<at.lowerBound].matches(of:split).last?.range.upperBound ?? text.startIndex
        let end=text[at.upperBound...].firstMatch(of:split)?.range.lowerBound ?? text.endIndex
        return String(text[start..<end])
    }

    private func outcome(_ target:String, in evidence:String) -> Bool {
        let best=#/\b(?:state[ -]of[ -]the[ -]art|sota|(?:previous|prior|published) best)\b/#
        if target.contains(best) && !evidence.contains(best) { return false }
        let names=Finding.keywords(target).subtracting(["other","methods","models","results","previous","approaches","existing","systems"])
        if !target.contains(best) && !names.isEmpty && names.isDisjoint(with:Finding.keywords(evidence)) {
            return false
        }
        let paired=evidence.contains(#/\d+(?:\.\d+)?%?\s*(?:vs\.?|versus|against|compared (?:with|to))\s*\d/#)
        let relative=evidence.contains(#/\b(?:outperform\w*|underperform\w*|surpass\w*|match(?:es|ed)?|exceed\w*|lag(?:ged|s)? behind|on par with|no (?:significant )?difference|as (?:good|fast|accurate) as)\b/#)
        let direction=evidence.contains(#/\b(?:better|worse|higher|lower|faster|slower|superior|inferior|comparable|similar|equivalent|improv\w*|reduc\w*|increas\w*)\b/#)
        let reference=evidence.contains(#/\b(?:than|over|relative to|compared (?:with|to|against)|versus|vs|(?:comparable|similar|equivalent|superior|inferior) (?:with|to))\b/#)
        return paired || relative || (direction && reference)
    }

    func rejection(answer:String, passage:String) async throws -> String? {
        guard !answer.isEmpty else { return nil }
        guard let evidence=local(answer,in:passage) else { return "No single cited statement supports the relation." }
        switch self {
        case let .comparison(target,metric):
            if let metric,!evidence.contains(metric) { return "The comparison concerns a different measure." }
            return outcome(target,in:evidence) ? nil : "The cited statement does not report an outcome against the requested comparator."
        case let .automatic(subject,verb,object):
            let action=verb.replacing(#/(?:ise|ize|e)$/#,with:"")
            let terms=Finding.keywords(object).subtracting(["automatically"])
            let words=Finding.keywords(evidence)
            guard evidence.contains(#/\b(?:automatic(?:ally)?|automated|manual(?:ly)?)\b/#),
                  !terms.isEmpty, terms.isSubset(of:words), words.contains(where:{$0.hasPrefix(action)}) else {
                return "The cited statement does not establish automation of the requested action and object."
            }
            // Entailment of the whole proposition tests attribution as well as
            // the predicate. Neutral evidence is not a negative answer.
            let negative=evidence.contains(#/\b(?:not|never|manually|manual)\b/#)
            if negative && !answer.lowercased().contains(#/\b(?:not|never|manually|manual)\b/#) {
                return "The excerpt omits the qualification about manual operation."
            }
            let hypothesis=subject+(negative ? " does not" : " does")+" automatically "+verb+" "+object+"."
            let score=try await CrossEncoder.verifier.classify(hypothesis,evidence:evidence,scientific:true)
            return score.verdict=="Supported" ? nil : "The source does not entail the requested automation claim."
        }
    }
}

// A matching entity is not necessarily evidence for the relation being asked
// about. Check the local claim, not unrelated sentences in the same passage.
enum AnswerRole {
    case data, language, genre, identity, requirement, definition
    private static let languageNames:Set<String> = {
        let locale=Locale(identifier:"en")
        return Set(Locale.LanguageCode.isoLanguageCodes.compactMap {
            locale.localizedString(forLanguageCode:$0.identifier)?.lowercased()
        })
    }()

    init?(_ question:String) {
        let q=question.lowercased()
        if q.contains(#/^how (?:much|many)\b.*\b(?:required|needed|necessary)\b/#) { self = .requirement }
        else if q.contains(#/^(?:which|what) (?:text )?genres?\b/#) { self = .genre }
        else if q.contains(#/^(?:which|what) languages?\b/#) && !q.contains(#/\blanguages? (?:models?|pairs?|families)\b/#) { self = .language }
        else if q.contains(#/^(?:which|what(?: is| are)?) (?:the |their )?(?:datasets?|data sets?|corpora|corpus)\b/#) { self = .data }
        else if q.contains(#/^(?:what is|which|what) (?:the |their )?(?:baseline )?(?:model|classifier|system)\b/#) { self = .identity }
        else if q.hasPrefix("what is ") { self = .definition }
        else { return nil }
    }

    func mismatch(_ span:String, claim:String) -> String? {
        switch self {
        case .requirement:
            guard claim.contains(#/\b(?:requir\w*|need\w*|necessary|minimum|at least|must)\b/#),
                  !claim.contains(#/\b(?:not|never) (?:required|needed|necessary)\b/#) else {
                return "An observed quantity does not establish a requirement."
            }
        case .definition, .identity:
            if span.contains(#/^(?:capable of|able to|designed to|can |allows? |reduces? |increases? |improves? |achieves? |outperforms? |used (?:for|to) )/#) {
                return "A capability or effect does not identify or define the subject."
            }
        case .language:
            if span.contains(#/^(?:(?:a|the|one|two|several|many|different|multiple|common|same|shared|various|other|source|target|low.resource) )*languages?(\(s\))?$/#) {
                return "The cited phrase does not name a language."
            }
        case .genre:
            let parts=span.split(separator:#/\s*(?:,| and | or |\/)\s*/#)
            if !parts.isEmpty && parts.allSatisfy({ Self.languageNames.contains(String($0)) }) {
                return "Language names do not establish text genres."
            }
        case .data:
            if span.contains(#/^(?:(?:typical|standard|longitudinal|large|different|various|multiple|several|real.world|training|test|evaluation|validation|public|available|private|two|three) )*(?:distributions?|corpora|corpus|datasets?|data sets?|tasks?)$/#) {
                return "The phrase does not distinguish a dataset or source."
            }
            if claim.contains(#/\btasks?\s*(?:,|:|such as|namely|including)/#),
               span.contains(#/\b(?:classification|prediction|analysis|tagging|recognition|translation|detection)\b/#),
               !span.contains(#/\b(?:dataset|corpus|benchmark|shared task)\b/#) {
                return "The passage identifies tasks rather than evaluation data."
            }
        }
        return nil
    }
}

// A short extracted phrase is not by itself a yes/no answer. Bind the
// comparator before testing a declarative hypothesis against the local clause.
enum PolarPremise {
    static func rejection(_ question:String, answer:String, passage:String) async throws -> String? {
        guard ResearchFacet.isPolar(question), !answer.isEmpty else { return nil }
        let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines).replacing(#/[?.]+$/#,with:"")
        let text=passage.lowercased(), span=answer.lowercased()
        let boundary=#/(?:[.!?;]\s+|,\s+(?:whereas|while|but)\s+)/#
        guard !span.contains(boundary), let hit=text.range(of:span) else {
            return "No single cited statement establishes the premise."
        }
        let start=text[..<hit.lowerBound].matches(of:boundary).last?.range.upperBound ?? text.startIndex
        let end=text[hit.upperBound...].firstMatch(of:boundary)?.range.lowerBound ?? text.endIndex
        let local=String(text[start..<end])
        if let comparison=q.firstMatch(of:#/\b(?:than|versus|compared (?:to|with)|outperform(?:s|ed)?) (.+)$/#) {
            let target=comparison.1.split(separator:#/ (?:on|in|for|when|with respect to) /#).first
            let generic:Set<String>=["a","an","the","their","our","regular","standard","conventional","model","models","system","systems","method","methods","approach","approaches"]
            let names=Set((target ?? comparison.1).split(whereSeparator:{ !$0.isLetter && !$0.isNumber }).map(String.init)).subtracting(generic)
            let references=local.matches(of:#/\b(?:than|versus|vs\.?|compared (?:to|with)|relative to|against|outperform(?:s|ed)?) ([^,;:.]+)/#)
            guard references.contains(where:{ match in
                let object=match.1.split(separator:#/ (?:on|in|for|when|while|using|with|and) /#).first ?? match.1
                let words=Set(object.split(whereSeparator:{ !$0.isLetter && !$0.isNumber }).map(String.init))
                return !names.isEmpty && names.isSubset(of:words)
            }) else { return "The comparison does not identify the requested reference." }
        }
        if q.contains(#/\b(?:decidable|undecidable|decidability)\b/#),
           !local.contains(#/\b(?:decidable|undecidable|decidability|decision procedure)\b/#) {
            return "The source does not establish decidability."
        }
        let hypothesis:String
        if let m=q.firstMatch(of:#/^(do|does|did|can|could|will|would|should) (.+?) (use|have|take|train|require|show|support|include|compare|outperform|improve|perform|provide|need|work|generate|give|achieve|reduce|increase|report|apply|contain|test|evaluate|rely|depend|allow|address|consider|demonstrate|result|lead|run|make|find|collect|extend|differ|predict|generalize|scale)\b(.*)$/#) {
            if m.3=="use" && !local.contains(#/\b(?:us(?:e[sd]?|ing)|employ(?:s|ed|ing)?|utili[sz](?:e[sd]?|ing)|rel(?:y|ies|ied) on|without)\b/#) {
                return "A mention does not establish use by the subject."
            }
            if q.contains(#/\b(?:training time|time to train|train faster|train slower)\b/#),
               !local.contains(#/\b(?:train(?:s|ed|ing)?|optimization)\b/#) {
                return "The comparison does not identify training as the measured operation."
            }
            hypothesis="\(m.2) \(m.1) \(m.3)\(m.4)."
        } else if let m=q.firstMatch(of:#/^(is|are|was|were) (.+?) ((?:more|less|faster|slower|larger|smaller|better|worse|higher|lower|able|capable|available|publicly|trained|tested|evaluated|based|used|decidable|undecidable|open|effective|possible|necessary|sufficient|significant|different|similar)\b.*)$/#) {
            hypothesis="\(m.2) \(m.1) \(m.3)."
        } else { return nil }
        let score=try await CrossEncoder.verifier.classify(hypothesis,evidence:local,scientific:true)
        if score.verdict=="Supported" { return nil }
        if score.verdict=="Contradicted", span.contains(#/\b(?:not|no|never|cannot|without)\b/#) { return nil }
        return "The cited statement does not establish the requested yes/no claim."
    }
}

// Keep definitions and findings independently navigable. A link is not a
// second observation or an independent vote for the reported direction.
struct TrialLink:Codable,Equatable {
    let result:Evidence
    let definitions:[Evidence]
}

struct TrialGlossary {
    struct Definition {
        let role:String
        let sources:[Evidence]
    }
    let book:UUID
    let digest:String
    private var names=[String:Definition]()
    private var pattern:NSRegularExpression?

    // Only use an explicit parenthetical initialism. Do not guess a
    // synonym from a shared prefix, dose, nearby number or order of arms.
    static func expansion(before text:Substring,short:String) -> String? {
        let words=text.suffix(150).lowercased().split { !$0.isLetter && !$0.isNumber }
        // Preserve the literal key ("A-B" is not "AB") while checking
        // initials against all words of a hyphenated definition.
        let letters=Array(short.lowercased().filter { $0 != "-" })
        guard !letters.isEmpty else { return nil }
        var i=letters.count
        for index in words.indices.reversed() {
            let word=words[index]
            if word.first==letters[i-1] { i-=1 }
            else if !["of","the","for","and","in","to"].contains(word) { return nil }
            if i==0 { return words[index...].joined(separator:" ") }
        }
        return nil
    }
    init?(frame:TrialComparison,rows:[Evidence]) throws {
        guard let head=rows.first,let hash=head.origin?.digest,!hash.isEmpty,
              rows.allSatisfy({ $0.book==head.book && $0.origin?.digest==hash }) else { return nil }
        book=head.book
        digest=hash
        let roles=[frame.intervention,frame.comparator,frame.outcome]
        var senses=[String:Set<String>](),proofs=[String:Evidence]()
        var groups=[String:[(String,Evidence)]]()
        var outcomes=[String:[(String,Evidence)]]()
        var procedures=[String:[Evidence]]()
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        for row in rows where Self.allowed(row) {
            try Task.checkCancellation()
            guard row.quote.contains("(") || row.quote.contains(":") ||
                  row.quote.lowercased().contains(#/\b(?:received|assigned|given|primary|secondary|irrigated|treated|injected|stimulated|trained)\b/#) else { continue }
            tokenizer.string=row.quote
            for range in tokenizer.tokens(for:row.quote.startIndex..<row.quote.endIndex) {
                let literal=String(row.quote[range]).trimmingCharacters(in:.whitespacesAndNewlines)
                guard literal.count<=700,literal.hasSuffix("."),!literal.contains(where:\.isNewline),
                      !PolarEvidence.nonAssertion(literal) else { continue }
                var source=row
                source.mark(literal,question:"")
                guard source.literalRange != nil else { continue }
                for m in literal.matches(of:#/ \((?:abbreviated (?:as )?)?([A-Z][A-Z0-9]{1,7}|[A-Z][A-Z0-9]{0,4}-[A-Z][A-Z0-9]{0,4})(s?)\)/#) {
                    let key=String(m.1)+m.2
                    guard let name=Self.expansion(before:literal[..<m.range.lowerBound],short:String(m.1)),
                          m.2.isEmpty || name.hasSuffix("s") else { continue }
                    senses[key,default:[]].insert(name)
                    if proofs[key]==nil { proofs[key]=source }
                }
                // Some Methods sections put the short form first. Require
                // initials for the whole parenthesis, not a matching suffix.
                for m in literal.matches(of:#/(?:^|[^\w-])([A-Z][A-Z0-9]{1,7}|[A-Z][A-Z0-9]{0,4}-[A-Z][A-Z0-9]{0,4}) \(([\p{L}][\p{L} -]{2,100})\)/#) {
                    let key=String(m.1)
                    let full=m.2.lowercased().split { !$0.isLetter }.joined(separator:" ")
                    guard Self.expansion(before:m.2,short:key)==full else { continue }
                    senses[key,default:[]].insert(full)
                    if proofs[key]==nil { proofs[key]=source }
                }
                let statement=String(literal.dropLast())
                // A definition list is usable only for entries whose
                // entire expansion has the stated initials.
                if statement.contains(";"),statement.contains(":") {
                    for item in statement.split(separator:";") {
                        guard let m=item.wholeMatch(of:#/\s*([A-Z][A-Z0-9]{1,7}|[A-Z][A-Z0-9]{0,4}-[A-Z][A-Z0-9]{0,4}):\s+([\p{L}][\p{L} -]{2,100})/#) else { continue }
                        let key=String(m.1),name=m.2.lowercased().split { !$0.isLetter }.joined(separator:" ")
                        guard Self.expansion(before:m.2,short:key)==name else { continue }
                        senses[key,default:[]].insert(name)
                        if proofs[key]==nil { proofs[key]=source }
                    }
                }
                if let m=statement.wholeMatch(of:#/(?i)^(?:the |our )?((?:primary|secondary) (?:outcome|endpoint)) (?:was defined as|was measured as|was|is) (.+)/#) {
                    outcomes[m.1.lowercased(),default:[]].append((String(m.2),source))
                }
                if let m=statement.firstMatch(of:#/(?i)^(?:the )?((?:group|arm) [a-z0-9]{1,4}) \(([^()]+)\): /#) {
                    groups[m.1.lowercased(),default:[]].append((String(m.2),source))
                }
                // A shared procedure is not a new treatment name. Require
                // both requested arms as complete list items and an
                // independent, explicit arm heading for the longer name.
                if let m=statement.wholeMatch(of:#/(?i)[\p{L} -]{1,80} (?:were|was) (irrigated|treated|injected|stimulated|trained) with (.+)/#) {
                    let items=m.2.lowercased().split(separator:#/,\s*(?:and )?| and /#).map(String.init)
                    let proceduresByVerb=["irrigated":"irrigation","treated":"treatment","injected":"injection",
                                          "stimulated":"stimulation","trained":"training"]
                    if let kind=proceduresByVerb[m.1.lowercased()],(2...4).contains(items.count),
                       Set(items).count==items.count,roles.prefix(2).allSatisfy({ role in
                           items.contains(role) && items.filter { $0.contains(role) }.count==1
                       }),
                       !statement.lowercased().contains(#/\b(?:not|never|except|previously|neither|without|combined|combination|together|followed by)\b/#) {
                        procedures[kind,default:[]].append(source)
                    }
                }
                // Generic arm labels have no meaning without an explicit
                // assignment. Never infer "control" from placebo alone.
                if let m=statement.wholeMatch(of:#/(?i:(?:participants in |patients in )?(?:the )?((?:intervention|treatment|control) (?:group|arm)) received (.+?),? (?:while|whereas|and) (?:those in |participants in |patients in )?(?:the )?((?:intervention|treatment|control) (?:group|arm)) received (.+))/#) {
                    groups[m.1.lowercased(),default:[]].append((String(m.2),source))
                    groups[m.3.lowercased(),default:[]].append((String(m.4),source))
                } else if let m=statement.wholeMatch(of:#/(?i:(?:participants in |patients in )?(?:the )?((?:intervention|treatment|control) (?:group|arm)) received (.+))/#) {
                    groups[m.1.lowercased(),default:[]].append((String(m.2),source))
                }
                if let list=statement.wholeMatch(of:#/(?i:(?:participants|patients|subjects) were (?:randomly assigned|randomized|randomised) to (?:receive )?(.+,.+))/#),
                   list.1.contains(#/(?i)\((?:group|arm) /#) {
                    // Resolve each named arm independently, never by its
                    // ordinal position or by dropping an unrequested arm.
                    let items=list.1.replacing(#/(?i),? (?:or|and) /#,with:", ").components(separatedBy:", ")
                    let pairs=items.compactMap {
                        $0.wholeMatch(of:#/(?i)([\p{L}\d][\p{L}\d .\/+-]{0,90}) \(((?:group|arm) [a-z0-9]{1,4})\)/#)
                    }
                    let keys=list.1.matches(of:#/(?i)\(((?:group|arm) [a-z0-9]{1,4})\)/#).map { $0.1.lowercased() }
                    guard (3...6).contains(items.count),pairs.count==items.count,Set(keys).count==items.count,
                          Set(pairs.map { $0.1.lowercased() }).count==items.count,
                          !list.1.contains(#/(?i)\b(?:crossover|factorial|combined|then|either|plus)\b/#) else {
                        for key in keys { groups[key,default:[]].append(("",source)) }
                        continue
                    }
                    for pair in pairs { groups[pair.2.lowercased(),default:[]].append((String(pair.1),source)) }
                } else if let m=statement.wholeMatch(of:#/(?i:(?:participants|patients|subjects) were (?:randomly assigned|randomized|randomised) to (.+?) \(((?:group|arm) [a-z0-9]{1,4})\) (?:or|and) (.+?) \(((?:group|arm) [a-z0-9]{1,4})\))/#) {
                    groups[m.2.lowercased(),default:[]].append((String(m.1),source))
                    groups[m.4.lowercased(),default:[]].append((String(m.3),source))
                }
                for clause in statement.replacing(#/(?:,? (?:and|while|whereas) |; )(?=(?i:group|arm) )/#,with:"\n").split(separator:"\n") {
                    guard let m=clause.wholeMatch(of:#/(?i:(?:participants in |patients in )?(?:the )?((?:group|arm) [a-z0-9]{1,4})(?: \(n ?= ?\d+\))? (?:received|was assigned to|was given) (.+))/#) else { continue }
                    groups[m.1.lowercased(),default:[]].append((String(m.2),source))
                }
            }
        }
        for (key,meanings) in senses {
            guard meanings.count==1,let name=meanings.first,let source=proofs[key] else { continue }
            let spelled=name+" ("+key.lowercased()+")"
            let matches=roles.filter { (" "+$0+" ").contains(" "+name+" ") }
            // A hyphen in the expanded name is a word boundary for
            // initials, not permission to drop a qualifier or change a dose.
            let full=roles.filter { role in
                guard role.contains("-"),!role.contains(where:\.isNumber),
                      let literal=source.answerSpan else { return false }
                let stem=role.replacing(" ("+key.lowercased()+")",with:"")
                return stem.replacing("-",with:" ")==name && literal.lowercased().contains(stem+" ("+key.lowercased()+")")
            }
            if matches.isEmpty,full.count==1,!roles.contains(key.lowercased()) {
                names[key]=Definition(role:full[0],sources:[source])
            } else if full.isEmpty,matches.count==1 && !roles.contains(key.lowercased()) {
                // Only replace the defined phrase. Keep every qualifier in
                // its original position for the final exact role match.
                let term=matches[0].contains(spelled) ? spelled : name
                names[key]=Definition(role:term,sources:[source])
            } else if roles.contains(key.lowercased()) && matches.isEmpty {
                names[name]=Definition(role:key.lowercased(),sources:[source])
            }
        }
        // Match the complete declared endpoint. A visit in Methods
        // constrains the query but must also appear in the result.
        for (label,entries) in outcomes {
            guard !roles.contains(label),let (target,definition)=entries.first,
                  entries.allSatisfy({ $0.0.lowercased()==target.lowercased() }),
                  !TrialMeasurement.unsafeScale(target) else { continue }
            let measure=TrialMeasurement(target)
            guard measure.name==frame.measurement.name,measure.name.count>=3,
                  !["rate","score","change","response","level","outcome"].contains(measure.name),
                  measure.visit==nil || measure.visit==frame.measurement.visit,
                  measure.unit==nil || measure.unit==frame.measurement.unit else { continue }
            names[label]=Definition(role:measure.name,sources:[definition])
        }
        // Resolve group labels through a verified spelling, including
        // a short form defined on another page. Unknown reassignments veto.
        for (label,entries) in groups where !roles.contains(where:{ label==$0 || label==$0+" group" || label==$0+" arm" }) {
            var definitions=[Definition]()
            for (raw,proof) in entries {
                if roles.prefix(2).contains(raw.lowercased()) {
                    definitions.append(Definition(role:raw.lowercased(),sources:[proof]))
                } else if let definition=names[raw],roles.prefix(2).contains(definition.role) {
                    definitions.append(Definition(role:definition.role,sources:definition.sources+[proof]))
                } else if let m=raw.wholeMatch(of:#/(.+) \(([A-Z][A-Z0-9]{1,7})\)/#),
                          let definition=names[String(m.2)],roles.prefix(2).contains(definition.role),
                          definition.role==m.1.lowercased() || definition.role==raw.lowercased() {
                    definitions.append(Definition(role:definition.role,sources:[proof]))
                }
            }
            guard definitions.count==entries.count,Set(definitions.map(\.role)).count==1 else { continue }
            names[label]=definitions.first
        }
        for (procedure,lists) in procedures {
            for role in roles.prefix(2) where role.count>=3 {
                let long=role+" "+procedure
                let other=role==roles[0] ? roles[1] : roles[0]
                func heading(_ label:String) -> Evidence? {
                    let headings=groups.values.filter { $0.contains { $0.0.lowercased()==label } }
                    guard headings.count==1,let entries=headings.first,
                          entries.allSatisfy({ $0.0.lowercased()==label }) else { return nil }
                    return entries.first?.1
                }
                guard !roles.contains(long),let title=heading(long),let opposite=heading(other),
                      let list=lists.first,list != title,list != opposite,title != opposite,
                      names[long]==nil else { continue }
                names[long]=Definition(role:role,sources:[list,title,opposite])
            }
        }
        guard !names.isEmpty else { return nil }
        let alternatives=names.keys.sorted { $0.count==$1.count ? $0<$1 : $0.count>$1.count }.map {
            let escaped=NSRegularExpression.escapedPattern(for:$0)
            return $0.first?.isUppercase==true ? escaped : "(?i:"+escaped+")"
        }
        pattern=try NSRegularExpression(pattern:"(?<![\\w-])(?:"+alternatives.joined(separator:"|")+")(?:-(?i:arm|group))?(?![\\w-])")
    }
    func expand(_ literal:String,in row:Evidence) -> (String,[Evidence])? {
        guard row.book==book,row.origin?.digest==digest,Self.allowed(row),let pattern else { return nil }
        let text=literal as NSString
        let hits=pattern.matches(in:literal,range:NSRange(location:0,length:text.length))
        guard !hits.isEmpty,hits.count<=12 else { return nil }
        let result=NSMutableString(string:literal)
        var sources=[Evidence]()
        for hit in hits.reversed() {
            let word=text.substring(with:hit.range).replacing(#/-(?i:arm|group)$/#,with:"")
            guard let def=names[word] ?? names[word.lowercased()] else { return nil }
            result.replaceCharacters(in:hit.range,with:def.role)
            for source in def.sources where !sources.contains(source) { sources.append(source) }
        }
        guard sources.count<=5 else { return nil }
        return (result as String,sources.sorted { ($0.page,$0.offset ?? 0)<($1.page,$1.offset ?? 0) })
    }
    // Only expose the spellings that survived ambiguity and reassignment
    // checks. A short form alone never identifies a treatment.
    func spellings(for role:String) -> [String:[Evidence]] {
        names.compactMapValues { $0.role==role ? $0.sources : nil }
    }
    static func allowed(_ row:Evidence) -> Bool {
        guard !row.scanned,let offset=row.offset,offset>=0,let origin=row.origin,
              !origin.digest.isEmpty,origin.caption==nil,origin.cells?.isEmpty ?? true else { return false }
        return !origin.section.lowercased().contains(#/\b(?:references|bibliography|figure|table|caption)\b/#)
    }
}

// Normalize notation, never a measured magnitude. Keep the time relation
// (at/after/by/over) as part of the identity, not just the numeric visit.
// An analysis set is not a treatment arm. Match a single, explicitly
// delimited label; never infer it from enrollment or an adjacent sentence.
private enum TrialAnalysis {
    static let label=#/(?i)\b(?:modified[ -](?:intent|intention)[ -]to[ -]treat|mitt|(?:intent|intention)[ -]to[ -]treat|itt|per[ -]protocol|pp|completers|safety population|full analysis set|LOCF|last observation carried forward|observed cases)\b/#

    static func key(_ raw:String) -> String {
        let text=raw.lowercased().replacing("-",with:" ")
        switch text {
        case "intent to treat","intention to treat": return "itt"
        case "modified intent to treat","modified intention to treat": return "mitt"
        case "per protocol": return "pp"
        case "last observation carried forward": return "locf"
        default: return text
        }
    }

    static func split(_ text:String,statement:Bool=false) -> (body:String,set:String)? {
        let hits=text.matches(of:label)
        guard hits.count==1,let hit=hits.first else { return nil }
        let before=String(text[..<hit.range.lowerBound]),after=String(text[hit.range.upperBound...])
        let set=key(String(hit.0))
        guard !["locf","observed cases"].contains(set) else { return nil }
        if statement {
            guard ["in ","in the ","among ","among the "].contains(before),
                  let tail=after.wholeMatch(of:#/(?: population| analysis| cohort| set)?, (.+)/#) else { return nil }
            return (String(tail.1),set)
        }
        if before.hasSuffix(" ("),after==")" { return (String(before.dropLast(2)),set) }
        guard [""," population"," analysis"," cohort"," set"].contains(after),
              let start=before.wholeMatch(of:#/(.+) (?:in|among) (?:the )?/#) else { return nil }
        return (String(start.1),set)
    }
}

struct TrialMeasurement:Equatable {
    let name:String
    let unit:String?
    let visit:String?

    private static func timeWords(_ value:String) -> String {
        value.replacing(#/\b(hours?|hrs?|h|days?|weeks?|wks?|months?|years?|yrs?)\s+(\d+)\b/#) {
            "\($0.2) \($0.1)"
        }.replacing(#/\b(\d+)[ -]?(hours?|hrs?|h|days?|weeks?|wks?|months?|years?|yrs?)\b/#) {
            let token=String($0.2)
            let scale=token.hasPrefix("h") ? "hour" : token.hasPrefix("w") ? "week" :
                token.hasPrefix("y") ? "year" : token.hasPrefix("d") ? "day" : "month"
            return "\($0.1) "+scale
        }
    }
    static func normalized(_ value:String) -> String {
        let text=value.lowercased().split(whereSeparator:\.isWhitespace).joined(separator:" ")
            .replacing("\u{00b5}",with:"u").replacing("\u{03bc}",with:"u")
            .replacing(#/\bmm hg\b/#,with:"mmhg")
            .replacing(#/\b([munp]?g|[mu]?mol)\s*/\s*([munpd]?l)\b/#) { "\($0.1)/\($0.2)" }
        return timeWords(text.replacing(#/(\d)\s*[\u{2013}\u{2014}]\s*(?=\d)/#,with: { String($0.1)+"-" }))
    }
    static func isUnit(_ text:String) -> Bool {
        text.wholeMatch(of:#/(?:mmhg|bpm|cm|mm|kg|%|[munp]?g/[munpd]?l|[mu]?mol/[munpd]?l)/#) != nil
    }
    // Case-sensitive SI prefixes must not silently collapse into milli.
    static func unsafeScale(_ text:String) -> Bool {
        text.contains(#/(?:^|[^A-Za-z])(?:[MNP]g|Mmol|mM|Mm|[munp]?g\s*/\s*[MNPD][Ll]|[mu]?mol\s*/\s*[MNPD][Ll])\b/#)
    }
    init(_ label:String) {
        var text=Self.normalized(label).replacing(#/^the /#,with:"")
        var scale:String?,point:String?
        // Both "endpoint (unit) at week 4" and "endpoint at week 4 (unit)".
        for _ in 0..<2 {
            if point==nil,let m=text.wholeMatch(of:#/(.+) ((?:at|after|by|over|within|from baseline to) \d+(?:-\d+)? (?:hour|day|week|month|year))/#) {
                text=String(m.1);point=String(m.2)
            } else if scale==nil,let m=text.wholeMatch(of:#/(.+) (?:\(([^()]+)\)|in (\S+))/#),
                      let match=m.2 ?? m.3,Self.isUnit(String(match)) {
                text=String(m.1);scale=String(match)
            } else { break }
        }
        name=text
        unit=scale
        visit=point
    }
    // Reversible noun-phrase changes only. Keep statistic, scope and
    // modifiers intact; an event is not its rate or time to occurrence.
    var spellings:Set<String> {
        var forms:Set<String>=[name]
        // Decompose only reversible endpoint phrases. Preserve the complete
        // event, including qualifiers like "first" and "symptomatic".
        if let parts=name.wholeMatch(of:#/(mean |median |absolute |relative |percentage |percent )?change from baseline in ([\p{L}\d-]+(?: [\p{L}\d-]+){0,6})/#) {
            forms.insert(String(parts.1 ?? "")+"change in "+parts.2+" from baseline")
        } else if let parts=name.wholeMatch(of:#/(mean |median |absolute |relative |percentage |percent )?change in ([\p{L}\d-]+(?: [\p{L}\d-]+){0,6}) from baseline/#) {
            forms.insert(String(parts.1 ?? "")+"change from baseline in "+parts.2)
        }
        if let parts=name.wholeMatch(of:#/(time|median time|mean time) (?:to|until) (first|second|confirmed) ([\p{L}-]+(?: [\p{L}-]+){0,4})/#) {
            for link in [" to "," until "] { forms.insert(String(parts.1)+link+parts.2+" "+parts.3) }
        }
        for family in [["length of hospital stay","duration of hospital stay","hospital length of stay"],
                       ["death rate","mortality rate"],["all-cause mortality","mortality from all causes"],
                       ["time to first relapse","time until first relapse"]] where family.contains(name) {
            forms.formUnion(family)
        }
        if let m=name.wholeMatch(of:#/(use|consumption|incidence|prevalence|rate|duration) of ([\p{L}-]+(?: [\p{L}-]+){0,3})/#) {
            forms.insert("\(m.2) \(m.1)")
        } else if let m=name.wholeMatch(of:#/([\p{L}-]+(?: [\p{L}-]+){0,3}) (use|consumption|incidence|prevalence|rate|duration)/#) {
            forms.insert("\(m.2) of \(m.1)")
        }
        return forms
    }
    func matches(_ label:String,pairedUnit:String?,visit external:String?) -> Bool {
        let other=TrialMeasurement(label)
        guard (other.name==name || spellings.contains(other.name)),external==nil || other.visit==nil,
              (external ?? other.visit)==visit else { return false }
        if let pairedUnit,let declared=other.unit,pairedUnit != declared { return false }
        return unit==other.unit || (other.unit==nil && unit==pairedUnit)
    }

    // A substance mentioned as a treatment or an analogy is not necessarily
    // the analyte. Require an adjacent name or an explicit "for/of" link.
    func reviewable(_ passage:String,ordinaryReview:Bool=false) -> Bool {
        let text=Self.normalized(passage)
        if let visit {
            let visits=text.matches(of:#/\b(?:(?:at|after|by|over|within|from baseline to) )?(\d+(?:-\d+)? (?:day|week|month|year|hour))\b/#)
            if ordinaryReview {
                // Show a literal multi-visit excerpt if it includes the
                // requested visit. Never use this rule to bind a result.
                let interval=visit.split(separator:" ").suffix(2).joined(separator:" ")
                guard visits.contains(where:{ $0.1==interval }) else { return false }
            } else {
                guard !visits.isEmpty,visits.allSatisfy({ $0.0==visit }) else { return false }
            }
        }
        if let unit {
            let units=text.matches(of:#/(?:^|[^a-z])((?:mmhg|bpm|cm|mm|kg|[munp]?g/[munpd]?l|[mu]?mol/[munpd]?l)\b|%)/#)
            guard !units.isEmpty,units.allSatisfy({ $0.1==unit }) else { return false }
        }
        if let m=name.wholeMatch(of:#/(.+) (cmax|cmin|tmax|auc)/#) {
            let words=" "+text.replacing("(",with:"").replacing(")",with:"")+" "
            let analyte=String(m.1),metric=String(m.2)
            if words.contains(" \(metric) for ") || words.contains(" \(metric) of ") {
                return words.contains(" \(metric) for \(analyte) ") || words.contains(" \(metric) of \(analyte) ")
            }
            return words.contains(" \(analyte) \(metric) ")
        }
        return true
    }
}

// Explain a local name veto without quoting a blocked passage, proposing a
// replacement for the missing arm, or changing any classification score.
private enum ContrastGap:String {
    case beforeAfter, separateVisits, interaction, postHoc, condition, multipleTests, ranked
    case conflictingOnsets
    var explanation:String {
        switch self {
        case .beforeAfter: return "A change over time does not establish a difference between the requested groups."
        case .separateVisits: return "Each requested visit needs its own matched comparison. A test at a different time cannot be substituted."
        case .interaction: return "A main effect and an interaction test different hypotheses. Neither identifies a missing control group."
        case .postHoc: return "Separate post hoc comparisons cannot establish an effect for a pooled group."
        case .condition: return "A test across conditions cannot establish the requested pairwise contrast."
        case .multipleTests: return "The tests belong to separate outcomes. The requested groups must be identified for the specific outcome."
        case .ranked: return "An effect-size ranking is not an individual test of the requested group difference."
        case .conflictingOnsets: return "The reported onset comparisons point in opposite directions. Check the group labels in the abstract and results."
        }
    }
    static func identify(_ frame:TrialComparison,in source:Evidence) -> Self? {
        guard TrialGlossary.allowed(source),source.quote.count<=4000 else { return nil }
        let endpoint=frame.measurement.name
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        tokenizer.string=source.quote
        var matches=Set<Self>()
        for range in tokenizer.tokens(for:source.quote.startIndex..<source.quote.endIndex) {
            let s=source.quote[range].lowercased()
            guard s.count<=800,!PolarEvidence.nonAssertion(s),!TrialMeasurement.unsafeScale(String(source.quote[range])) else { continue }
            let tests=s.matches(of:#/\bp\s*[=<>]\s*(?:\d+\.?\d*|\.\d+)/#).count
            if endpoint.contains(" and "),endpoint.contains(#/\b(?:hour|day|week|month|year)s?\b/#),
               let prefix=endpoint.firstMatch(of:#/^([\p{L}-]+ [\p{L}-]+) /#),
               s.contains(prefix.1),s.matches(of:#/\b\d+ (?:min|h|hrs?|hours?|days?|weeks?|months?)\b/#).count>=2 {
                matches.insert(.separateVisits)
            }
            if let test=endpoint.firstMatch(of:#/^(.+?) of (?:the )?(.+)$/#),
               s.contains(test.1),s.contains(test.2.replacing(" ",with:"-")),
               s.contains(#/\b(?:increase|decrease|change) of [\d.]+ points\b/#),tests==1 {
                matches.insert(.beforeAfter)
            }
            if let metric=endpoint.wholeMatch(of:#/([\p{L}-]+) condition/#),
               s.contains("condition effect"),s.contains(metric.1+" (p"),tests>=2 { matches.insert(.condition) }
            if s.contains("post hoc"),s.contains("condition"),tests>=2,
               let adjective=endpoint.wholeMatch(of:#/([\p{L}]{3,})iness/#),
               s.contains("felt "+adjective.1+"ier"),s.contains(frame.intervention) { matches.insert(.postHoc) }
            if let change=endpoint.wholeMatch(of:#/[\p{L}-]+ ([\p{L}-]{4,})/#),s.contains(change.1),
               s.contains("effect size"),s.contains("largest"),s.contains("followed by") { matches.insert(.ranked) }
            if let label=endpoint.firstMatch(of:#/^([\p{L}-]+ [\p{L}-]+) (?:on|from) (?:the )?([\p{L}-]+)$/#),
               s.contains(label.1),s.contains(label.2),tests>=2,s.contains(#/\bf\d+,\d+\s*=/#) {
                matches.insert(.multipleTests)
            }
            guard s.contains(endpoint) else { continue }
            if s.contains("anova"),s.contains("interaction"),tests>=2 { matches.insert(.interaction) }
            if s.contains(endpoint+" (from "),tests>=2 { matches.insert(.beforeAfter) }
        }
        return matches.count==1 ? matches.first : nil
    }
}

// A route is part of the arm identity. Only resolve a shared drug in a
// closed two-route contrast; no class, dose or formulation substitutions.
private struct RouteComparison {
    let intervention,comparator,agent,endpoint:String

    private static func split(_ role:String) -> (String,String)? {
        guard let m=role.wholeMatch(of:#/(topical|intravenous|intramuscular|oral|inhaled|intranasal|subcutaneous|intrathecal|epidural|transdermal|rectal|iv|im|i\.v\.|i\.m\.) ([\p{L}][\p{L}-]{2,45})/#) else { return nil }
        let name=String(m.2)
        guard !["administration","delivery","treatment","therapy","injection","infusion","formulation","route","dose","placebo"].contains(name) else { return nil }
        return (canonical(String(m.1)),name)
    }
    private static func canonical(_ route:String) -> String {
        switch route.lowercased() {
        case "iv","i.v.": return "intravenous"
        case "im","i.m.": return "intramuscular"
        default: return route.lowercased()
        }
    }
    init?(_ frame:TrialComparison) {
        guard let a=Self.split(frame.intervention),let b=Self.split(frame.comparator),
              a.0 != b.0,a.1==b.1,frame.measurement.unit==nil,frame.measurement.visit==nil else { return nil }
        intervention=a.0;comparator=b.0;agent=a.1;endpoint=frame.measurement.name
    }
    struct Match {
        let direction:TrialComparison.Direction
        let endpoint,first,second,x,y,test:String
        let forward:Bool
    }
    func match(_ text:String) -> Match? {
        guard let m=text.wholeMatch(of:#/(?i)(?:the )?([\p{L}][\p{L} -]{1,86}?)(?: \((?:primary|secondary) (?:outcome|endpoint)\))? (?:was|were) (?:statistically )?significantly (more|less) frequent (?:among those with|among patients receiving|with|on|in) ([a-z.]+)(?: ([\p{L}-]+))? (?:compared with|than|versus) (?:(?:with|on|in) )?([a-z.]+) ([\p{L}-]+) \(((\d+(?:\.\d+)?)%) (?:vs\.?|versus) ((\d+(?:\.\d+)?)%)[;,] (p\s*([=<])\s*(0?\.\d+))\)\.?/#),
              m.1.lowercased()==endpoint,m.6.lowercased()==agent,
              m.4==nil || m.4?.lowercased()==agent,
              let x=Double(m.8),let y=Double(m.10),x<=100,y<=100,x != y,
              (x>y)==(m.2.lowercased()=="more"),let p=Double(m.13),p>0,p<0.05 || (p==0.05 && m.12=="<")
        else { return nil }
        let a=Self.canonical(String(m.3)),b=Self.canonical(String(m.5))
        guard Set([a,b])==Set([intervention,comparator]) else { return nil }
        let forward=a==intervention
        return Match(direction:(x>y)==forward ? .higher : .lower,endpoint:String(m.1),
                     first:String(m.3),second:String(m.5),x:String(m.7),y:String(m.9),test:String(m.11),forward:forward)
    }
}

// A trial comparison is a relation, not three independent keyword hits.
// Retain qualifiers, doses and timepoints. A null statistical finding is
// a reportable observation, never a proof of equivalence or "no effect".
struct TrialComparison {
    enum Direction:String,Codable { case higher, lower, notSignificant }
    struct Report:Codable,Equatable {
        let intervention,comparator,outcome:String
        let direction:Direction
        var summary:String {
            let result:String
            switch direction {
            case .higher: result="significantly higher"
            case .lower: result="significantly lower"
            case .notSignificant: result="no statistically significant difference reported"
            }
            return "\(outcome): \(result) (\(intervention) vs. \(comparator))."
        }
    }

    let intervention,comparator,outcome:String
    let requested:Direction?
    let measurement:TrialMeasurement
    private let unsafeScale:Bool
    private static func clean(_ s:String) -> String {
        s.lowercased().split(whereSeparator:\.isWhitespace).joined(separator:" ")
            .replacing(#/^the /#,with:"")
    }
    init?(_ question:String) {
        let q=Self.clean(question).replacing(#/[?.]$/#,with:"")
        guard let m=q.wholeMatch(of:#/(?:did|do|does) (.+?) (?:significantly )?(affect|increase|decrease|reduce) (.+?) (?:compared (?:with|to)|versus|relative to) (.+)/#) else { return nil }
        intervention=Self.clean(String(m.1))
        comparator=Self.clean(String(m.4))
        outcome=Self.clean(String(m.3))
        measurement=TrialMeasurement(outcome)
        unsafeScale=TrialMeasurement.unsafeScale(question)
        requested=m.2=="affect" ? nil : m.2=="increase" ? .higher : .lower
    }

    private func arm(_ value:String) -> String {
        Self.clean(value).replacing(#/ (?:group|arm)$/#,with:"")
    }
    var hasLabeledRegimens:Bool {
        [intervention,comparator].allSatisfy {
            $0.count<=340 && $0.contains(#/^(?:group|arm) [a-z0-9]{1,4} received /#)
        }
    }
    // Allow retrieval of separate tests, never inference on a conjunction.
    var hasPairedEndpoints:Bool {
        measurement.name.wholeMatch(of:#/[\p{L}-]+ and [\p{L}-]+ of [\p{L} -]{2,80}/#) != nil
    }
    // Decode just the space before an hour unit for review retrieval.
    // The question and all verifier inputs retain their original bytes.
    var hasEncodedHours:Bool {
        guard outcome.contains(#/\d&nbsp;h(?:ours?)?$/#) else { return false }
        let text="Did "+intervention+" affect "+outcome.replacing("&nbsp;",with:" ")+" compared with "+comparator+"?"
        return TrialComparison(text)?.unambiguous==true
    }
    var unambiguous:Bool {
        let roles=[arm(intervention),arm(comparator),outcome]
        if let m=measurement.visit?.firstMatch(of:#/\b(\d+)-(\d+) /#) {
            guard let low=Int(m.1),let high=Int(m.2),low<high else { return false }
        }
        return Set(roles).count==3 && roles.allSatisfy {
            !$0.isEmpty && $0.count<=160 &&
            !$0.contains(#/\b(?:either|or|and|except|only|never|not|both|always|any|than|versus|compared|instead|without|they|their|it|former|latter)\b|[,;?:]/#)
        }
    }
    func report(_ direction:Direction) -> Report {
        Report(intervention:intervention,comparator:comparator,outcome:outcome,direction:direction)
    }
    // A second screen for *review only*. Keep proper-name case, numeric
    // identity and units. Never use normalized prose for an inference score.
    static func screeningForm(_ text:String) -> String {
        let numbers=["one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"]
        return text.replacing(#/\b(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?=[ -](?:hours?|days?|weeks?|months?|years?|times)\b)/#) {
            guard let index=numbers.firstIndex(of:String($0.1)) else { return String($0.1) }
            return String(index+1)
        }.replacing(#/\b(\d+)[- ]?(hrs?|hours?|h|days?|weeks?|wks?|months?|years?)\b/#) {
            let suffix=String($0.2)
            let unit=suffix.hasPrefix("h") ? "hour" : suffix.hasPrefix("w") ? "week" :
                suffix.hasPrefix("d") ? "day" : suffix.hasPrefix("m") ? "month" : "year"
            return String($0.1)+" "+unit+($0.1=="1" ? "" : "s")
        }.replacing(#/\b(AUC)(\d+)(?=[-\u{2013}]\d)/#) { "\($0.1) \($0.2)" }
    }
    func missingRoles(in passage:String) -> [String:Int] {
        let text=" "+Self.clean(passage)+" "
        var gaps=[String:Int]()
        for (key,name) in [("intervention",arm(intervention)),("comparator",arm(comparator)),("outcome",measurement.name)] {
            let escaped=NSRegularExpression.escapedPattern(for:name)
            if text.range(of:"(?<![\\p{L}\\p{N}])"+escaped+"(?![\\p{L}\\p{N}])",options:.regularExpression)==nil {
                gaps[key]=1
            }
        }
        if !measurement.reviewable(passage) { gaps["measurement"]=1 }
        if !unambiguous { gaps["compoundRoles"]=1 }
        return gaps
    }
    // An explicit role assignment in the immediately preceding sentence
    // is the only way to interpret "former", "latter" or "the two groups".
    private struct Assignment {
        let first,second:String
        let forward:Bool
    }
    private func assignment(_ s:String) -> Assignment? {
        if let m=s.wholeMatch(of:#/(group [a-z0-9]+) received (.+?)(?:,? and |,? while |; )(group [a-z0-9]+) received (.+)/#),
           m.1 != m.3,let forward=order(String(m.2),String(m.4),assignment:nil),
           ![arm(intervention),arm(comparator)].contains(where:{ $0==m.1 || $0==m.3 }) {
            return Assignment(first:String(m.1),second:String(m.3),forward:forward)
        }
        guard let m=s.wholeMatch(of:#/(?:we compared |participants were randomized to |patients were randomized to )(.+?) (?:with|versus|and|or) (.+)/#),
              let forward=order(String(m.1),String(m.2),assignment:nil) else { return nil }
        return Assignment(first:"former",second:"latter",forward:forward)
    }
    private func order(_ a:String,_ b:String,assignment:Assignment?) -> Bool? {
        let left=arm(a),right=arm(b)
        if let assignment {
            if left==assignment.first && right==assignment.second { return assignment.forward }
            if left==assignment.second && right==assignment.first { return !assignment.forward }
            return nil
        }
        if left==arm(intervention) && right==arm(comparator) { return true }
        if left==arm(comparator) && right==arm(intervention) { return false }
        return nil
    }

    // An independent review suggestion can contain a numerical comparison
    // without enough information to verify a direction or significance.
    func mentionsAllRoles(_ text:String,ordinaryReview:Bool=true) -> Bool {
        // Review only: allow a named abbreviation or shared stems to
        // locate a candidate. Do not reuse an arm token for its comparator.
        func tokens(_ s:String) -> [String] {
            s.lowercased().split { !$0.isLetter && !$0.isNumber }.map { t in
                t.count>4 && t.hasSuffix("s") ? String(t.dropLast()) : String(t)
            }
        }
        guard !unsafeScale,!TrialMeasurement.unsafeScale(text),
              measurement.reviewable(text,ordinaryReview:ordinaryReview) else { return false }
        let s=Self.clean(text)
        guard s.contains(#/\b(?:higher|lower|significant|significantly|increased|decreased|difference|differences|respectively|versus|vs)\b|\d\s*%|\bp\s*[=<>]/#) else { return false }
        let ignored:Set<String>=["in","the","for","of","group","arm","and","or","with","to","at","by","after","during","on","a","an","treatment","study","patient","receiving","received","supplementation","therapy"]
        var remaining=tokens(s)
        for role in [intervention,comparator,outcome].sorted(by:{ $0.count>$1.count }) {
            let terms=tokens(role).filter { !ignored.contains($0) }
            guard !terms.isEmpty else { return false }
            var next=remaining, matched=0
            for t in terms {
                if let i=next.firstIndex(of:t) {
                    next.remove(at:i)
                    matched+=1
                } else if t.contains(where:\.isNumber) { return false }
            }
            guard matched>0,matched*2>=terms.count else { return false }
            remaining=next
        }
        return true
    }
    // Generic statistic names such as "rate" and "change" cannot identify
    // the endpoint. Event wording is a review hint, never input to bind().
    private func linkedReview(_ s:String) -> Bool {
        guard !TrialMeasurement.unsafeScale(s) else { return false }
        let text=TrialMeasurement.normalized(s)
            .replacing(#/\b(?:deaths?|died|fatalities)\b/#,with:"mortality")
            .replacing(#/\breadmitted\b/#,with:"readmission")
            .replacing(#/\bhospitali[sz]ed\b/#,with:"hospitalization")
            .replacing(#/\bsurvived\b/#,with:"survival")
            .replacing(#/\brecurred\b/#,with:"recurrence")
        let generic:Set<String>=["the","of","in","an","a","and","for","at","to","by","after","from",
            "mean","median","rate","ratio","level","change","total","number","value","score","percentage",
            "difference","incidence","risk","proportion","frequency","improvement","reduction"]
        func content(_ value:String) -> Set<String> {
            Set(value.split { !$0.isLetter && !$0.isNumber }.map {
                $0.count>3 && $0.hasSuffix("s") ? String($0.dropLast()) : String($0)
            })
        }
        let keys=content(measurement.name).subtracting(generic)
        guard !keys.isEmpty,keys.isSubset(of:content(text)) else { return false }
        return mentionsAllRoles(text,ordinaryReview:false)
    }
    private func clause(_ text:String) -> String {
        Self.clean(text).replacing(#/\.$/#,with:"")
            .replacing(#/\bstatistically significant/#,with:"significant")
    }
    // Only an immediately adjacent, explicit statement about *the
    // difference* may qualify an otherwise complete two-arm comparison.
    private func qualifiedPair(_ previous:String,_ continuation:String) -> Direction? {
        guard !PolarEvidence.nonAssertion(previous),!previous.contains(where:\.isNewline),
              !TrialMeasurement.unsafeScale(previous),
              let finding=continuation.wholeMatch(of:#/(?:this |that )?difference (?:was|is) (not )?significant/#) else { return nil }
        let result=clause(previous)
        if let m=result.wholeMatch(of:#/(.+?) (was|were) (higher|lower|greater) ((?:in|with|for) .+)/#) {
            let qualified="\(m.1) \(m.2) significantly \(m.3) \(m.4)"
            guard let direction=bind(qualified) else { return nil }
            return finding.1==nil ? direction : .notSignificant
        }
        // Percentage ordering alone cannot establish a significant effect.
        if finding.1 != nil,
           let m=result.wholeMatch(of:#/(.+?) (?:was|were) (\d+(?:\.\d+)?)% in (.+?) (?:and|versus) (\d+(?:\.\d+)?)% in (.+)/#),
           let a=Double(m.2),a<=100,let b=Double(m.4),b<=100,
           measurement.matches(String(m.1),pairedUnit:"%",visit:nil),
           order(String(m.3),String(m.5),assignment:nil) != nil { return .notSignificant }
        return nil
    }
    func bind(_ text:String,previous:String?=nil) -> Direction? {
        guard unambiguous,!unsafeScale,!TrialMeasurement.unsafeScale(text),!PolarEvidence.nonAssertion(text) else { return nil }
        if previous==nil,let route=RouteComparison(self)?.match(text) { return route.direction }
        var s=clause(text)
        var measurement=self.measurement
        if let scope=StudyScope.prefix(s) {
            guard previous==nil,let body=scope.endpoint(in:outcome) else { return nil }
            measurement=TrialMeasurement(body)
            s=scope.statement
        }
        if previous==nil,let changes=StudyScope.changes(s) {
            guard measurement.matches(changes.metric,pairedUnit:nil,visit:nil),
                  let forward=order(changes.first,changes.second,assignment:nil) else { return nil }
            return changes.direction(forward:forward)
        }
        // Project only for structural matching. The original question,
        // source, and population remain intact for preflight and inference.
        if let target=TrialAnalysis.split(outcome) {
            guard previous==nil,!target.body.isEmpty,s.matches(of:TrialAnalysis.label).count==1 else { return nil }
            measurement=TrialMeasurement(target.body)
            if let finding=TrialAnalysis.split(s,statement:true) {
                guard target.set==finding.set else { return nil }
                s=finding.body
            } else {
                // A qualifier on a treatment alone cannot scope the contrast.
                guard let m=s.firstMatch(of:#/^(.+?) (?:was|were|is|are|did) /#),
                      let finding=TrialAnalysis.split(String(m.1)),finding.set==target.set else { return nil }
                s=finding.body+s.dropFirst(m.1.count)
            }
        }
        if let previous,let result=qualifiedPair(previous,s) { return result }
        // Keep the statistic in the cited and scored source. A trailing
        // test may qualify an explicit direction, never create one.
        let nullTest=s.contains(#/\b(?:no significant differences?|not significantly (?:different|differ)|did not differ significantly)\b/#)
        if previous==nil,!nullTest,s.contains("significantly"),!s.contains("not significantly"),
           let test=s.firstMatch(of:#/ \(p\s*([=<])\s*(0?\.\d+)\)$/#) {
            guard let p=Double(test.2),p>0,p<0.05 || (p==0.05 && test.1=="<") else { return nil }
            s.removeSubrange(test.range)
        }
        // An explicitly timed null comparison can include a terminal
        // test. Keep the entire statement for the raw evidence check.
        if previous==nil,measurement.visit != nil,nullTest,
           let test=s.firstMatch(of:#/ \(p\s*([=>])\s*(0?\.\d+|1(?:\.0+)?)\)$/#) {
            guard let p=Double(test.2),p>=0.05,p<=1,!(p==1 && test.1==">") else { return nil }
            s.removeSubrange(test.range)
        }
        var pairedUnit:String?,visit:String?
        if measurement.visit != nil {
            s=TrialMeasurement.normalized(s)
            if let m=s.wholeMatch(of:#/((?:at|after|by|over) \d+(?:-\d+)? (?:hour|day|week|month|year)), (.+)/#) {
                visit=String(m.1)
                s=String(m.2)
            } else if let m=s.wholeMatch(of:#/(.+) ((?:at|after|by|over) \d+(?:-\d+)? (?:hour|day|week|month|year))/#) {
                visit=String(m.2)
                s=String(m.1)
            }
        }
        // Never infer significance from a p-value or a numeric ordering.
        // When a separate clause names both arms again, their order,
        // the numeric direction and the explicit finding must all agree.
        if previous==nil,
           let m=s.wholeMatch(of:#/([^,;]+?) (?:was|were) (\d+(?:\.\d+)?)% in ([^,;]+?) and (\d+(?:\.\d+)?)% in ([^,;]+?), significantly (higher|lower) in ([^,;]+?) than in ([^,;]+)/#) {
            guard let a=Double(m.2),let b=Double(m.4),a<=100,b<=100,a != b,
                  (a>b)==(m.6=="higher"),
                  measurement.matches(String(m.1),pairedUnit:"%",visit:visit),
                  let forward=order(String(m.3),String(m.5),assignment:nil),
                  order(String(m.7),String(m.8),assignment:nil)==forward else { return nil }
            return (m.6=="higher")==forward ? .higher : .lower
        }
        // Retain both numbers for inference; require that they agree with
        // the explicit comparison before removing them for name matching.
        if let m=s.wholeMatch(of:#/(.+? significantly (higher|lower|greater) (?:in|with|for) .+?) \((\d+(?:\.\d+)?)\s*([^()]+)\)( (?:than|compared with|compared to) .+?) \((\d+(?:\.\d+)?)\s*([^()]+)\)/#) {
            let scale=TrialMeasurement.normalized(String(m.4))
            guard TrialMeasurement.isUnit(scale),scale==TrialMeasurement.normalized(String(m.7)),
                  let a=Double(m.3),let b=Double(m.6),a.isFinite,b.isFinite,a != b,
                  scale != "%" || (a<=100 && b<=100),
                  (a<b)==(m.2=="lower") else { return nil }
            pairedUnit=scale
            s=String(m.1)+m.5
        }
        if let m=s.wholeMatch(of:#/compared (?:with|to) ([^,]+), ([^,]+)/#) {
            s=String(m.2)+" compared with "+m.1
        }
        guard !s.contains(#/\b(?:might|could|may|would|trend|possibly|suggests?|appeared|hypothesized|whether|if|only|without|although|despite|except|within)\b/#) else { return nil }
        let link=previous.flatMap { PolarEvidence.nonAssertion($0) ? nil : assignment(clause($0)) }
        if previous != nil && link==nil { return nil }
        // A reported test can qualify an explicit null finding, but
        // neither the test nor its p-value can supply the predicate.
        if previous==nil,s.contains("not significantly different") || s.contains("no significant difference") {
            var finding=s
            let tests=s.matches(of:#/ \(p\s*=\s*(0?\.\d+|1(?:\.0+)?)(?:, (?:[\p{L}'’-]+ ){1,3}test)?\)/#)
            if let test=tests.first {
                guard tests.count==1,let p=Double(test.1),p>=0.05,p<=1,
                      s[..<test.range.lowerBound].hasSuffix("not significantly different") ||
                      test.range.upperBound==s.endIndex else { return nil }
                finding.removeSubrange(test.range)
            }
            // Different measurement methods can be the two arms. Do
            // not apply this form to rates reported within one arm.
            if let m=finding.wholeMatch(of:#/(?:as (?:was|is) (?:also )?the case (?:with|in) the [\p{L}-]+ (?:study|trial), )?([^,;]+?) (?:when )?measured (?:as|by|using) ([^,;]+?) (?:was|were) not significantly different from (?:that |those )?(?:when )?measured (?:as|by|using) ([^,;]+)/#),
               measurement.matches(String(m.1),pairedUnit:nil,visit:visit),
               order(String(m.2),String(m.3),assignment:nil) != nil { return .notSignificant }
            if let m=finding.wholeMatch(of:#/(?:there was |there were )?no significant differences? (?:was |were )?(?:found|observed|detected|seen) (?:in|for) (.+?) between (.+?) and (.+)/#),
               measurement.matches(String(m.1),pairedUnit:nil,visit:visit),
               order(String(m.2),String(m.3),assignment:nil) != nil { return .notSignificant }
        }
        func directed(_ left:Substring,_ right:Substring,_ metric:Substring,_ word:Substring) -> Direction? {
            guard measurement.matches(String(metric),pairedUnit:pairedUnit,visit:visit),
                  let forward=order(String(left),String(right),assignment:link) else { return nil }
            let up=["higher","greater","increased"].contains(String(word))
            return up==forward ? .higher : .lower
        }
        // Keep the event and its object together. "Reported less pain"
        // is neither pain intensity nor the proportion reporting pain.
        if let m=s.wholeMatch(of:#/(?:(?:furthermore|additionally|also), )?([^,;]+?) (\p{L}{3,}ed) significantly (less|more|fewer) ([\p{L}-]+(?: [\p{L}-]+){0,4}) than (?:did )?([^,;]+)/#),
           measurement.matches(String(m.2)+" "+m.4,pairedUnit:nil,visit:visit),
           let forward=order(String(m.1),String(m.5),assignment:link) {
            return (m.3=="more")==forward ? .higher : .lower
        }
        // Preposed arm: the subject is still the complete endpoint, not
        // its last noun. Do not infer "significant" from nearby numbers.
        // Two measurements can share a single explicitly named pair.
        // Require a separate significance predicate for each measurement.
        if previous==nil,visit==nil,pairedUnit==nil,!text.contains("("),
           let m=s.wholeMatch(of:#/([^,;]+?) (?:had|showed) significantly (higher|lower|greater) ([\p{L}\d -]+?) and significantly (higher|lower|greater) ([\p{L}\d -]+?) than (?:did )?([^,;]+)/#) {
            let labels=[String(m.3),String(m.5)]
            guard labels.allSatisfy({ !$0.contains(#/\b(?:and|or|not|in|among|for|during|by|from|compared|than|at|after|before|versus|but|except|only)\b/#) }),
                  let forward=order(String(m.1),String(m.6),assignment:nil) else { return nil }
            let hits=labels.indices.filter { measurement.matches(labels[$0],pairedUnit:nil,visit:nil) }
            guard hits.count==1 else { return nil }
            let word=hits[0]==0 ? m.2 : m.4
            return (word != "lower")==forward ? .higher : .lower
        }
        if let m=s.wholeMatch(of:#/([^,;]+?) in ([^,;]+?) (?:was|were) significantly (higher|greater|lower) than (?:(?:that|those) )?in ([^,;]+)/#),
           let result=directed(m.2,m.4,m.1,m.3) { return result }
        if let m=s.wholeMatch(of:#/(.+?) (?:was|were|is|are) significantly (higher|greater|lower) (?:in|with|for) (.+?) (?:than|compared with|compared to|relative to) (?:(?:in|with|for) )?(.+)/#) {
            return directed(m.3,m.4,m.1,m.2)
        }
        if let m=s.wholeMatch(of:#/(.+?) (?:had|showed|exhibited) (?:a )?significantly (higher|greater|lower) (.+?) (?:than|compared with|compared to) (.+)/#) {
            return directed(m.1,m.4,m.3,m.2)
        }
        if let m=s.wholeMatch(of:#/(?:we (?:found|observed) )?(?:a )?significantly (higher|greater|lower) (.+?) (?:was |were )?(?:found|observed|reported|seen) (?:in|with|for) (.+?) (?:than|compared with|compared to) (?:in|with|for) (.+)/#) {
            return directed(m.3,m.4,m.2,m.1)
        }
        if let m=s.wholeMatch(of:#/(?:in|among) (.+?), (.+?) (?:was|were) significantly (higher|greater|lower) (?:than|compared with|compared to) (?:in |among )?(.+)/#) {
            return directed(m.1,m.4,m.2,m.3)
        }
        if let m=s.wholeMatch(of:#/(.+?) significantly (increased|reduced|decreased) (.+?) (?:compared (?:with|to)|versus|relative to) (.+)/#) {
            return directed(m.1,m.4,m.3,m.2)
        }
        func arms(_ text:Substring) -> Bool {
            if ["groups","two groups"].contains(Self.clean(String(text))) { return link != nil }
            guard let m=text.wholeMatch(of:#/(.+?) and (.+)/#) else { return false }
            return order(String(m.1),String(m.2),assignment:link) != nil
        }
        if let m=s.wholeMatch(of:#/(?:(?:there was|there were|we observed|we found) )?no significant differences? between (.+?) (?:in|for|with respect to) (.+)/#),
           arms(m.1),measurement.matches(String(m.2),pairedUnit:nil,visit:visit) { return .notSignificant }
        if let m=s.wholeMatch(of:#/difference in (.+?) between (.+) was not significant/#),
           arms(m.2),measurement.matches(String(m.1),pairedUnit:nil,visit:visit) { return .notSignificant }
        if let m=s.wholeMatch(of:#/(.+?) and (.+?) did not (?:differ significantly|significantly differ) (?:in|on) (.+)/#),
           order(String(m.1),String(m.2),assignment:link) != nil,
           measurement.matches(String(m.3),pairedUnit:nil,visit:visit) { return .notSignificant }
        if let m=s.wholeMatch(of:#/(?:(?:there was|there were|we observed|we found) )?no significant differences? in (.+?) (?:was observed |was found )?between (.+)/#),
           measurement.matches(String(m.1),pairedUnit:nil,visit:visit),arms(m.2) { return .notSignificant }
        if let m=s.wholeMatch(of:#/(.+?) (?:did not differ significantly|did not significantly differ|was not significantly different|were not significantly different) between (.+)/#),
           measurement.matches(String(m.1),pairedUnit:nil,visit:visit),arms(m.2) { return .notSignificant }
        if let m=s.wholeMatch(of:#/(.+?) (?:was|were) not significantly different (?:in|for) (.+?) (?:compared with|from) (?:(?:in|for) )?(.+)/#),
           measurement.matches(String(m.1),pairedUnit:nil,visit:visit),order(String(m.2),String(m.3),assignment:link) != nil { return .notSignificant }
        return nil
    }

    struct Observation {
        let literal:String
        let direction:Direction?
        let paired:Bool
        var definitions:[Evidence]=[]
    }
    func observations(_ passage:String,source:Evidence?=nil,glossary:TrialGlossary?=nil) -> [Observation] {
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        tokenizer.string=passage
        let sentences=tokenizer.tokens(for:passage.startIndex..<passage.endIndex)
        var observations=[Observation]()
        for (i,range) in sentences.enumerated() {
            let s=String(passage[range]).trimmingCharacters(in:.whitespacesAndNewlines)
            guard !PolarEvidence.nonAssertion(s), s.count<=800 else { continue }
            if i>0,StudyScope.restrictsFollowing(String(passage[sentences[i-1]])) { continue }
            if let direction=bind(s) {
                observations.append(Observation(literal:s,direction:direction,paired:false))
            } else if i>0, let direction=bind(s,previous:String(passage[sentences[i-1]])) {
                let pair=String(passage[sentences[i-1].lowerBound..<range.upperBound]).trimmingCharacters(in:.whitespacesAndNewlines)
                guard pair.count<=1000,!pair.contains(where:\.isNewline) else { continue }
                observations.append(Observation(literal:pair,direction:direction,paired:true))
            } else {
                if let source,let (resolved,definitions)=glossary?.expand(s,in:source) {
                    let direction=bind(resolved)
                    if direction != nil || linkedReview(resolved) {
                        var excerpt=s
                        if direction==nil,i+1<sentences.count {
                            let following=sentences[i+1]
                            let continuation=passage[following].trimmingCharacters(in:.whitespacesAndNewlines)
                            let pair=String(passage[range.lowerBound..<following.upperBound]).trimmingCharacters(in:.whitespacesAndNewlines)
                            if pair.count<=1000,!pair.contains(where:\.isNewline),
                               !PolarEvidence.nonAssertion(continuation),
                               continuation.lowercased().contains(#/^(?:this|the) difference was (?:not )?(?:statistically )?significant\b/#) {
                                excerpt=pair
                            }
                        }
                        observations.append(Observation(literal:excerpt,direction:direction,paired:true,definitions:definitions))
                    }
                }
                // Keep the original review pool independent of glossary
                // coverage, including when a definition fails screening.
                if mentionsAllRoles(s) {
                    observations.append(Observation(literal:s,direction:nil,paired:false))
                } else if i>0 {
                    let prior=String(passage[sentences[i-1]])
                    let pair=String(passage[sentences[i-1].lowerBound..<range.upperBound]).trimmingCharacters(in:.whitespacesAndNewlines)
                    if pair.count<=1000,!pair.contains(where:\.isNewline),
                       !PolarEvidence.nonAssertion(prior),mentionsAllRoles(pair) {
                        observations.append(Observation(literal:pair,direction:nil,paired:true))
                    }
                }
            }
        }
        return observations
    }
}

// A review record has no verdict or confidence. Keep the literal anchors
// separate from ordinary citations and never feed it back into inference.
struct TrialReconstruction:Codable,Equatable {
    enum Kind:String,Codable {
        case pairedMeasurements, subset, table, unordered, proxy, interaction
        case listed, qualified, reportedContrast
        case cohort, collective, grouped, entityContext, scopedContrast, treatmentContext
        case statistics, componentTests, rankedOutcome
        case strata, withinArms, studyPhases, timeWindows
        var limitation:String {
            switch self {
            case .pairedMeasurements: return "The arm values are reported. The requested comparison is not verified."
            case .subset: return "The contrast concerns a subset, not the whole endpoint."
            case .table: return "Text order only. Column placement has not been verified."
            case .unordered: return "The percentages are not individually labelled by group."
            case .proxy: return "Time or trials to a criterion do not establish the outcome itself."
            case .interaction: return "An interaction test is not a pairwise effect at a specific visit."
            case .listed: return "The outcome is one item in a list. No individual estimate has been assigned."
            case .qualified: return "Several tests are reported. No pooled or primary result has been inferred."
            case .reportedContrast: return "Both groups and the outcome are named. Their relationship still needs verification."
            case .cohort: return "The allocation and result mention both groups. Check the analysis population before using the estimates."
            case .collective: return "The result refers to both groups. The allocation is linked for review, not a verified comparison."
            case .grouped: return "Several groups share one comparison. It does not establish a separate effect for each treatment."
            case .entityContext: return "Study definitions link these labels to the result. This is not a verified effect or an individual statistical test."
            case .scopedContrast: return "The statistic is linked to a specific clause for review. The effect has not been verified."
            case .treatmentContext: return "The study names these treatments or controls. Check the full regimen, population and timing before interpreting the result."
            case .componentTests: return "Review each outcome and group separately. These results do not verify a combined effect."
            case .rankedOutcome: return "This is a ranking of effects. It does not specify a separate statistical test for this outcome."
            case .strata: return "These are subgroup estimates. They do not establish a pooled effect or a difference between subgroups."
            case .withinArms: return "Each test compares an arm with its own baseline. Neither tests the difference between arms."
            case .studyPhases: return "The follow-up was voluntary. Its results are separate from the randomized comparison."
            case .timeWindows: return "The highlighted interval is shorter than the overall window. Do not transfer the test to the full period."
            case .statistics: return "These are reported measurements. They do not establish a significant or causal effect."
            }
        }
    }
    struct Field:Codable,Equatable {
        let label,value:String
        init(_ label:String,_ value:String) { self.label=label;self.value=value }
    }
    struct Anchor:Codable,Equatable {
        let role:String
        let source:Evidence
    }
    let kind:Kind
    let endpoint:String
    let fields:[Field]
    let anchors:[Anchor]

    // Query fragments are literals. Only accept a unique match and keep
    // the case, punctuation, spacing and UTF-16 position of every capture.
    private static func capture(_ pattern:String,in text:String) throws -> [String]? {
        let re=try NSRegularExpression(pattern:pattern,options:.caseInsensitive)
        let s=text as NSString
        let matches=re.matches(in:text,range:NSRange(location:0,length:s.length))
        guard matches.count==1,let m=matches.first else { return nil }
        return (0..<m.numberOfRanges).map {
            let r=m.range(at:$0)
            return r.location==NSNotFound ? "" : s.substring(with:r)
        }
    }

    // Preserve the subject and qualifications surrounding a matched
    // clause, without pulling in a second observation or a later visit.
    private static func sentence(_ clause:String,in text:String) -> String {
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        tokenizer.string=text
        guard let range=text.range(of:clause,options:.literal) else { return clause }
        let span=tokenizer.tokenRange(at:range.lowerBound)
        guard span.upperBound>=range.upperBound else { return clause }
        let sentence=text[span].trimmingCharacters(in:.whitespacesAndNewlines)
        return sentence.count<=800 && sentence.hasSuffix(".") ? sentence : clause
    }

    // Flattened text may split a row from its column labels or its note.
    // Never bridge a gap, overlap, scan, column or document revision.
    private static func tableWindows(_ rows:[Evidence]) -> [Evidence] {
        var windows=[Evidence]()
        for row in rows where row.quote.contains(#/(?i)\b(?:variable|outcome|parameter)\b/#) {
            guard let start=row.offset,var origin=row.origin else { continue }
            var text=row.quote
            for _ in 0..<3 {
                let next=rows.filter {
                    $0.book==row.book && $0.page==row.page && $0.offset==start+text.utf16.count &&
                    $0.origin?.digest==origin.digest && $0.origin?.section==origin.section &&
                    $0.origin?.column==origin.column && $0.origin?.label==origin.label &&
                    $0.origin?.method==origin.method
                }
                guard let tail=next.min(by:{ $0.quote.count<$1.quote.count }),
                      next.allSatisfy({ $0.quote.hasPrefix(tail.quote) }),
                      text.utf16.count+tail.quote.utf16.count<=1800 else { break }
                text+=tail.quote
                origin.boxes+=(tail.origin?.boxes ?? [])
                origin.confidence=[origin.confidence,tail.origin?.confidence].compactMap { $0 }.min()
                windows.append(Evidence(book:row.book,page:row.page,quote:text,scanned:false,offset:start,origin:origin))
            }
        }
        return windows
    }

    static func build(_ frame:TrialComparison,question:String,from candidates:[Evidence]) throws -> Self? {
        guard frame.unambiguous,!TrialMeasurement.unsafeScale(question) else { return nil }
        let rows=candidates.filter { TrialGlossary.allowed($0) && !$0.quote.isEmpty && $0.quote.utf16.count<=1800 }
        guard !rows.isEmpty else { return nil }
        func escaped(_ s:String) -> String { NSRegularExpression.escapedPattern(for:s) }
        func arm(_ s:String) -> String {
            s.replacing(#/ (?:group|arm)$/#,with:"").replacing(#/ \(([\w-]+)\)$/#) { " "+$0.1 }
        }
        let a=arm(frame.intervention),b=arm(frame.comparator),metric=frame.measurement.name
        guard !a.isEmpty,!b.isEmpty,a != b else { return nil }
        let left=escaped(a),right=escaped(b),endpoint=escaped(metric)
        let number=#"[-+\u2212]?\d+(?:\.\d+)?"#
        let p=#"\bp\s*[=<>]\s*(?:0?\.\d+|[01])"#
        func record(_ kind:Kind,_ name:String,_ fields:[Field],_ spans:[(String,Evidence,String)]) -> Self? {
            guard let head=spans.first?.1 else { return nil }
            var anchors=[Anchor]()
            for (role,entry,clause) in spans {
                let literal=kind == .table ? clause : sentence(clause,in:entry.quote)
                guard entry.book==head.book,entry.origin?.digest==head.origin?.digest,
                      !literal.isEmpty,!literal.contains(where:\.isNewline),
                      !literal.lowercased().contains(#/\b(?:might|could|would|potentially|hypothetical|never|unless|if|unlikely)\b/#),
                      (kind == .reportedContrast || kind == .qualified || kind == .listed ||
                       !literal.lowercased().contains(#/\bnot\b/#)),
                      !PolarEvidence.nonAssertion(literal),!TrialMeasurement.unsafeScale(literal) else { return nil }
                var source=entry
                source.mark(literal,question:question)
                guard source.literalRange != nil else { return nil }
                anchors.append(Anchor(role:role,source:source))
            }
            guard ([name]+fields.map(\.value)).allSatisfy({ value in
                !value.isEmpty && spans.contains { $0.2.contains(value) }
            }) else { return nil }
            return Self(kind:kind,endpoint:name,fields:fields,anchors:anchors)
        }
        let short=metric.firstMatch(of:#/ \(([a-z][a-z0-9]{1,11})\)$/#).map { String($0.1) }
        let value=#"(\#(number)(?:\s*±\s*\d+(?:\.\d+)?)?\s*(%|[a-z]+(?:/[a-z]+)?))"#
        let dose=a.firstMatch(of:#/^(.+?) \d+(?:\.\d+)? ?(?:[mu\u{03bc}\u{00b5}]?g|ml)\b/#)
        for entry in rows {
            try Task.checkCancellation()
            let s=entry.quote
            // A dose can qualify a shortened name only in a two-arm
            // assignment immediately before explicitly labelled values.
            if let dose,let visit=frame.measurement.visit,
               s.localizedCaseInsensitiveContains(short ?? metric),s.localizedCaseInsensitiveContains(a) {
                let assignment=#"\b(?:patients|subjects|participants) were randomi[sz]ed(?: \([^()]{1,90}\))? to receive (?:either )?(\#(left)\.?)\s*(?:\(n\s*=\s*\d+\) )?or (\#(right))\b(?: \(n\s*=\s*\d+\))?(?: via [^.;]{1,80})?(?:; [^;]{1,45} completed the study)?\."#
                let pair=#"((?:trough |peak |mean )?\#(escaped(short ?? metric)))(?: \([^()]{1,22}\))? ((?:at|after|by) (?:week|month|day|year|hour) \d+) was \#(value) for (\#(escaped(String(dose.1)))) and \#(value) for (\#(right)), (?:a clinically relevant |a )?difference of ([^()]{1,44}) \((\#(p))\)\."#
                if let x=try capture(assignment,in:s),let y=try capture(pair,in:s),
                   s.contains(x[0]+" "+y[0]),y[4]==y[7],TrialMeasurement.normalized(y[2])==visit,
                   frame.measurement.reviewable(y[0]) {
                    return record(.pairedMeasurements,y[1],[Field("Visit",y[2]),Field(x[1],y[3]),Field(x[2],y[6]),
                        Field("Reported difference",y[9]),Field("Test",y[10])],
                        [("Assignment",entry,x[0]),("Measurement",entry,y[0])])
                }
            }
            guard s.localizedCaseInsensitiveContains(metric) else { continue }
            // A literal, labelled pair is useful without a direction.
            // Preserve printed order, including comparator-first reports.
            let pair=#"\b(\#(endpoint))(?: ((?:at|after|by) (?:week|month|day|year|hour) \d+))? (?:was|were) \#(value) (?:in|for|with) (\#(left)|\#(right)) (?:and|versus) \#(value) (?:in|for|with) (\#(right)|\#(left))(?: \((\#(p))\))?\."#
            if let m=try capture(pair,in:s),m[4]==m[7],m[5].lowercased() != m[8].lowercased(),
               TrialMeasurement.isUnit(TrialMeasurement.normalized(m[4])),
               frame.measurement.matches(m[1],pairedUnit:TrialMeasurement.normalized(m[4]),
                                         visit:m[2].isEmpty ? nil : TrialMeasurement.normalized(m[2])),
               frame.measurement.reviewable(m[0]) {
                var fields=[Field(m[5],m[3]),Field(m[8],m[6])]
                if !m[2].isEmpty { fields.append(Field("Visit",m[2])) }
                if !m[9].isEmpty { fields.append(Field("Test",m[9])) }
                return record(.pairedMeasurements,m[1],fields,[("Measurement",entry,m[0])])
            }
            guard frame.measurement.visit==nil,
                  frame.measurement.unit==nil else { continue }
            let subset=#"\b(\#(endpoint)) (?:increased|decreased) in both groups, with (significantly (?:greater|smaller) (?:reductions|increases)) in ([\w-]+ (?:values|levels|measurements)) in (?:the )?(\#(left)) versus (\#(right)) group(?: \(Fig\. [^()]{1,15}\))?\."#
            if let m=try capture(subset,in:s) {
                return record(.subset,m[1],[Field("Subset",m[3]),Field("Contrast",m[2]),
                    Field("First group",m[4]),Field("Second group",m[5])],[("Subset comparison",entry,m[0])])
            }
            let proxy=#"\bin (?:the )?(\#(right)) (?:needed|required) ((?:more|less|fewer) (?:time and trials|time|trials)) to (?:attain|reach) (?:the )?(\#(endpoint)) criterion than in (?:the )?(\#(left))\."#
            if let m=try capture(proxy,in:s) {
                return record(.proxy,m[3],[Field("Observed measure",m[2]),Field("Group",m[1]),
                    Field("Relative to",m[4])],[("Criterion",entry,m[0])])
            }
            let era=#"\bbetween (?:the )?(\#(right)) and (\#(left)) eras?\b"#
            let unordered=#"\b(\#(endpoint)) (?:increased|decreased)(?: markedly)? in (?:the )?(\#(left)) group \((\d+(?:\.\d+)?% vs\.? \d+(?:\.\d+)?%), (\#(p))\)\."#
            if let x=try capture(era,in:s),let y=try capture(unordered,in:s),
               let first=s.range(of:x[0]),let second=s.range(of:y[0]),first.upperBound<=second.lowerBound,
               s[first.upperBound..<second.lowerBound].count<=400 {
                return record(.unordered,y[1],[Field("Named group",y[2]),Field("Unassigned values",y[3]),
                    Field("Test",y[4])],[("Periods",entry,x[0]),("Reported values",entry,y[0])])
            }
            if a.hasSuffix(" exposure"),b.hasSuffix(" exposure"),metric.hasPrefix("concentration of ") {
                let drug=escaped(String(a.dropLast(" exposure".count))),control=escaped(String(b.dropLast(" exposure".count)))
                let analyte=escaped(String(metric.dropFirst("concentration of ".count)))
                let contrast=#"\b(?:the mean )?(\#(endpoint)) was (comparable at baseline \(\#(control) and \#(drug) at time = [^()]{1,45}\)) but ((?:increased|decreased) [^();]{1,100}) during (\#(drug)) conditions compared with (\#(control)) \([^()]{1,90}(interaction \#(p))\)\."#
                let summary=#"\b(?:we observed |there was )a significant [\w-]+ (?:increase|decrease) in (?:plasma |serum )?\#(analyte) levels following \#(left) \(\#(p)\)"#
                if let m=try capture(contrast,in:s) {
                    var spans=[("Interaction",entry,m[0])]
                    for other in rows where other.book==entry.book && other.origin?.digest==entry.origin?.digest {
                        if let x=try capture(summary,in:other.quote) {
                            spans.append(("Exposure only",other,x[0]));break
                        }
                    }
                    return record(.interaction,m[1],[Field("Baseline",m[2]),Field("Follow-up",m[3]),
                        Field("Exposure",m[4]),Field("Comparator",m[5]),Field("Test",m[6])],spans)
                }
            }
        }
        // Fall back to a sentence-level index, not a synthetic claim. The
        // roles, statistic and qualification can occur in any order. No
        // number, test or direction is assigned to a group on this path.
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        var fallback:Self?
        var visited=Set<String>()
        let rolePatterns=try [left,right,endpoint].map {
            try NSRegularExpression(pattern:#"(?<![\p{L}\p{N}-])\#($0)(?![\p{L}\p{N}])"#,options:.caseInsensitive)
        }
        for entry in rows where entry.quote.localizedCaseInsensitiveContains(metric) {
            try Task.checkCancellation()
            let text=entry.quote
            tokenizer.string=text
            for span in tokenizer.tokens(for:text.startIndex..<text.endIndex) {
                let literal=text[span].trimmingCharacters(in:.whitespacesAndNewlines)
                guard literal.hasSuffix("."),literal.count<=800,visited.insert(literal).inserted,
                      frame.measurement.reviewable(literal),!PolarEvidence.nonAssertion(literal) else { continue }
                let raw=literal as NSString,range=NSRange(location:0,length:raw.length)
                let roles=rolePatterns.compactMap { regex -> NSRange? in
                    let hits=regex.matches(in:literal,range:range)
                    return hits.count==1 ? hits[0].range : nil
                }
                guard roles.count==3,NSIntersectionRange(roles[0],roles[1]).length==0,
                      NSIntersectionRange(roles[2],roles[0]).length==0,
                      NSIntersectionRange(roles[2],roles[1]).length==0 else { continue }
                let lower=literal.lowercased()
                let tests=literal.matches(of:#/\b[Pp]\s*[=<>]\s*(?:0?\.\d+|[01])\b/#)
                let contrast=lower.contains(#/\b(?:than|between|versus|vs|over|compared|relative to|different from|from that)\b/#)
                let effect=lower.contains(#/\b(?:significant(?:ly)?|difference[s]?|differ(?:ed)?|higher|lower|improved|decreased|increased|reduced|associated)\b/#)
                guard contrast,effect || !tests.isEmpty else { continue }
                let before=raw.substring(to:roles[2].location).lowercased()
                let list=before.contains(#/\b(?:including|such as|measures:|outcomes:)\s/#) ||
                    lower.contains(#/\brespectively\b/#)
                let kind:Kind=list ? .listed : tests.count>1 ? .qualified : .reportedContrast
                var fields=[Field("Intervention mention",raw.substring(with:roles[0])),
                            Field("Comparator mention",raw.substring(with:roles[1]))]
                // A single p-value can still be for a different endpoint.
                // Always show it inside the entire source sentence.
                fields.append(Field("Reported text",literal))
                if let candidate=record(kind,raw.substring(with:roles[2]),fields,[("Source sentence",entry,literal)]) {
                    fallback=candidate
                    break
                }
            }
            if fallback != nil { break }
        }
        guard frame.measurement.unit==nil,frame.measurement.visit==nil else { return fallback }
        let header=#"\b(?:variable|outcome|parameter)\s+(\#(left))\s+(\#(right))\b"#
        let cell=#"(\#(number)\s*\(\#(number),\s*\#(number)\))"#
        let row=#"\b(\#(endpoint))\s+\#(cell)\s+([a-z]),(\d+)\s+\#(cell)"#
        for entry in rows+tableWindows(rows) {
            let s=entry.quote
            guard s.localizedCaseInsensitiveContains(metric),let h=try capture(header,in:s),
                  let r=try capture(row,in:s) else { continue }
            let note=#"\b\#(r[3])\s+Significant difference from \#(right) group \([^()]{1,60}\):\s*\(([^()]{1,120})\)"#
            guard let n=try capture(note,in:s),
                  let test=try capture(#"(?:^|,)\s*\#(r[4])\s+(\#(p))(?=,|\s*$)"#,in:n[1]),
                  let head=s.range(of:h[0]),let body=s.range(of:r[0]),let foot=s.range(of:n[0]),
                  head.upperBound<=body.lowerBound,body.upperBound<=foot.lowerBound,
                  !s[head.upperBound..<foot.lowerBound].contains(#/(?i)\b(?:table|variable|parameter|outcome)\b/#) else { continue }
            return record(.table,r[1],[Field("First column",h[1]),Field("Second column",h[2]),
                Field("First entry",r[2]),Field("Second entry",r[5]),Field("Marked test",test[1])],
                [("Header",entry,h[0]),("Row",entry,r[0]),("Footnote",entry,n[0])])
        }
        return fallback
    }
}

// A Methods passage can locate a comparison without proving its result.
// Keep literal sources for every role. Never assign values by arm order.
struct TrialCohort {
    let assignment,result:Evidence
    let definitions:[Evidence]
    let record:TrialReconstruction
    let direct:TrialComparison.Direction?

    var sources:[Evidence] { definitions+[assignment,result] }

    // Only attach explicit label definitions to an unverified observation.
    // A query abbreviation, a nearby name or a shared number is not a link.
    static func entityContext(_ frame:TrialComparison,sentences:[Evidence],glossary:TrialGlossary?) throws -> Self? {
        guard frame.unambiguous || frame.hasLabeledRegimens,let head=sentences.first,
              sentences.allSatisfy({ $0.book==head.book && $0.origin?.digest==head.origin?.digest &&
                  TrialGlossary.allowed($0) && $0.literalRange != nil && $0.answerSpan==$0.quote }) else { return nil }
        typealias Field=TrialReconstruction.Field
        func usable(_ e:Evidence) -> Bool {
            !PolarEvidence.nonAssertion(e.quote) && !TrialMeasurement.unsafeScale(e.quote) &&
            !e.quote.lowercased().contains(#/\b(?:might|could|would|if|unless|hypothetical|planned|expected|prior study|previous study|another trial|other trial|subgroup|subset)\b/#)
        }
        func link(_ setup:Evidence,_ result:Evidence,_ proofs:[Evidence],_ endpoint:String,
                  _ details:[Field]) -> Self? {
            let sources=[setup]+proofs+[result]
            guard usable(setup),usable(result),setup.page != result.page || setup.offset != result.offset,
                  sources.allSatisfy({ $0.book==head.book && $0.origin?.digest==head.origin?.digest &&
                      TrialGlossary.allowed($0) && $0.literalRange != nil }),
                  result.quote.contains(endpoint),!endpoint.isEmpty,details.allSatisfy({ item in
                      !item.value.isEmpty && [setup,result].contains { $0.quote.contains(item.value) }
                  }) else { return nil }
            let anchors=[TrialReconstruction.Anchor(role:"Study groups",source:setup)] +
                proofs.map { TrialReconstruction.Anchor(role:"Term definition",source:$0) } +
                [.init(role:"Reported result",source:result)]
            let record=TrialReconstruction(kind:.entityContext,endpoint:endpoint,
                fields:details+[Field("Reported result",result.quote)],anchors:anchors)
            return Self(assignment:setup,result:result,definitions:proofs,record:record,direct:nil)
        }
        if frame.hasLabeledRegimens {
            return try regimenContrast(frame,sentences:sentences,link:link)
        }
        if frame.intervention.contains(#/[<>≤≥]/#) {
            return try populationContrast(frame,sentences:sentences,link:link)
        }
        func proof(_ raw:Substring,_ role:String) -> [Evidence]? {
            if raw.lowercased()==role { return [] }
            return glossary?.spellings(for:role)[String(raw)]
        }
        var setups=[(Evidence,String,String,[Evidence],[Field])]()
        for row in sentences {
            try Task.checkCancellation()
            guard row.quote.contains("("),
                  let m=row.quote.wholeMatch(of:#/(?i)((?:\d+ )?(?:patients|subjects|participants|adults|children)(?: with [\p{L}\d -]+)?) were (?:randomly assigned|randomi[sz]ed|randomly allocated) to (?:receive )?(?:either )?([^(),;]+?) \(([\p{L}\d -]+)(?:, n ?= ?[1-9]\d*)?\) (?:or|and) ([^(),;]+?) \(([\p{L}\d -]+)(?:, n ?= ?[1-9]\d*)?\)(?: for \d+ (?:weeks?|days?|months?|years?))?\./#)
            else { continue }
            let a=String(m.3),b=String(m.5)
            guard usable(row),a.lowercased() != b.lowercased(),[a,b].allSatisfy({
                $0.wholeMatch(of:#/(?i)(?:(?:trial|active|control|treatment|intervention|placebo) (?:arm|group)|(?:arm|group) [a-z0-9]{1,4})/#) != nil
            }) else { return nil }
            let forward=proof(m.2,frame.intervention),reverse=proof(m.4,frame.intervention)
            guard (forward==nil) != (reverse==nil),
                  let left=forward ?? reverse,let right=proof(forward != nil ? m.4 : m.2,frame.comparator)
            else { return nil }
            let fields=[Field("Study population",String(m.1)),Field("Intervention",String(forward != nil ? m.2 : m.4)),
                        Field("Comparator",String(forward != nil ? m.4 : m.2))]
            setups.append((row,forward != nil ? a : b,forward != nil ? b : a,left+right,fields))
        }
        guard setups.count==1,let (setup,first,second,proofs,fields)=setups.first,
              frame.measurement.name.count>=3,!["mean","change","rate","score"].contains(frame.measurement.name)
        else { return nil }
        let labels=[first.lowercased(),second.lowercased()]
        var found:Self?
        for row in sentences where row != setup {
            try Task.checkCancellation()
            let s=row.quote.lowercased()
            if competingDesign(s) { return nil }
            guard labels.contains(where:{ s.contains($0) }) else { continue }
            if s.contains(#/\b(?:randomi[sz]ed|assigned|allocated|received|switched|given)\b/#) { return nil }
            guard let m=row.quote.wholeMatch(of:#/(?i)(?:results showed that )?(.+?) in (?:the )?([\p{L}\d -]+?) (?:was|were) (all )?significantly (?:higher|lower|greater) than (?:those |that )?in (?:the )?([\p{L}\d -]+?)(?: at the end of treatment)?(?: \([pP] [^()]+\))?\./#),
                  Set([m.2.lowercased(),m.4.lowercased()])==Set(labels),usable(row) else { continue }
            let items=m.1.components(separatedBy:", ").map { $0.replacing(#/^(?:and )?(?i:the )?/#,with:"") }
            guard (items.count==1 || (m.3 != nil && items.count<=6)),
                  !items.contains(where:{ $0.lowercased().contains(#/\b(?:and|or|among|except|only|not|without)\b/#) })
            else { continue }
            let hits=items.filter { value in
                let normalized=value.lowercased().replacing(#/^average /#,with:"mean ")
                return frame.measurement.matches(normalized,pairedUnit:nil,visit:nil)
            }
            guard hits.count==1 else { continue }
            let names=[String(m.2),String(m.4)]
            let order=names[0].lowercased()==labels[0] ? names : Array(names.reversed())
            let detail=fields+[Field("Intervention label",order[0]),Field("Comparator label",order[1])]
            guard found==nil else { return nil }
            found=link(setup,row,proofs,hits[0],detail)
        }
        return found
    }

    // The complete regimens in a question can be much longer than a
    // result's group labels. Keep both literal schedules, including order.
    private static func regimenContrast(_ frame:TrialComparison,sentences:[Evidence],
        link:(Evidence,Evidence,[Evidence],String,[TrialReconstruction.Field])->Self?) throws -> Self? {
        let roles=[frame.intervention,frame.comparator].map { $0.replacing(#/\.$/#,with:"") }
        let groups=roles.map { $0.components(separatedBy:" received ")[0] }
        guard groups[0] != groups[1],frame.outcome.count>=3,
              !frame.outcome.contains(#/\b(?:and|or|not|never|without|either|only)\b|[,;:]/#) else { return nil }
        var assignments=[String:Evidence](),finding:Evidence?,endpoint="",names=[String]()
        for row in sentences {
            try Task.checkCancellation()
            let s=row.quote.lowercased()
            if let m=s.wholeMatch(of:#/(?:(?:patients|participants|subjects) (?:of|in) |the )?(((?:group|arm) [a-z0-9]{1,4}) (?:received|was given|was assigned to) .+)\./#),
               let index=groups.firstIndex(of:String(m.2)) {
                guard m.1==roles[index],!TrialMeasurement.unsafeScale(row.quote),
                      !PolarEvidence.nonAssertion(row.quote) else { return nil }
                if assignments[groups[index]]==nil { assignments[groups[index]]=row }
            }
            guard let m=row.quote.wholeMatch(of:#/(?i)(?:the )?([^,;]+?) (?:of|in) (?:the )?((?:group|arm) [a-z0-9]{1,4}) (?:was|were) (?:slightly |significantly )?(higher|lower|greater) than (?:that in |in )?(?:the )?((?:group|arm) [a-z0-9]{1,4})(?: \(p\s*[<>=]\s*0?\.\d+\))?(?:,? and both (?:of them )?were (?:obviously |significantly )?(?:higher|lower|greater) than (?:group|arm) [a-z0-9]{1,4}(?: \(p\s*[<>=]\s*0?\.\d+\))?)?(?: \(table \d+\))?\./#),
                  Set([m.2.lowercased(),m.4.lowercased()])==Set(groups),
                  frame.measurement.matches(String(m.1),pairedUnit:nil,visit:nil) else { continue }
            if let prior=finding {
                let normalized:(String)->String={ $0.lowercased().replacing(", and both",with:" and both").replacing(#/ \(table \d+\)\.$/#,with:".") }
                guard normalized(prior.quote)==normalized(row.quote) else { return nil }
                continue
            }
            finding=row
            endpoint=String(m.1)
            names=m.2.lowercased()==groups[0] ? [String(m.2),String(m.4)] : [String(m.4),String(m.2)]
        }
        guard let first=assignments[groups[0]],let second=assignments[groups[1]],let result=finding,
              first.page==second.page,first.origin?.section==second.origin?.section else { return nil }
        return link(first,result,[second],endpoint,[.init("Intervention label",names[0]),.init("Comparator label",names[1])])
    }

    // Thresholds are part of the population identity, not estimates.
    // Require complementary boundaries and an explicit endpoint expansion.
    private static func populationContrast(_ frame:TrialComparison,sentences:[Evidence],
        link:(Evidence,Evidence,[Evidence],String,[TrialReconstruction.Field])->Self?) throws -> Self? {
        let population=#/([\p{L} -]+ response) \(([≤≥<>])(\d+(?:\.\d+)? [a-z]+(?:\/[a-z]+)?)\) after treatment/#
        guard let a=frame.intervention.wholeMatch(of:population),
              let b=frame.comparator.wholeMatch(of:population),
              b.1=="no "+a.1,a.3==b.3,["≤>","<≥","≥<",">≤"].contains(String(a.2)+b.2),
              let metric=frame.outcome.wholeMatch(of:#/(improvement|change|reduction) in (?:the )?([\p{L} -]+) \(([a-z][a-z0-9]{1,7})\) score/#)
        else { return nil }
        let name=String(metric.2),key=metric.3.uppercased()
        let exposed=String(a.2)+a.3,other=String(b.2)+b.3
        var methods:Evidence?,definition:Evidence?,finding:Evidence?,endpoint=""
        for row in sentences {
            try Task.checkCancellation()
            let text=row.quote
            // Only the named scale, never the stated aim of a paper, can
            // serve as a term definition. Check conflicting expansions.
            for hit in text.matches(of:#/ \(([A-Z][A-Z0-9]{1,7})\)/#) where hit.1==key {
                let prefix=text[..<hit.range.lowerBound]
                guard let meaning=TrialGlossary.expansion(before:prefix,short:key) else { continue }
                guard meaning==name else { return nil }
                let phrase=String(prefix.suffix(name.count))+hit.0
                guard phrase.lowercased()==name+" ("+metric.3+")" else { continue }
                var term=row
                term.mark(phrase,question:"")
                if definition==nil,term.literalRange != nil { definition=term }
            }
            if let m=text.wholeMatch(of:#/(?i)(?:patients|participants|subjects) were (?:categorized|classified|defined) as (?:either )?responders \(([^()]+)\) or non-?responders \(([^()]+)\) based on (?:their )?([\p{L} -]+ response) (?:at the end of the treatment period|after treatment)\./#),
               m.3.lowercased()==a.1 {
                guard methods==nil,m.1==exposed,m.2==other else { return nil }
                methods=row
            }
            guard let m=text.wholeMatch(of:#/(?i)(?:patients|participants|subjects) with (?:a )?([\p{L} -]+ response) \(([^()]+)\) (?:exhibited|showed|had) (?:a )?(?:greater|smaller) ((?:improvement|change|reduction) in ([a-z][a-z0-9]+) scores?) from baseline(?: \(visit \d+\))?(?:: [^:]+: [^:]+?)? than those who did not have (?:a )?([\p{L} -]+ response) \(([^()]+)\)(?:: .+)?\./#),
                  m.1.lowercased()==a.1,m.5.lowercased()==a.1,m.4==key,
                  m.3.lowercased().hasPrefix(String(metric.1)+" in ") else { continue }
            guard finding==nil,m.2==exposed,m.6==other,
                  !text.lowercased().contains(#/\b(?:whereas|however|although|but|instead|except|only)\b/#) else { return nil }
            finding=row
            endpoint=String(m.3)
        }
        guard let setup=methods,let result=finding,let term=definition else { return nil }
        return link(setup,result,[term],endpoint,[.init("Responder criterion",exposed),
            .init("Non-responder criterion",other),.init("Endpoint",endpoint)])
    }

    // Recover the surrounding contrast for inspection. A list, grouped
    // result or mixed analysis must never supply an individual vote.
    static func contextual(_ frame:TrialComparison,sentences:[Evidence],glossary:TrialGlossary?) throws -> Self? {
        guard let head=sentences.first,sentences.allSatisfy({
            $0.book==head.book && $0.origin?.digest==head.origin?.digest && TrialGlossary.allowed($0) &&
            $0.literalRange != nil && $0.answerSpan==$0.quote
        }) else { return nil }
        typealias Field=TrialReconstruction.Field
        func review(_ kind:TrialReconstruction.Kind,_ setup:Evidence,_ result:Evidence,
                    _ endpoint:String,_ details:[Field]) -> Self? {
            guard setup.page != result.page || setup.offset != result.offset,
                  result.quote.contains(endpoint),!endpoint.isEmpty,
                  details.allSatisfy({ !$0.value.isEmpty && result.quote.contains($0.value) }),
                  [setup,result].allSatisfy({ !PolarEvidence.nonAssertion($0.quote) &&
                      !TrialMeasurement.unsafeScale($0.quote) &&
                      !$0.quote.lowercased().contains(#/\b(?:if|might|could|would|planned|previous study|other trial|hypothesized|expected)\b/#) })
            else { return nil }
            let record=TrialReconstruction(kind:kind,endpoint:endpoint,
                fields:details+[Field("Study context",setup.quote),Field("Reported result",result.quote)],
                anchors:[.init(role:"Study context",source:setup),.init(role:"Reported comparison",source:result)])
            return Self(assignment:setup,result:result,definitions:[],record:record,direct:nil)
        }
        var matches=[Self]()
        if !frame.unambiguous {
            let arms=frame.intervention.components(separatedBy:" and ")+[frame.comparator]
            guard let glossary,arms.count==3,Set(arms).count==3,
                  arms.allSatisfy({ $0.wholeMatch(of:#/[\p{L}\d-]+(?: [\p{L}\d-]+){0,6} (?:group|arm)/#) != nil &&
                      !$0.contains(#/\b(?:or|not|combined|either|without|plus)\b/#) }) else { return nil }
            let aliases=arms.map { glossary.spellings(for:$0) }
            guard aliases.allSatisfy({ $0.count==1 }),Set(aliases.flatMap(\.keys)).count==3 else { return nil }
            let allocations=sentences.filter {
                $0.quote.contains(#/(?i)\b(?:randomi[sz]ed|allocated|assigned) (?:to|into) /#) &&
                $0.quote.contains(#/ \([A-Z][A-Z0-9]{1,7}\)/#)
            }
            guard let setup=allocations.first,allocations.allSatisfy({ row in
                let text=row.quote.lowercased()
                return row.quote.matches(of:#/ \([A-Z][A-Z0-9]{1,7}\)/#).count==3 &&
                    !text.contains(#/\b(?:cross[ -]?over|factorial|combined|plus|subgroup|other trial|not)\b/#) &&
                    zip(arms,aliases).allSatisfy { role,keys in
                        guard let key=keys.keys.first else { return false }
                        return text.contains(" "+role+" ("+key.lowercased()+")")
                    }
            }) else { return nil }
            for row in sentences {
                try Task.checkCancellation()
                guard let m=row.quote.wholeMatch(of:#/(?i)(?:the )?([^,;]+?) in (?:the )?([A-Z0-9]+) and (?:the )?([A-Z0-9]+)( (?:at|after|by|over) \d+ (?:hours?|days?|weeks?|months?|years?))? (?:was|were) (?:not significantly different from|significantly (?:higher|lower) than) (?:the )?([A-Z0-9]+)\./#),
                      Set([String(m.2),String(m.3)])==Set(aliases.prefix(2).flatMap(\.keys)),
                      aliases[2][String(m.5)] != nil else { continue }
                let name=String(m.1),visit=m.4.map { TrialMeasurement.normalized(String($0)) }
                let target=frame.measurement.name.replacing(#/^changes in /#,with:"change in ")
                guard TrialMeasurement.normalized(name).replacing(#/^changes in /#,with:"change in ")==target,
                      frame.measurement.unit==nil,frame.measurement.visit==visit else { continue }
                var details=[Field("Joint arms",String(m.2)),Field("Joint arms",String(m.3)),Field("Comparator",String(m.5))]
                if let visit=m.4 { details.append(Field("Visit",String(visit.dropFirst()))) }
                if let path=review(.grouped,setup,row,name,details) { matches.append(path) }
            }
        } else if let target=frame.outcome.wholeMatch(of:#/(.+) \((patients with [\p{L}\d -]+)\)/#),
                  let scope=TrialAnalysis.split(String(target.1)) {
            // Keep each predicate attached to its own population. The
            // bracketed estimates are not necessarily for that population.
            let definitions=sentences.filter {
                let s=$0.quote.lowercased()
                return s.contains("comparison of ") && s.contains(frame.intervention+" and "+frame.comparator+" in "+target.2)
            }
            guard definitions.count==1,let setup=definitions.first,
                  let a=frame.intervention.firstMatch(of:#/ \(([\w/-]+)\)$/#),
                  let b=frame.comparator.firstMatch(of:#/ \(([\w/-]+)\)$/#),a.1 != b.1 else { return nil }
            for row in sentences {
                try Task.checkCancellation()
                guard let m=row.quote.wholeMatch(of:#/(?i)([\w/-]+)(?: treatment)? was (.+?) and (.+?) to ([\w/-]+)(?: treatment)? (?:with regard to|for) ([^,;\[\]]+?)(?: \[[^\[\]]+\])?\./#),
                      m.1.lowercased()==a.1,m.4.lowercased()==b.1,
                      TrialMeasurement(scope.body).matches(String(m.5),pairedUnit:nil,visit:nil) else { continue }
                let clauses=[m.2,m.3].compactMap { phrase -> (String,String)? in
                    guard let part=TrialAnalysis.split(phrase.lowercased()),
                          ["noninferior","non-inferior","superior","inferior"].contains(part.body) else { return nil }
                    return (part.set,String(phrase))
                }
                guard Set(clauses.map(\.0)).count==2,let selected=clauses.first(where:{ $0.0==scope.set }) else { continue }
                let details=[Field("Intervention",String(m.1)),Field("Comparator",String(m.4)),Field("Analysis statement",selected.1)]
                if let path=review(.qualified,setup,row,String(m.5),details) { matches.append(path) }
            }
        } else if frame.intervention.hasSuffix(" group"),frame.comparator.hasSuffix(" group"),
                  frame.measurement.visit==nil,frame.measurement.unit==nil {
            let definitions=sentences.filter {
                let s=$0.quote.lowercased()
                return s.contains("("+frame.intervention+") were compared with ") &&
                    s.contains("("+frame.comparator+")") && s.matches(of:#/\bgroups?\b/#).count==2
            }
            guard definitions.count==1,let setup=definitions.first else { return nil }
            for row in sentences {
                try Task.checkCancellation()
                guard let m=row.quote.wholeMatch(of:#/(?i)([^;]+, [^;]+) (?:showed|had) no (?:significant )?differences? between the two groups\./#)
                else { continue }
                let items=m.1.components(separatedBy:", ").map { $0.replacing(#/^and /#,with:"") }
                let hits=items.filter { $0.lowercased()==frame.measurement.name }
                guard hits.count==1,items.count>=3,items.count<=10 else { continue }
                if let path=review(.listed,setup,row,hits[0],[Field("Reported outcomes",String(m.1))]) { matches.append(path) }
            }
        }
        return matches.count==1 ? matches.first : nil
    }

    // Reject competing allocations even when the other comparison
    // mentions only one (or neither) of the requested treatments.
    private static func competingDesign(_ text:String) -> Bool {
        text.contains(#/\b(?:factorial|cross[ -]?over|re[- ]?randomi[sz]ed|third (?:arm|group)|(?:three|four|five|[3-9]|multiple)[ -](?:treatment )?(?:arms?|groups?))\b|\b\d+\s*:\s*\d+\s*:\s*\d+\b/#)
    }

    private static func allocation(_ raw:String,arms:(String,String)) -> Bool {
        // Each substitution has already passed Arm.match. A whole
        // allocation, not proximity in two separate lists, is required.
        guard !raw.contains("@") else { return false }
        let text=raw.replacingOccurrences(of:arms.0,with:"@a@")
            .replacingOccurrences(of:arms.1,with:"@b@")
            .lowercased().split(whereSeparator:\.isWhitespace).joined(separator:" ")
        guard text.contains("@a@"),text.contains("@b@"),
              !text.contains(#/\b(?:not|except|other|another|sequentially|subgroup|switch(?:ed)?|combination|plus|additional|control period|previous|prior)\b/#) else { return false }
        if text.wholeMatch(of:#/(?:the )?(?:\d+ )?(?:eligible |enrolled )?(?:participants|patients|subjects|adults|children|volunteers) (?:were (?:randomly )?(?:randomi[sz]ed|allocated|assigned) (?:1:1 )?to (?:receive )?|received )(?:either )?(?:(?:the|a|an) )?@[ab]@ (?:or|versus) (?:(?:the|a|an) )?@[ab]@(?: for (?:between )?(?:\d+|one|two|three)(?: and (?:\d+|two|three))? (?:days?|weeks?|months?|years?|[\p{L} -]+ seasons?)(?: from \d{4} to \d{4})?(?: during the (?:controlled )?trial)?)?\./#) != nil { return true }
        if text.wholeMatch(of:#/we conducted a[n]? [^.;]*\btwo[- ]arm randomi[sz]ed (?:clinical )?trial to compare (?:the effects of )?(?:a \d+[- ](?:day|week|month|year) intervention of )?(?:a |an |the )?@[ab]@ (?:with|versus) (?:those of )?(?:a |an |the )?@[ab]@ on [^.;]+?\./#) != nil { return true }
        // Named regimens may include nested dose descriptions. Retain
        // them in full; never transfer the estimate to a component drug.
        guard arms.0.lowercased().hasSuffix(" regimen"),arms.1.lowercased().hasSuffix(" regimen"),
              text.contains(#/\brandomi[sz]ed \(1:1\) \d+ [^;@]*\b(?:patients|participants|adults) to either /#),
              text.matches(of:#/\bor\b/#).count==1 else { return false }
        let end=text.components(separatedBy:" to either ").last ?? ""
        let labels=end.components(separatedBy:" or ")
        return labels.count==2 && labels.allSatisfy {
            $0.wholeMatch(of:#/(?:a |an |the )?@[ab]@ \((?:[^()@;]|\([^()@;]*\))+\)\.?/#) != nil
        }
    }

    // A shared final noun ("a red or a blue treatment") is only a
    // corroborating allocation, never the source of a missing arm name.
    private static func repeats(_ s:String,arms:(String,String)) -> Bool {
        guard let line=s.lowercased().wholeMatch(of:#/(?:by using a computer-generated 1:1 randomi[sz]ation, )?(?:participants|subjects|patients|adults|volunteers|children) were (?:randomly )?(?:randomi[sz]ed|assigned|allocated) (?:1:1 )?to (?:receive )?(?:either )?(?:an? )?([\p{L}-]+(?: [\p{L}-]+)*) or (?:an? )?([\p{L}-]+(?: [\p{L}-]+)*)\./#)
        else { return false }
        let full=Set([arms.0.lowercased(),arms.1.lowercased()])
        let x=String(line.1),y=String(line.2)
        if full==[x,y] { return true }
        guard let noun=y.split(separator:" ").last,["diet","therapy","treatment","regimen","program"].contains(noun)
        else { return false }
        return full==[x+" "+noun,y]
    }

    // A shared observation is a single field, never a pair of synthetic
    // arm estimates. A shared change is not a test of a group difference.
    private static func shared(_ text:String,measurement:TrialMeasurement,arms:(String,String)) -> [TrialReconstruction.Field]? {
        typealias Field=TrialReconstruction.Field
        guard measurement.unit==nil else { return nil }
        if let m=text.wholeMatch(of:#/(?i)((?:at|after|over|by) (?:\d+[ -](?:days?|weeks?|months?|years?)|(?:day|week|month|year) \d+)), there was (?:a |an )?((\d+(?:\.\d+)?)\s*% ([\p{L}-]+(?: [\p{L}-]+){0,6}?) (?:reduction|increase|decrease|change)) in both (?:treatment )?(?:groups|arms)\./#),
           let value=Double(m.3),value<=100,measurement.spellings.contains(TrialMeasurement.normalized(String(m.4))),
           measurement.visit==nil || measurement.visit==TrialMeasurement.normalized(String(m.1)) {
            return [Field("Visit",String(m.1)),Field("Shared observation",String(m.2))]
        }
        guard let m=text.wholeMatch(of:#/(?i)(.+?) ((?:at|after|over|by) (?:\d+[ -](?:days?|weeks?|months?|years?)|(?:day|week|month|year) \d+)) (?:was|were) identical in both (?:groups|arms) \(([^,;]+), (\d+(?:\.\d+)?)% and ([^,;]+), (\d+(?:\.\d+)?)%(?:; table\s+\d+)?\)\./#),
              measurement.matches(String(m.1),pairedUnit:"%",visit:TrialMeasurement.normalized(String(m.2))),
              let x=Double(m.4),let y=Double(m.6),x==y,x<=100 else { return nil }
        func matches(_ label:Substring,_ arm:String) -> Bool {
            let full=arm.replacing(#/(?i) regimen$/#,with:"")
            if label.lowercased()==full.lowercased() { return true }
            guard let short=full.firstMatch(of:#/ \(([A-Z]{2,8})\)$/#) else { return false }
            return label==short.1
        }
        let forward=matches(m.3,arms.0) && matches(m.5,arms.1)
        let reverse=matches(m.3,arms.1) && matches(m.5,arms.0)
        guard forward != reverse else { return nil }
        let a=Field(String(m.3),String(m.4)+"%"),b=Field(String(m.5),String(m.6)+"%")
        return [Field("Visit",String(m.2)),forward ? a : b,forward ? b : a]
    }

    // Parse only literal, independently timed statistics. A p-value is
    // a reported test, not evidence of a direction. Keep the full sentence
    // as the anchor and expose only the visit requested by the reader.
    private struct VisitSeries {
        typealias Field=TrialReconstruction.Field
        let fields:[Field]

        private struct Statistic {
            let kind:String
            let values:[Field]
            init?(_ text:String) {
                func number(_ value:Substring) -> Double? {
                    Double(value.replacing("−",with:"-"))
                }
                guard let test=text.firstMatch(of:#/(?i)(p\s*([=<>])\s*(0?\.\d+|[01](?:\.0+)?))$/#),
                      let p=Double(test.3),(0...1).contains(p),
                      !(test.2=="<" && p==0),!(test.2==">" && p==1) else { return nil }
                var output=[Field]()
                let prefix=text[..<test.range.lowerBound]
                if prefix.isEmpty {
                    kind="test"
                } else {
                    guard let m=prefix.wholeMatch(of:#/(?i)((OR|RR|HR|MD)\s*=?\s*([+−-]?\d+(?:\.\d+)?))[,;]\s*(95\s*%\s*CI\s*[:=]?\s*([+−-]?\d+(?:\.\d+)?)\s*(?:to|[-–,])\s*([+−-]?\d+(?:\.\d+)?))[,;]\s*/#),
                          let center=number(m.3),let lo=number(m.5),let hi=number(m.6),
                          lo.isFinite,hi.isFinite,lo<=center,center<=hi,
                          m.2.lowercased()=="md" || lo>0 else { return nil }
                    kind=m.2.lowercased()
                    output.append(.init("Reported contrast",String(m.1)))
                    output.append(.init("Confidence interval",String(m.4)))
                }
                output.append(.init("Reported test",String(test.1)))
                values=output
            }
        }

        init?(_ raw:String,endpoint:NSRange,measurement:TrialMeasurement) {
            guard let requested=measurement.visit,measurement.unit==nil,!raw.contains("@") else { return nil }
            var text=(raw as NSString).replacingCharacters(in:endpoint,with:"@o@")
            let stats=text.matches(of:#/(?i)\b((?:at|by|after|over|within)\s+(?:\d+(?:[-–]\d+)?[ -](?:hours?|hrs?|h|days?|weeks?|months?|years?)|(?:day|week|month|year) \d+))\s+\(([^()]+)\)/#)
            guard (1...6).contains(stats.count) else { return nil }
            var selected=[Field](),visits=Set<String>(),kinds=Set<String>()
            for item in stats {
                let key=TrialMeasurement.normalized(String(item.1))
                guard visits.insert(key).inserted,let value=Statistic(String(item.2)) else { return nil }
                kinds.insert(value.kind)
                if key==requested { selected=[Field("Visit",String(item.1))]+value.values }
            }
            guard !selected.isEmpty,kinds.count==1 else { return nil }
            for item in stats.reversed() { text.replaceSubrange(item.range,with:"@v@") }
            let form=text.lowercased().split(whereSeparator:\.isWhitespace).joined(separator:" ")
                .replacing(#/@v@(?:(?:, |,? and |; )@v@)+/#,with:"@v@")
            guard form.wholeMatch(of:#/(?:the )?@o@ (?:was|were) (?:compared|assessed) between (?:the )?(?:two )?(?:groups|arms) @v@\./#) != nil ||
                  form.wholeMatch(of:#/(?:the )?(?:difference[s]? in @o@ between (?:the )?(?:two )?(?:groups|arms)|between[- ]group (?:difference|contrast)s? in @o@) (?:(?:was|were) (?:observed |reported )?)?@v@\./#) != nil ||
                  form.wholeMatch(of:#/(?:the )?@o@ (?:differed|did not differ|was similar|were similar) between (?:the )?(?:two )?(?:groups|arms) @v@\./#) != nil
            else { return nil }
            fields=selected
        }
    }

    private struct Arm {
        let pattern:NSRegularExpression
        init(_ name:String) throws {
            let label=name.replacing(#/ (?:arm|group)$/#,with:"")
            let escaped=NSRegularExpression.escapedPattern(for:label)
            // A plural in the question may name a singular treatment group.
            let singular=label.count>5 && label.hasSuffix("s") && !label.hasSuffix("ss")
            let term=singular ? "(?:"+escaped+"|"+String(escaped.dropLast())+"(?= (?:group|arm|preparation|treatment|therapy)))" : escaped
            pattern=try NSRegularExpression(pattern:#"(?<![\p{L}\p{N}-])\#(term)(?![\p{L}\p{N}]|-(?:controlled|free|naive|resistant)|\s+\d+(?:\.\d+)?\s*(?:[mu\u03bc]?g|ml)\b)"#,
                                            options:.caseInsensitive)
        }
        func match(_ s:String) -> NSRange? {
            let hits=pattern.matches(in:s,range:NSRange(location:0,length:s.utf16.count))
            guard hits.count==1 else { return nil }
            let r=hits[0].range
            let prefix=(s as NSString).substring(to:r.location).lowercased()
            guard !prefix.contains(#/\b(?:without|not|no|except|neither|non) (?:the )?$/#) else { return nil }
            return r
        }
    }

    // Extract only adjacent, explicitly labelled estimates. Never pair
    // percentages with treatments by position or split a CI into values.
    private static func estimates(_ s:String,_ a:Arm,_ b:Arm) -> [TrialReconstruction.Field] {
        let raw=s as NSString
        func observed(_ arm:Arm) -> (String,String,String)? {
            guard let position=arm.match(s) else { return nil }
            let before=raw.substring(to:position.location),name=raw.substring(with:position)
            guard let value=before.firstMatch(of:#/(?i)(?:^|[\s,])((?:\d+ \()?\d+(?:\.\d+)?\s*(%|days?|weeks?|months?|kg|mmhg)\)?) (?:of (?:those |patients |participants )?)?(?:in|for|with) (?:the )?$/#)
                else { return nil }
            let estimate=String(value.1),unit=String(value.2)
            guard estimate.contains("(")==estimate.hasSuffix(")") else { return nil }
            if unit=="%" {
                let part=estimate.split(separator:"(").last ?? ""
                guard let n=Double(part.prefix { $0.isNumber || $0=="." }),n<=100 else { return nil }
            }
            return (name,estimate,unit.lowercased())
        }
        guard let x=observed(a),let y=observed(b),x.2==y.2 else { return [] }
        return [.init(x.0,x.1),.init(y.0,y.1)]
    }

    static func paths(_ frame:TrialComparison,sentences:[Evidence],glossary:TrialGlossary?) throws -> [Self] {
        guard let head=sentences.first,frame.unambiguous,TrialGlossary.allowed(head),
              sentences.allSatisfy({ $0.book==head.book && $0.origin?.digest==head.origin?.digest &&
                  TrialGlossary.allowed($0) && $0.literalRange != nil }) else { return [] }
        let a=try Arm(frame.intervention),b=try Arm(frame.comparator)
        let endpoint=frame.measurement.name
        guard endpoint.count>=3,!["score","response","change","outcome","rate","improvement"].contains(endpoint) else { return [] }
        let measure=try NSRegularExpression(pattern:#"(?<![\p{L}\p{N}-])\#(NSRegularExpression.escapedPattern(for:endpoint))(?![\p{L}\p{N}])"#,options:.caseInsensitive)
        func pair(_ s:String) -> (String,String)? {
            guard let first=a.match(s),let second=b.match(s),NSIntersectionRange(first,second).length==0 else { return nil }
            let raw=s as NSString
            return (raw.substring(with:first),raw.substring(with:second))
        }
        func scope(_ text:String) -> Set<String> {
            Set(text.matches(of:#/\b(?:children|adults|women|men|adolescents|infants|elderly|newly diagnosed|responders|nonresponders|completers|per[ -]protocol|intention[ -]to[ -]treat|itt|mitt|subgroup|subset)\b/#).map { String($0.0) })
        }
        var assignments=[(source:Evidence,arms:(String,String),people:String,definitions:[Evidence])]()
        var results=[(source:Evidence,endpoint:String,definitions:[Evidence],named:Bool)]()
        var timed=[Evidence:VisitSeries]()
        var competing=false
        var otherDesign=false
        var allocations=[String:Evidence]()
        for source in sentences {
            try Task.checkCancellation()
            let s=source.quote,lower=s.lowercased()
            guard !PolarEvidence.nonAssertion(s),!TrialMeasurement.unsafeScale(s),
                  !lower.contains(#/\b(?:previous|prior|another|earlier|other) (?:studies|trials|study|trial)\b|\b(?:might|hypothetical|could|would|unless|planned|expected|if|should)\b/#) else { continue }
            let allocation=lower.contains(#/\b(?:randomi[sz]ed|assigned|allocated|received|treated with|given|enrolled|inserted in)\b/#)
            if Self.competingDesign(lower) { otherDesign=true }
            if allocation,lower.contains(#/\b(?:participants|subjects|patients|adults|volunteers|children) were (?:randomly )?(?:randomi[sz]ed|assigned|allocated) (?:1:1 )?to\b/#) {
                allocations[lower]=source
            }
            if allocation,let pop=s.firstMatch(of:#/(?i)\b(?:\d+(?:,\d{3})* )?(?:(?:eligible|healthy|adult|enrolled|randomi[sz]ed|newly diagnosed) )?(?:patients|participants|subjects|volunteers|adults|children|women|men|infants|eyes|students|individuals)\b/#) {
                if lower.contains(#/\b(?:three|four|3|4|multiple)[ -](?:arms?|groups?)\b|\bcross[ -]?over\b/#) { competing=true }
                let direct=pair(s)
                let expanded=direct==nil ? glossary?.expand(s,in:source) : nil
                if let arms=direct ?? expanded.flatMap({ pair($0.0) }),
                   !lower.contains(#/\b(?:combination|combined|plus|coadministered|neither|instead|excluded|not)\b/#),
                   lower.contains(#/\b(?:and|or|versus|vs|while|whereas)\b/#) {
                    let proofs=expanded?.1 ?? []
                    // Expansions are search hints, not quotations. Recover
                    // each spelling from its literal definition or abstain.
                    let literals=[s]+proofs.compactMap(\.answerSpan)
                    func spelling(_ value:String) -> String? {
                        for literal in literals {
                            if let range=literal.range(of:value,options:.caseInsensitive) { return String(literal[range]) }
                        }
                        return nil
                    }
                    if let left=spelling(arms.0),let right=spelling(arms.1) {
                        assignments.append((source,(left,right),String(pop.0),proofs))
                    }
                }
            }
            guard let hit=measure.firstMatch(in:s,range:NSRange(location:0,length:s.utf16.count)),
                  lower.contains(#/\d\s*%|\bp\s*[=<>]|\d\s*±|\b(?:ci|significant(?:ly)?|odds ratio|hazard ratio)\b/#) else { continue }
            if let series=VisitSeries(s,endpoint:hit.range,measurement:frame.measurement) {
                timed[source]=series
                results.append((source,(s as NSString).substring(with:hit.range),[],false))
                continue
            }
            // A failed timed comparison must not fall through to the
            // broader untimed group-reference matcher.
            if frame.measurement.visit != nil,
               lower.contains(#/\b(?:between (?:the )?(?:two )?(?:groups|arms)|between[- ]group)\b/#),
               lower.contains(#/\b(?:at|after|by|within|over) (?:week|day|month|year|\d)/#),
               lower.contains(#/\(\s*(?:or|rr|hr|md|p)\b/#) { continue }
            guard frame.measurement.reviewable(s) else { continue }
            let expanded=glossary?.expand(s,in:source)
            let both=lower.contains(#/\bin both (?:treatment )?(?:groups|arms)\b/#)
            guard both || lower.contains(#/\b(?:different|difference[s]?|significant(?:ly)?|similar|higher|lower|increased|reduced|decreased|greater|compared|versus|vs|between|than)\b/#) ||
                   !estimates(expanded?.0 ?? s,a,b).isEmpty else { continue }
            // Explicitly listed identical rates must still pass the
            // equality check, even when both arm names appear verbatim.
            let identical=both && lower.contains(#/\bidentical in both\b/#)
            let named = !identical && pair(s) != nil
            let aliases = !named && !identical && expanded.map { pair($0.0) != nil } == true
            let collective=both || lower.contains(#/\bbetween (?:the )?(?:(?:two|both) )?(?:treatment )?(?:groups|arms)\b/#)
            guard named || aliases || collective else { continue }
            results.append((source,(s as NSString).substring(with:hit.range),aliases ? expanded?.1 ?? [] : [],named || aliases))
        }
        guard !competing,!assignments.isEmpty,!results.isEmpty else { return [] }
        // Repeated descriptions need a common population and no competing
        // sample sizes, dose schedules or arm counts. Use the most specific
        // population description, never sum sample sizes across passages.
        let unique=Set(assignments.map { $0.source.quote }).count==1
        if !unique {
            let groups=Set(assignments.map { $0.people.lowercased().split(separator:" ").last })
            let totals=Set(assignments.compactMap { Int($0.people.prefix(while:\.isNumber)) })
            let strata=Set(assignments.map { scope($0.source.quote.lowercased()) })
            let arms=Set(assignments.map { [$0.arms.0.lowercased(),$0.arms.1.lowercased()] })
            let doses=Set(assignments.map { item in
                item.source.quote.lowercased().matches(of:#/\b(?:\d+(?:\.\d+)?\s*(?:mg|g|ml|mcg)|bid|tid|qid|daily|weekly)\b/#).map { String($0.0) }
            })
            guard groups.count==1,totals.count<=1,strata.count==1,arms.count==1,doses.count==1,
                  assignments.allSatisfy({ !$0.source.quote.lowercased().contains(#/\bn\s*=|\bstudy [a-z0-9]\b/#) }) else { return [] }
        }
        guard let assignment=assignments.max(by:{ $0.people.count<$1.people.count }) else { return [] }
        let methods=assignment.source,people=scope(methods.quote.lowercased())
        var paths=[Self]()
        for item in results {
            let result=item.source
            let text=result.quote.lowercased()
            // A defined responder threshold is an endpoint qualifier,
            // unlike an analysis performed only among prior responders.
            let populationText=text.contains(#/\d+%\s+change (?:in|on)\b/#) ?
                text.replacing(" (responders)",with:"") : text
            guard methods != result,methods.quote != result.quote,
                  methods.page != result.page || methods.offset != result.offset,
                  !item.definitions.contains(where:{ $0.book != head.book || $0.origin?.digest != head.origin?.digest }),
                  scope(populationText).isSubset(of:people) else { continue }
            let labels=methods.quote.lowercased()
            let exclusive=labels.contains(#/\b(?:either|two groups|two arms|1:1|randomi[sz]ed to|assigned to)\b/#) &&
                !labels.contains(#/\b(?:subgroup|subset|other groups|another arm)\b/#) &&
                labels.matches(of:#/\b(?:or|versus|and)\b/#).count==1
            var detail=[TrialReconstruction.Field]()
            var corroboration=[Evidence]()
            if !item.named {
                guard unique,!otherDesign else { continue }
                let others=allocations.filter { $0.key != labels }
                guard others.count<=1 else { continue }
                if let other=others.first {
                    guard Self.repeats(other.key,arms:assignment.arms) else { continue }
                    corroboration.append(other.value)
                }
                let exact=Self.allocation(methods.quote,arms:assignment.arms)
                if let series=timed[result] {
                    guard exact else { continue }
                    detail=series.fields
                } else if text.contains(#/\bin both (?:treatment )?(?:groups|arms)\b/#) {
                    guard exact,let shared=Self.shared(result.quote,measurement:frame.measurement,arms:assignment.arms)
                    else { continue }
                    detail=shared
                } else if !exclusive && !exact { continue }
            }
            var anchors=[TrialReconstruction.Anchor(role:"Population and allocation",source:methods)]
            var definitions=[Evidence]()
            for source in assignment.definitions+item.definitions+corroboration where source != methods && source != result {
                if !definitions.contains(source) { definitions.append(source) }
            }
            guard definitions.allSatisfy({ $0.book==head.book && $0.origin?.digest==head.origin?.digest &&
                                           $0.literalRange != nil && TrialGlossary.allowed($0) }) else { continue }
            anchors+=definitions.map { .init(role:"Group definition",source:$0) }
            anchors.append(.init(role:"Outcome and estimates",source:result))
            var fields=[TrialReconstruction.Field("Study population",assignment.people),
                        .init("Intervention",assignment.arms.0),.init("Comparator",assignment.arms.1)]
            fields+=item.named ? estimates(result.quote,a,b) : detail
            fields.append(.init("Allocation",methods.quote))
            fields.append(.init("Reported result",result.quote))
            let record=TrialReconstruction(kind:item.named ? .cohort : .collective,endpoint:item.endpoint,
                                           fields:fields,anchors:anchors)
            // Only an independently explicit, named finding may enter the
            // verifier. A proxy, a group reference or a p-value cannot.
            let direction=unique && item.named && definitions.isEmpty && scope(result.quote.lowercased())==people ?
                frame.bind(result.quote) : nil
            paths.append(Self(assignment:methods,result:result,definitions:definitions,record:record,direct:direction))
        }
        // Multiple reports at the same visit cannot be settled by order.
        let visits=paths.compactMap { timed[$0.result]?.fields }
        if let first=visits.first,visits.contains(where:{ $0 != first }) {
            paths.removeAll { timed[$0.result] != nil }
        }
        return Array(paths.sorted { ($0.direct == nil ? 1 : 0,$0.result.page,$0.result.offset ?? 0) <
                                    ($1.direct == nil ? 1 : 0,$1.result.page,$1.result.offset ?? 0) }.prefix(4))
    }
}

extension TrialCohort {
    // A shortened adjunct label is unsafe if the same study also
    // describes the onset in the opposite order, even in different prose.
    static func opposingOnsets(_ frame:TrialComparison,_ rows:[Evidence]) throws -> [Evidence] {
        let roles=[frame.intervention,frame.comparator]
        guard frame.unambiguous,let combo=roles.first(where:{ $0.contains(" + ") }),
              let target=frame.outcome.wholeMatch(of:#/time (?:for|to) ([\p{L}-]+) after ([\p{L}-]+) (?:the )?([\p{L}-]+)/#)
        else { return [] }
        let drugs=combo.components(separatedBy:" + ")
        guard drugs.count==2,Set(drugs).count==2,roles.contains(drugs[0]) else { return [] }
        var seen=[Bool:Evidence]()
        for row in rows where row.quote.localizedCaseInsensitiveContains("onset") {
            try Task.checkCancellation()
            guard reviewableTreatment(row),
                  let m=row.quote.wholeMatch(of:#/(?i)(?:in (?:the )?([\p{L}-]+) group, )?(?:the )?onset (?:time )?of ([\p{L}-]+)(?: in the [\p{L} -]+?)? after ([\p{L}-]+) (?:the )?([\p{L}-]+) was (?:significantly )?(higher|longer|shorter|lower)(?: in (?:the )?([\p{L}-]+) group)? than (?:in )?(?:the )?([\p{L}-]+) group(?: which was significantly different| \(p\s*[=<]\s*0?\.\d+\))?\./#),
                  m.2.lowercased()==target.1,m.3.lowercased()==target.2,m.4.lowercased()==target.3,
                  (m.1==nil) != (m.6==nil),let first=(m.1 ?? m.6)?.lowercased(),
                  Set([first,m.7.lowercased()])==Set(drugs) else { continue }
            let positive=(first==drugs[0]) == ["higher","longer"].contains(m.5.lowercased())
            if let opposite=seen[!positive],row.book==opposite.book,row.origin?.digest==opposite.origin?.digest {
                return [opposite,row]
            }
            seen[positive]=row
        }
        return []
    }

    private struct Components {
        let setup:Evidence
        let keys:[Evidence]
        let result:Evidence
        let endpoint:String
        let fields:[TrialReconstruction.Field]
    }

    // The shared noun in "length and diameter of X" does not imply a
    // shared test. Conversely, "both treatments" must identify both arms.
    private static func components(_ frame:TrialComparison,_ sentences:[Evidence]) throws -> Components? {
        typealias Field=TrialReconstruction.Field
        let metric=frame.measurement.name
        func probability(_ raw:Substring) -> Bool {
            guard let p=Double(raw) else { return false }
            return p>0 && p<=1
        }
        func definition(_ term:String,_ short:String) throws -> Evidence? {
            var match:Evidence?
            let label=term+" ("+short+")"
            for row in sentences where row.quote.contains("("+short+")") {
                try Task.checkCancellation()
                for hit in row.quote.matches(of:#/ \(([A-Z][A-Z0-9]{1,9})\)/#) where hit.1==short {
                    let prefix=row.quote[..<hit.range.lowerBound]
                    // In a timed abbreviation, the digits represent the
                    // duration and the unit is not another initial.
                    if let timed=prefix.firstMatch(of:#/(?i) in \d+ seconds?$/#),
                       let expansion=TrialGlossary.expansion(before:prefix[..<timed.range.lowerBound],
                                                            short:String(short.prefix(while:{ $0.isLetter }))),
                       expansion+timed.0.lowercased() != term { return nil }
                    if let expansion=TrialGlossary.expansion(before:prefix,short:short),
                       expansion != term { return nil }
                }
                guard match==nil,reviewableTreatment(row),
                      let span=row.quote.range(of:label,options:.caseInsensitive),
                      span.lowerBound==row.quote.startIndex || !row.quote[row.quote.index(before:span.lowerBound)].isLetter,
                      row.quote[span].hasSuffix("("+short+")") else { continue }
                var key=row
                key.mark(String(row.quote[span]),question:"")
                if key.literalRange != nil { match=key }
            }
            return match
        }
        var found:Components?
        if let pair=metric.wholeMatch(of:#/([\p{L}-]+) and ([\p{L}-]+) of ([\p{L} -]{2,80})/#) {
            guard pair.1 != pair.2,!pair.3.contains(#/\b(?:and|or|not|without|except)\b/#) else { return nil }
            var keys=[Evidence]()
            var active=frame.intervention
            if let long=active.wholeMatch(of:#/([\p{L} -]+) \(([a-z]{2,8})\)( plus .+)/#) {
                let short=long.2.uppercased()
                guard let proof=try definition(String(long.1),short) else { return nil }
                keys=[proof];active=String(long.2)+long.3
            }
            let expected=[active,frame.comparator]
            guard expected.allSatisfy({ $0.count<=160 && !$0.contains(#/\b(?:and|or|not|except|without)\b/#) }),
                  active != frame.comparator else { return nil }
            var setup:Evidence?
            for row in sentences {
                try Task.checkCancellation()
                guard let arms=row.quote.wholeMatch(of:#/(?i)(?:the )?(?:patients|subjects|participants) were (?:allocated randomly|randomi[sz]ed|randomly assigned)(?: at a 1:1 ratio)? into two groups(?: as follows)?: \(1\) ([^;]+); and \(2\) ([^;]+)\./#) else { continue }
                guard setup==nil,Set([arms.1.lowercased(),arms.2.lowercased()])==Set(expected) else { return nil }
                setup=row
            }
            guard let setup else { return nil }
            let labels=expected.map { $0.replacing(#/ \([^()]+\)$/#,with:"") }
            guard Set(labels).count==2,labels.allSatisfy({ $0.hasSuffix(" group") }) else { return nil }
            for row in sentences where row.quote.localizedCaseInsensitiveContains(String(pair.3)) {
                try Task.checkCancellation()
                guard let m=row.quote.wholeMatch(of:#/(?i)(?:the )?([\p{L}-]+) \((p\s*[=<]\s*(0?\.\d+|1(?:\.0+)?))\) and ([\p{L}-]+) \((p\s*[=<]\s*(0?\.\d+|1(?:\.0+)?))\) of ([\p{L} -]+?) were (?:numerically )?(?:decreased|increased|lower|higher) in (?:the )?([\p{L} -]+? group)(?:, whereas no difference in ([\p{L} -]+?) \(p\s*=\s*(0?\.\d+)\) between the two groups was found| (?:compared with|than in) (?:the )?([\p{L} -]+? group))\./#),
                      m.7.lowercased()==pair.3,Set([m.1.lowercased(),m.4.lowercased()])==Set([String(pair.1),String(pair.2)]) else { continue }
                guard found==nil,labels.contains(m.8.lowercased()),probability(m.3),probability(m.6) else { return nil }
                if let other=m.11 {
                    guard other.lowercased() != m.8.lowercased(),labels.contains(other.lowercased()) else { return nil }
                } else {
                    guard let third=m.9,third.lowercased() != pair.1,third.lowercased() != pair.2,
                          let p=m.10,probability(p) else { return nil }
                }
                let fields=[Field("Endpoint 1",String(m.1)),Field("Test 1",String(m.2)),
                            Field("Endpoint 2",String(m.4)),Field("Test 2",String(m.5)),
                            Field("Reported group",String(m.8))]
                found=Components(setup:setup,keys:keys,result:row,endpoint:String(m.7),fields:fields)
            }
        } else if let arms=frame.intervention.wholeMatch(of:#/([\p{L}/-]+) and ([\p{L}/-]+)/#),
                  let name=metric.wholeMatch(of:#/([\p{L} -]+) \(([a-z]+)([1-9]\d?)\)/#) {
            let short=name.2.uppercased()+name.3
            let full=String(name.1)+" in "+name.3+(name.3=="1" ? " second" : " seconds")
            let drugs=[String(arms.1),String(arms.2)]
            guard Set(drugs+[frame.comparator]).count==3,frame.comparator=="placebo",
                  let key=try definition(full,short) else { return nil }
            var setup:Evidence?
            for row in sentences where row.quote.localizedCaseInsensitiveContains("one of three") {
                try Task.checkCancellation()
                guard let a=row.quote.wholeMatch(of:#/(?i)(?:[^;]+, )?(?:patients|participants) received one of three (?:test )?treatments: (?:one|two|[1-9]\d*) inhalations? of ([\p{L}/-]+) \d+(?:\.\d+)?(?:\/\d+(?:\.\d+)?)? [µμum]g(?: \([^()]+\))?, (?:one|two|[1-9]\d*) inhalations? of ([\p{L}/-]+) \d+(?:\.\d+)?(?:\/\d+(?:\.\d+)?)? [µμum]g(?: \([^()]+\))? or placebo\./#) else { continue }
                guard setup==nil,Set([a.1.lowercased(),a.2.lowercased()])==Set(drugs) else { return nil }
                setup=row
            }
            guard let setup else { return nil }
            for row in sentences where row.quote.contains(short) {
                try Task.checkCancellation()
                guard let m=row.quote.wholeMatch(of:#/(?i)(?:at [^,;]+, )?(?:statistically )?significant (?:decreases|increases) in ([\p{L} -]+) were observed for ([\p{L}/-]+) and ([\p{L}/-]+) \(p\s*[=<]\s*(0?\.\d+) and p\s*[=<]\s*(0?\.\d+), respectively, versus placebo\), with (?:similar )?(?:rapid )?(?:increases|decreases) in ([a-z]+\d+) \(both active treatments (p\s*[=<]\s*(0?\.\d+)) versus placebo\)\./#),
                      m.6==short else { continue }
                guard found==nil,Set([m.2.lowercased(),m.3.lowercased()])==Set(drugs),
                      m.1.lowercased() != name.1,[m.4,m.5,m.8].allSatisfy(probability) else { return nil }
                found=Components(setup:setup,keys:[key],result:row,endpoint:String(m.6),
                    fields:[Field("First active arm",String(m.2)),Field("Second active arm",String(m.3)),
                            Field("Endpoint",String(m.6)),Field("Both active treatments",String(m.7))])
            }
        }
        // A ranking can identify an endpoint, not its significance. The
        // immediately preceding key must refer to the same count and series.
        if let arm=frame.intervention.wholeMatch(of:#/active ([\p{L}-]+) ([\p{L}0-9-]+)/#),
           frame.comparator=="sham "+arm.2,
           let endpoint=metric.wholeMatch(of:#/([\p{L}-]+) ([\p{L}-]+)/#) {
            let setup=sentences.filter {
                let s=$0.quote.lowercased()
                return s.contains("two separate test sessions") && s.contains("sham and "+frame.intervention+" on ")
            }
            guard setup.count==1,let assignment=setup.first else { return nil }
            for (key,row) in zip(sentences,sentences.dropFirst()) where row.quote.contains("effect size") {
                try Task.checkCancellation()
                guard key.page==row.page,let start=key.offset,let next=row.offset,
                      (1...3).contains(next-start-key.quote.utf16.count),
                      let a=key.quote.wholeMatch(of:#/For (\d+) of the \d+ ([\p{L}0-9 -]+), there was a significant main effect of ([\p{L}0-9-]+) \(sham 0 vs active 1\)[^;]*\./#),
                      a.3.lowercased()==arm.2,
                      let b=row.quote.wholeMatch(of:#/For these (\d+) ([\p{L}0-9 -]+), the (?:substantive )?effect of ([\p{L}0-9-]+), determined by effect size(?: \[\d+\])?, was largest for [^;]+, followed by ([^;]+)\./#),
                      a.1==b.1,a.2==b.2,a.3==b.3 else { continue }
                for item in b.4.matches(of:#/(?:^|, | and )([A-Z]{2,6}) ([\p{L}-]+)(?=,| and |$)/#)
                    where item.2.lowercased()==endpoint.2 {
                    guard found==nil,let proof=try definition(String(endpoint.1),String(item.1)) else { return nil }
                    let name=String(item.1)+" "+item.2
                    found=Components(setup:assignment,keys:[proof,key],result:row,endpoint:name,
                        fields:[Field("Ranked endpoint",name),Field("Group coding","sham 0 vs active 1")])
                }
            }
        }
        return found
    }

    private static func reviewableTreatment(_ row:Evidence) -> Bool {
        TrialGlossary.allowed(row) && row.literalRange != nil && !TrialMeasurement.unsafeScale(row.quote) &&
        !PolarEvidence.nonAssertion(row.quote) && !row.quote.lowercased().contains(
            #/\b(?:might|could|would|if|hypothetical|unless|previous study|other trial|instead|except|hypothesi[sz]ed)\b/#)
    }

    // These links explain why a differently named arm may be relevant.
    // They cannot supply a missing treatment to an inference vote.
    static func treatmentContext(_ frame:TrialComparison,sentences:[Evidence]) throws -> Self? {
        guard frame.measurement.visit==nil,frame.measurement.unit==nil,
              let head=sentences.first else { return nil }
        typealias Field=TrialReconstruction.Field
        let roles=[frame.intervention,frame.comparator]
        let metric=frame.measurement.name
        var selected:Self?
        func link(_ setup:Evidence,_ other:[Evidence],_ result:Evidence,_ name:String,_ details:[Field],
                  kind:TrialReconstruction.Kind = .treatmentContext) -> Self? {
            let rows=[setup]+other+[result]
            guard !name.isEmpty,result.quote.contains(name),setup.page != result.page || setup.offset != result.offset,
                  rows.allSatisfy({ $0.book==head.book && $0.origin?.digest==head.origin?.digest &&
                      reviewableTreatment($0) }),
                  details.allSatisfy({ f in !f.value.isEmpty && rows.contains { $0.answerSpan?.contains(f.value)==true } })
            else { return nil }
            let anchors=[TrialReconstruction.Anchor(role:"Treatment groups",source:setup)] +
                other.map { .init(role:"Treatment or endpoint definition",source:$0) } +
                [.init(role:"Observed result",source:result)]
            let record=TrialReconstruction(kind:kind,endpoint:name,
                fields:details+[Field("Reported result",result.quote)],anchors:anchors)
            return Self(assignment:setup,result:result,definitions:other,record:record,direct:nil)
        }
        if !frame.unambiguous || (frame.intervention.hasPrefix("active ") && frame.comparator.hasPrefix("sham ")) {
            guard let part=try components(frame,sentences) else { return nil }
            return link(part.setup,part.keys,part.result,part.endpoint,part.fields,
                        kind:frame.unambiguous ? .rankedOutcome : .componentTests)
        }
        if let combo=roles.first(where:{ $0.contains(" + ") }) {
            let drugs=combo.components(separatedBy:" + ")
            guard drugs.count==2,drugs[0] != drugs[1],roles.contains(drugs[0]),
                  drugs.allSatisfy({ $0.wholeMatch(of:#/[\p{L}-]{3,45}/#) != nil }) else { return nil }
            // A + B versus A: the short B label denotes the combination
            // only when the same base agent and dose appear in both arms.
            var allocation:Evidence?,regimen=""
            for row in sentences {
                try Task.checkCancellation()
                let s=row.quote
                let lower=s.lowercased()
                // An explicitly attributed allocation in the literature
                // is not another arm of this trial. Keep mixed reports out.
                if (lower.contains(#/^in (?:the|a) study (?:of|by) .+ \(\d+\)\.$/#) ||
                    s.contains(#/^[A-Z][\p{L}-]+(?: [A-Z][\p{L}-]+){1,3} conducted a study (?:about|of|on) /#)),
                   !lower.contains(#/\b(?:we|our|this|present|current|here)\b/#) { continue }
                if lower.contains(#/\b(?:third (?:group|arm)|three (?:groups|arms))\b/#) { return nil }
                guard s.localizedCaseInsensitiveContains(drugs[1]) else { continue }
                if let m=s.wholeMatch(of:#/(?i)(?:the )?first group(?: of \d+ (?:patients|subjects|participants))? received ((\d+(?:\.\d+)? (?:mg|mcg|g)) of ([\p{L}-]+)),? and (?:the )?second group(?:,| received) ((\d+(?:\.\d+)? (?:mg|mcg|g)) of ([\p{L}-]+) (?:with|plus) \d+(?:\.\d+)? (?:mg|mcg|g) of ([\p{L}-]+))\./#) {
                    guard allocation==nil,m.2==m.5,m.3.lowercased()==drugs[0],m.6.lowercased()==drugs[0],
                          m.7.lowercased()==drugs[1] else { return nil }
                    allocation=row;regimen=String(m.4)
                } else {
                    if lower.contains(#/\b(?:in a study (?:of|by|conducted)|previous study|et al\.)\b/#) &&
                        !lower.contains(#/\b(?:we|our (?:group|patients|participants)|this trial)\b/#) { continue }
                    let only=drugs[1]+" only"
                    if lower.contains(#/\b(?:monotherapy|randomi[sz]ed to|assigned to)\b/#) ||
                        lower.contains(drugs[1]+" alone") || lower.contains(only) ||
                        lower.contains("received "+drugs[1]) || lower.contains("given "+drugs[1]) ||
                        (lower.contains(drugs[1]+" group") && lower.contains(#/\breceived \d+(?:\.\d+)? (?:mg|mcg|g)\b/#)) {
                        return nil
                    }
                }
            }
            guard let setup=allocation else { return nil }
            let target=metric.replacing(#/^time (?:for|to) /#,with:"onset of ")
            for row in sentences where row.quote.contains("significantly") {
                guard let m=row.quote.wholeMatch(of:#/(?i)in (?:the )?([\p{L}-]+) group, (?:the )?([^,;]+?) was significantly (longer|shorter|higher|lower) than (?:in )?(?:the )?([\p{L}-]+) group \((p\s*([=<])\s*(0?\.\d+))\)\./#),
                      Set([m.1.lowercased(),m.4.lowercased()])==Set(drugs),m.2.lowercased()==target else { continue }
                guard selected==nil,let p=Double(m.7),p>0,p<0.05 || (p==0.05 && m.6=="<") else { return nil }
                selected=link(setup,[],row,String(m.2),[Field("Combination regimen",regimen),
                    Field("First group",String(m.1)),Field("Second group",String(m.4)),Field("Endpoint test",String(m.5))])
            }
        } else if roles.contains("normal saline"),let agent=roles.first(where:{ $0 != "normal saline" }) {
            // Never equate a generic placebo with saline. Require both
            // an allocation and preparation with matching dose and strength.
            var setup:Evidence?,key:Evidence?,dose="",strength="",prepared="",concentration=""
            for row in sentences {
                try Task.checkCancellation()
                let s=row.quote
                guard s.localizedCaseInsensitiveContains("saline") else { continue }
                if let m=s.wholeMatch(of:#/(?i)[^;]+ were (?:randomly assigned|randomi[sz]ed) to receive either ([\p{L}-]+) \((\d+(?:\.\d+)? [μµum]g\/kg)\) or (\d+(?:\.\d+)?%) normal saline\./#) {
                    guard setup==nil,m.1.lowercased()==agent else { return nil }
                    setup=row;dose=String(m.2);strength=String(m.3)
                } else if let m=s.wholeMatch(of:#/(?i)[^;]+ prepared syringes containing either ([\p{L}-]+) (\d+(?:\.\d+)? [μµum]g(?:\/kg| kg[−-]1)) \(([\p{L}-]+) group\) or (\d+(?:\.\d+)?%) saline \(placebo group\)(?:, all made to a total volume of \d+ ml)?\./#) {
                    guard key==nil,m.1.lowercased()==agent,m.3.lowercased()==agent else { return nil }
                    key=row;prepared=String(m.2).replacing(#/ kg[−-]1/#,with:"/kg");concentration=String(m.4)
                }
            }
            guard let allocation=setup,let preparation=key,dose==prepared,strength=="0.9%",strength==concentration else { return nil }
            for row in sentences where row.quote.localizedCaseInsensitiveContains(metric) {
                guard let m=row.quote.wholeMatch(of:#/(?i)(?:the )?median (?:interquartile range )?([\p{L} -]+?) (?:is|was) (?:worst|highest|lowest) for (?:the )?placebo group ((?:at|after) [^(),;]+?) \([\d.]+ \[[\d.]+[-–][\d.]+\]\) and ((?:in|at|after) [^(),;]+?) \([\d.]+ \[[\d.]+[-–][\d.]+\]\) which was significantly (?:attenuated|reduced|increased) by addition of ([\p{L}-]+) \([\d.]+ \[[\d.]+[-–][\d.]+\] and [\d.]+ \[[\d.]+[-–][\d.]+\]\) \(p = (0?\.\d+) and (0?\.\d+) respectively\)\./#),
                      m.1.lowercased()==metric,m.4.lowercased()==agent else { continue }
                let intervals=row.quote.matches(of:#/(?:\(|and )(\d+(?:\.\d+)?) \[(\d+(?:\.\d+)?)[-–](\d+(?:\.\d+)?)\]/#)
                guard intervals.count==4,intervals.allSatisfy({ hit in
                    guard let median=Double(hit.1),let low=Double(hit.2),let high=Double(hit.3) else { return false }
                    return high.isFinite && low<=median && median<=high
                }),selected==nil,m.2 != m.3,let p=Double(m.5),let q=Double(m.6),
                      p>0,p<0.05,q>0,q<0.05 else { return nil }
                selected=link(allocation,[preparation],row,String(m.1),[Field("Saline concentration",strength),
                    Field("First time",String(m.2)),Field("First p-value",String(m.5)),
                    Field("Second time",String(m.3)),Field("Second p-value",String(m.6))])
            }
        } else if metric.hasPrefix("performance in "),roles.contains("control") {
            // A nested list may include "Test" and "reverse Test". The
            // preceding boundary and complete test name are significant.
            let target=String(metric.dropFirst("performance in ".count))
            var allocation:Evidence?,active="",control=""
            for row in sentences where row.quote.contains(":") {
                try Task.checkCancellation()
                guard let m=row.quote.firstMatch(of:#/(?i)\btwo groups \(([\p{L} -]+) group: ([a-z0-9-]+) and ((?:waiting list |waitlist )?control) group: ([a-z0-9-]+)\)/#),
                      roles.contains(m.1.lowercased()) else { continue }
                guard allocation==nil,m.2 != m.4,m.2==m.2.uppercased(),m.4==m.4.uppercased() else { return nil }
                active=String(m.2);control=String(m.4);allocation=row
            }
            guard let setup=allocation else { return nil }
            for row in sentences where row.page != setup.page || row.offset != setup.offset {
                try Task.checkCancellation()
                for label in row.quote.matches(of:#/(?i:\bgroup): ([A-Z0-9-]+)\b/#)
                    where label.1==active || label.1==control { return nil }
            }
            for row in sentences where row.quote.localizedCaseInsensitiveContains(target) {
                try Task.checkCancellation()
                let text=row.quote
                guard text.contains(active),text.contains(control),
                      text.localizedCaseInsensitiveContains("performance") else { continue }
                let pairs=text.matches(of:#/(?:\(|; | and )([\p{L}\d -]+?):? ([A-Z0-9-]+) \((?i:mean) = ([−+-]?\d+(?:\.\d+)?)\) (?:vs\.?|versus) ([A-Z0-9-]+) \((?i:mean) = ([−+-]?\d+(?:\.\d+)?)\), ((?i:adjusted |unadjusted )?[pP] [=<>] (0?\.\d+|1(?:\.0+)?))(?=\)|; | and )/#)
                for pair in pairs where pair.1.lowercased()==target {
                    guard selected==nil,Set([String(pair.2),String(pair.4)])==Set([active,control]),
                          Double(pair.3.replacing("−",with:"-"))?.isFinite==true,
                          Double(pair.5.replacing("−",with:"-"))?.isFinite==true,
                          let p=Double(pair.7),p>0,p<=1,!(p==1 && pair.6.contains(">")) else { return nil }
                    let fields=[Field(String(pair.2),String(pair.3)),Field(String(pair.4),String(pair.5)),
                                Field("Endpoint test",String(pair.6))]
                    selected=link(setup,[],row,String(pair.1),fields)
                }
            }
        } else if let exposure=frame.intervention.wholeMatch(of:#/([\p{L}-]+) ([\p{L}-]+) \(([a-z]+\d*)\)/#),
                  frame.comparator=="placebo",
                  let outcome=metric.wholeMatch(of:#/([\p{L}-]+ of [\p{L}-]+) ([\p{L}-]+ [\p{L}-]+) \(([a-z]{2,6})\)/#) {
            // A short label in the question is not evidence. Require both
            // full terms in the paper, a matched exposure and placebo, and
            // an exact qualified endpoint. Do not infer a between-arm test.
            let drug=exposure.3.uppercased(),analyte=outcome.3.uppercased()
            guard drug != analyte else { return nil }
            let terms=[String(exposure.2)+" ("+drug+")",String(outcome.2)+" ("+analyte+")"]
            var definitions=[Evidence](),assignment:Evidence?
            for (term,key) in zip(terms,[drug,analyte]) {
                var proof:Evidence?
                for row in sentences where row.quote.contains("("+key+")") {
                    try Task.checkCancellation()
                    for hit in row.quote.matches(of:#/ \(([A-Z][A-Z0-9]{1,7})\)/#) where hit.1==key {
                        if let expansion=TrialGlossary.expansion(before:row.quote[..<hit.range.lowerBound],short:key),
                           !term.hasPrefix(expansion+" (") { return nil }
                    }
                    guard let range=row.quote.range(of:term,options:.caseInsensitive),
                          range.lowerBound==row.quote.startIndex || !row.quote[row.quote.index(before:range.lowerBound)].isLetter,
                          row.quote[range].hasSuffix("("+key+")") else { continue }
                    var anchor=row
                    anchor.mark(String(row.quote[range]),question:"")
                    if proof==nil,reviewableTreatment(anchor) { proof=anchor }
                }
                guard let proof else { return nil }
                definitions.append(proof)
            }
            for row in sentences where row.quote.contains(drug) {
                try Task.checkCancellation()
                if let m=row.quote.wholeMatch(of:#/(?i)[^;]+ were studied following \d+ (?:days|weeks|months) of ([a-z0-9]+) \(\d+(?:\.\d+)?\s*(?:mg|g|mcg)\) and matching placebo in a random, cross-?over design\./#),
                   m.1==drug {
                    guard assignment==nil else { return nil }
                    assignment=row
                }
            }
            guard let setup=assignment else { return nil }
            for row in sentences where row.quote.contains(drug) && row.quote.contains(analyte) {
                guard let m=row.quote.wholeMatch(of:#/([\p{L}-]+) ([A-Z0-9]+) (?:reduced|increased|decreased) [^,;]+, but had no effect on (?:[\p{L}-]+ or )?(([\p{L}-]+ of [\p{L}-]+) ([A-Z]+))\./#),
                      m.1.lowercased()==exposure.1,m.2==drug,m.4.lowercased()==outcome.1,m.5==analyte else { continue }
                guard selected==nil else { return nil }
                selected=link(setup,definitions,row,String(m.3),[Field("Study design",setup.quote),
                    Field("Treatment label",drug),Field("Endpoint label",analyte)])
            }
        }
        return selected
    }

    // Cross-sentence attribution is never an inference shortcut. Keep
    // the treatment key, definition and unmodified finding inspectable.
    static func scopedContrast(_ frame:TrialComparison,sentences:[Evidence],glossary:TrialGlossary?,
                               citations:[Evidence]) throws -> Self? {
        guard frame.unambiguous,frame.measurement.unit==nil,frame.measurement.visit==nil,
              let head=sentences.first,frame.measurement.name.count>=3 else { return nil }
        typealias Field=TrialReconstruction.Field
        let roles=[frame.intervention,frame.comparator]
        var found:Self?
        for result in sentences+citations where result.quote.contains("(") {
            try Task.checkCancellation()
            let text=result.quote
            guard text.contains(#/\b[pP]\s*[<=>]/#),!PolarEvidence.nonAssertion(text),
                  !TrialMeasurement.unsafeScale(text),
                  !text.lowercased().contains(#/\b(?:prior|adjusted|subgroup|baseline|interaction|possibly|could|may|might|expected|would|only|without|except|after|before|during)\b/#)
            else { continue }
            let context:Evidence,endpoint:String,fields:[Field],proofs:[Evidence]
            if let m=text.wholeMatch(of:#/(?i)there (?:was|were) no (?:statistically )?significant differences? in (?:the number of )?([^,;()]+?)(?: diagnosed)? between (?:the )?([\p{L}-]+) and (?:the )?([\p{L}-]+) (?:treatment )?(?:groups|arms) \(((\d+(?:\.\d+)?)% \[(\d+)/(\d+)\] (?:vs\.?|versus) (\d+(?:\.\d+)?)% \[(\d+)/(\d+)\]); (p\s*=\s*(0?\.\d+|1(?:\.0+)?))\)\.?/#) {
                // Descriptive arm labels must identify two distinct,
                // fully spelled treatments in a single allocation.
                let names=[m.2.lowercased(),m.3.lowercased()]
                let keys=roles.compactMap { $0.split(separator:" ").first.map(String.init) }
                guard Set(names).count==2,Set(keys)==Set(names),
                      roles.allSatisfy({ !$0.contains(where:\.isNumber) }),
                      keys.allSatisfy({ key in key.count>=4 && !["high","lower","higher","standard","combined","oral","daily","intravenous"].contains(key) &&
                          roles.filter { $0.split(separator:" ").contains(Substring(key)) }.count==1 }),
                      Self.validRate(m.5,m.6,m.7),Self.validRate(m.8,m.9,m.10),
                      let p=Double(m.12),p>=0.05,p<=1 else { continue }
                endpoint=String(m.1)
                let expanded=glossary?.expand(endpoint,in:result)
                guard frame.measurement.matches(expanded?.0 ?? endpoint,pairedUnit:nil,visit:nil) else { continue }
                proofs=expanded?.1 ?? []
                let allocations=sentences.filter { item in
                    let s=item.quote.lowercased()
                    guard s.contains(#/\b(?:randomi[sz]ed|assigned|allocated)\b/#),
                          !s.contains(#/\b(?:not|without|instead|cross[ -]?over|factorial|neither|combined|previous|prior|other study|plus)\b/#)
                    else { return false }
                    let parts=s.replacing(#/\.$/#,with:"").components(separatedBy:" or ")
                    guard parts.count==2 else { return false }
                    let identifiers=parts.compactMap { part -> String? in
                        let hits=roles.filter { role in (" "+part+" ").contains(" "+role+" ") }
                        return hits.count==1 ? hits[0] : nil
                    }
                    return Set(identifiers)==Set(roles)
                }
                guard allocations.count==1,let allocation=allocations.first else { continue }
                context=allocation
                let labels=[String(m.2),String(m.3)]
                fields=[Field("Intervention label",labels[names[0]==keys[0] ? 0 : 1]),
                        Field("Comparator label",labels[names[0]==keys[0] ? 1 : 0]),
                        Field("Reported pair",String(m.4)),Field("Endpoint test",String(m.11))]
            } else if let m=text.wholeMatch(of:#/(?i)([\p{L}\d -]+) (?:was|were) (?:higher|lower) (?:on|with|in) ([^,;()]+?) than (?:on|with|in) ([^,;()]+?)(?: by [\d.\/]+ [a-z\/]+)? \(p\s*[<=>]\s*0?\.\d+\)(?: as (?:was|were) ([\p{L}\d -]+) \([^();]+; p\s*[<=>]\s*0?\.\d+\))?, (?:while|whereas) ([\p{L}\d-]+) (?:was|were) (higher|lower) \(((\d+(?:\.\d+)?) (?:mg\/dl|mmol\/l|mmhg|bpm|kg|cm|mm|%)); (p\s*([<=>])\s*(0?\.\d+|1(?:\.0+)?))\)\./#) {
                // A shortened final metric can borrow a noun only from
                // a second statement reporting that exact pair and direction.
                let left=m.2.lowercased(),right=m.3.lowercased(),label=m.5.lowercased()
                let target=frame.measurement.name
                guard Set([left,right])==Set(roles),target==label || target.hasPrefix(label+" "),
                      m.5==m.5.uppercased(),m.5.count>=2,
                      !m.1.lowercased().split(separator:" ").contains(Substring(label)),
                      !(m.4 ?? "").lowercased().split(separator:" ").contains(Substring(label)),
                      let x=Double(m.8),x.isFinite,x>0,!m.7.hasSuffix("%") || x<=100,
                      let p=Double(m.11),p>0,p<=1,!(p==1 && m.10==">") else { continue }
                let corroborations=sentences.compactMap { item -> (Evidence,String)? in
                    guard let list=item.quote.lowercased().wholeMatch(of:#/in (?:the )?([^,]+?) (?:arm|group), (.+) compared with ([^,]+)\./#),
                          list.1==left,list.3==right else { return nil }
                    let hits=list.2.components(separatedBy:", ").compactMap { part -> String? in
                        guard let finding=part.wholeMatch(of:#/(?:and )?(.+?) (?:was )?(higher|lower)/#),
                              finding.1==target else { return nil }
                        return String(finding.2)
                    }
                    guard !hits.isEmpty else { return nil }
                    return (item,hits.count==1 ? hits[0] : "")
                }
                guard corroborations.count==1,let proof=corroborations.first,proof.1==m.6.lowercased() else { continue }
                context=proof.0
                endpoint=String(m.5)
                proofs=[]
                fields=[Field("First arm",String(m.2)),Field("Second arm",String(m.3)),
                        Field("Reported direction",String(m.6)),Field("Estimate",String(m.7)),
                        Field("Endpoint test",String(m.9))]
            } else { continue }
            let sources=[context]+proofs+[result]
            guard found==nil,context.page != result.page || context.offset != result.offset,
                  sources.allSatisfy({ $0.book==head.book && $0.origin?.digest==head.origin?.digest &&
                      TrialGlossary.allowed($0) && $0.literalRange != nil && !TrialMeasurement.unsafeScale($0.quote) &&
                      !PolarEvidence.nonAssertion($0.quote) }) else { return nil }
            let anchors=[TrialReconstruction.Anchor(role:"Comparison context",source:context)] +
                proofs.map { .init(role:"Definition",source:$0) } + [.init(role:"Reported result",source:result)]
            let record=TrialReconstruction(kind:.scopedContrast,endpoint:endpoint,
                fields:fields+[Field("Reported result",text)],anchors:anchors)
            found=Self(assignment:context,result:result,definitions:proofs,record:record,direct:nil)
        }
        return found
    }

    private static func validRate(_ percent:Substring,_ count:Substring,_ total:Substring) -> Bool {
        guard let p=Double(percent),let n=Int(count),let d=Int(total),d>0,n<=d,p<=100 else { return false }
        let places=percent.split(separator:".").dropFirst().first?.count ?? 0
        return abs(100*Double(n)/Double(d)-p)<=0.5*pow(10.0,-Double(places))+1e-10
    }
}

struct TrialStatistics {
    private let routePair:RouteComparison?
    private struct Mention {
        let range:NSRange
        let proofs:[Evidence]
    }
    private struct Role {
        let expression:NSRegularExpression
        let aliases:[String:[Evidence]]
        init(_ names:Set<String>,aliases:[String:[Evidence]]) throws {
            self.aliases=aliases
            let escaped=NSRegularExpression.escapedPattern(for:)
            let terms=names.filter { !$0.isEmpty }.sorted { $0.count>$1.count }.map { "(?i:"+escaped($0)+")" }
            let keys=aliases.keys.sorted { $0.count>$1.count }.map { key in
                key.first?.isUppercase==true ? escaped(key) : "(?i:"+escaped(key)+")"
            }
            let choices=(terms+keys).joined(separator:"|")
            expression=try NSRegularExpression(pattern:#"(?<![\p{L}\p{N}-])(?:\#(choices))(?![\p{L}\p{N}]|-(?i:free|naive|resistant|controlled))"#)
        }
        func match(_ text:String) -> Mention? {
            let s=text as NSString
            let hits=expression.matches(in:text,range:NSRange(location:0,length:s.length))
            guard hits.count==1 else { return nil }
            let r=hits[0].range,word=s.substring(with:r)
            guard !s.substring(to:r.location).lowercased().contains(#/\b(?:not|non|without|no|except|neither) (?:the )?$/#) else { return nil }
            return Mention(range:r,proofs:aliases[word] ?? aliases[word.lowercased()] ?? [])
        }
    }
    private let treatment,control,endpoint:Role
    private let measurement:TrialMeasurement
    private let requestedPhase:Phase?
    private let needsBaseline:Bool
    private let population:String?
    private let analysis:String?
    private let extraUnit:String?
    private static let analysisLabel=TrialAnalysis.label

    // This distinction is only for the quoted review record. In
    // particular, a change is not a final value or an inference vote.
    private enum Phase {
        case baseline, change, absolute, relative, reduction, final
        var isChange:Bool { self != .baseline && self != .final }

        static func changeType(_ qualifier:Substring?) -> Phase {
            guard let qualifier else { return .change }
            return qualifier.lowercased()=="absolute" ? .absolute : .relative
        }

        static func request(_ name:String) -> (Phase?,String) {
            if let m=name.wholeMatch(of:#/(?:mean )?(?:(absolute|percent|percentage|relative) )?change (?:from baseline )?in (.+?)(?: from baseline)?/#) {
                return (changeType(m.1),String(m.2))
            }
            if let m=name.wholeMatch(of:#/(?:mean )?(?:decrease|reduction) in (.+)/#) {
                return (.reduction,String(m.1))
            }
            if let m=name.wholeMatch(of:#/(.+?) (?:change(?: from baseline)?|at baseline|at endpoint)/#) {
                let phase:Phase=name.hasSuffix("at baseline") ? .baseline : name.hasSuffix("at endpoint") ? .final : .change
                return (phase,String(m.1))
            }
            if let m=name.wholeMatch(of:#/(baseline|final|endpoint) (.+)/#) {
                return (m.1=="baseline" ? .baseline : .final,String(m.2))
            }
            return (nil,name)
        }
    }

    private struct PhaseCue {
        let phase:Phase
        let literal:String
        let fromBaseline:Bool

        // Bind a cue to the endpoint, not to an arm, adjustment variable,
        // or another result elsewhere in the sentence.
        init?(_ text:String) {
            guard let target=text.range(of:"@o@") else { return nil }
            let before=text[..<target.lowerBound],after=text[target.upperBound...]
            if let m=before.firstMatch(of:#/(?i)\b((?:(?:adjusted|least squares(?:\s*\(\s*LS\s*\))?)\s+)?(?:mean\s+)?(?:(absolute|percent|percentage|relative)\s+)?change(?:\s+from\s+baseline)?)\s+in\s+(?:the\s+)?$/#) {
                phase=Phase.changeType(m.2)
                literal=String(m.1)
            } else if let m=after.firstMatch(of:#/(?i)^\s+((?:(absolute|percent|percentage|relative)\s+)?change(?:\s+from\s+baseline(?:\s+to\s+(?:the\s+)?(?:study\s+)?endpoint)?)?)\b/#) {
                phase=Phase.changeType(m.2)
                literal=String(m.1)
            } else if let m=before.firstMatch(of:#/(?i)^(?:results\s*:\s*)?(?:the )?((?:overall )?(?:mean )?(?:decrease|reduction)) in (?:the )?$/#) {
                phase = .reduction
                literal=String(m.1)
            } else if let m=before.firstMatch(of:#/(?i)\b((?:at\s+)?(?:baseline|endpoint|final))\s*,?\s*(?:mean\s+)?$/#) {
                phase=m.1.lowercased().hasSuffix("baseline") ? .baseline : .final
                literal=String(m.1)
            } else if let m=after.firstMatch(of:#/(?i)^\s+(at\s+(baseline|endpoint))\b/#) {
                phase=m.2.lowercased()=="baseline" ? .baseline : .final
                literal=String(m.1)
            } else { return nil }
            fromBaseline=literal.lowercased().contains("from baseline") ||
                after.contains(#/(?i)^\s+from baseline\b/#)
        }
    }

    init?(_ frame:TrialComparison,glossary:TrialGlossary?) throws {
        guard frame.unambiguous,frame.measurement.name.count>=3 else { return nil }
        routePair=RouteComparison(frame)
        func arm(_ role:String) throws -> Role {
            let stem=role.replacing(#/ (?:arm|group|recipients)$/#,with:"")
            guard !stem.isEmpty else { throw LocalError("Empty treatment label.") }
            return try Role([role,stem],aliases:glossary?.spellings(for:role) ?? [:])
        }
        treatment=try arm(frame.intervention)
        control=try arm(frame.comparator)
        var target=frame.outcome
        if let label=target.firstMatch(of:#/ \(([^()]+)\)$/#),
           label.1.wholeMatch(of:Self.analysisLabel) != nil {
            analysis=TrialAnalysis.key(String(label.1))
            target.removeSubrange(label.range)
        } else if let scope=TrialAnalysis.split(target) {
            analysis=scope.set
            target=scope.body
        } else { analysis=nil }
        // Keep population identity separate from the endpoint and visit.
        // Never infer a subgroup from an arm name or from another clause.
        if let m=target.firstMatch(of:#/ (?:among|in) ((?:women|men|children|adults|participants|patients)(?: (?:with|aged|receiving) [\p{L}\d+.-]+(?: [\p{L}\d+.-]+){0,6}?)?)(?= (?:at|by|over|after|within) |$)/#) {
            population=String(m.1)
            target.removeSubrange(m.range)
        } else { population=nil }
        // These extra unit spellings belong only to the review parser,
        // not to the inference or preflight measurement model.
        if let match=target.firstMatch(of:#/ \((g|mg|mmol/mol)\)(?= (?:at|by|after|over|within) |$)/#) {
            extraUnit=String(match.1)
            target.removeSubrange(match.range)
        } else { extraUnit=nil }
        measurement=TrialMeasurement(target)
        guard extraUnit==nil || measurement.unit==nil else { return nil }
        let (phase,name)=Phase.request(measurement.name)
        requestedPhase=phase
        needsBaseline=phase?.isChange==true && measurement.name.contains("from baseline")
        guard name.count>=3 else { return nil }
        // Keep the literal spelling too: normalization converts e.g.
        // "4-year" into "4 year", but the source range must be exact.
        var forms=phase==nil ? measurement.spellings : TrialMeasurement(name).spellings
        if phase==nil && measurement.visit==nil { forms.insert(target) }
        var aliases=glossary?.spellings(for:phase==nil ? target : name) ?? [:]
        if phase==nil,let glossary {
            aliases.merge(glossary.spellings(for:measurement.name)) { original,_ in original }
        }
        endpoint=try Role(forms,aliases:aliases)
    }

    // Match a whole estimate. Keep the exact spelling for display and
    // convert to numbers only to check consistency, never to infer a result.
    private static let decimal=#"(?:\d+(?:\.\d+)?|\.\d+)"#
    private static let signed=#"[+\u2212-]?\#(decimal)"#

    // Validate two *printed* unit representations. No derived number
    // replaces a citation. Compare intervals at the precision printed.
    private static let dualUnit:NSRegularExpression? = {
        let unit=#"(?:kg|mg|g|mg\s*/\s*d[lL]|mmol\s*/\s*[lL]|mmol\s*/\s*mol|%)"#
        let value=#"((\#(signed))\s*(\#(unit)))"#
        return try? NSRegularExpression(pattern:#"(?<![\p{L}\p{N}.\u2212+-])\#(value)\s*([\[(])\s*\#(value)\s*([\])])"#)
    }()

    private func pairedUnits(_ text:String,target:String,phase:Phase?) -> String? {
        guard let pattern=Self.dualUnit else { return nil }
        let s=text as NSString
        let hits=pattern.matches(in:text,range:NSRange(location:0,length:s.length))
        if hits.isEmpty { return text }
        guard hits.count==2,phase != .relative else { return nil }
        let endpoint=TrialMeasurement.normalized(target)
        let mass=["mg":0.001,"g":1.0,"kg":1000.0]
        func scale(_ unit:String) -> (Double,Double)? {
            if let grams=mass[unit] { return (grams,0) }
            // NIDDK glucose conversion; NGSP/IFCC master equation.
            // The intercept cancels for a change from baseline.
            if ["glucose","blood glucose","fasting glucose","plasma glucose","fasting plasma glucose","fasting blood glucose","fpg"].contains(endpoint) {
                if unit=="mg/dl" { return (0.0555,0) }
                if unit=="mmol/l" { return (1,0) }
            }
            if ["hba1c","glycated hemoglobin","glycated haemoglobin"].contains(endpoint) {
                if unit=="%" { return (1,0) }
                if unit=="mmol/mol" { return (0.09148,phase?.isChange==true ? 0 : 2.152) }
            }
            return nil
        }
        var order=[String]()
        let reduced=NSMutableString(string:text)
        for hit in hits.reversed() {
            func field(_ i:Int) -> String { s.substring(with:hit.range(at:i)) }
            let units=[field(3),field(7)].map { $0.lowercased().filter { !$0.isWhitespace } }
            guard field(8)==(field(4)=="(" ? ")" : "]"),units[0] != units[1],
                  order.isEmpty || order==units,
                  (mass[units[0]]==nil)==(mass[units[1]]==nil),
                  let a=scale(units[0]),let b=scale(units[1]) else { return nil }
            order=units
            func point(_ i:Int,_ transform:(Double,Double)) -> (Double,Double)? {
                let raw=field(i)
                guard let x=Double(raw.replacing("−",with:"-")),x.isFinite else { return nil }
                let places=raw.split(separator:".").dropFirst().first?.count ?? 0
                return (x*transform.0+transform.1,0.5*transform.0*pow(10.0,-Double(places)))
            }
            guard let x=point(2,a),let y=point(6,b),x.0.isFinite,y.0.isFinite,
                  (x.0<0)==(y.0<0),abs(x.0-y.0)<=x.1+y.1+1e-10,
                  !units.contains("%") || (abs(x.0)<=100 && abs(y.0)<=100 && (phase == .change || x.0>=0)) else { return nil }
            if units.contains("mmol/mol"),phase != .change,
               field(2).contains(#/^[−-]/#) || field(6).contains(#/^[−-]/#) { return nil }
            let required=extraUnit ?? measurement.unit
            if let required,!units.contains(required) { return nil }
            reduced.replaceCharacters(in:hit.range,with:field(required==units[1] ? 5 : 1))
        }
        return String(reduced)
    }
    private static let words=["zero","one","two","three","four","five","six","seven","eight","nine",
                              "ten","eleven","twelve","thirteen","fourteen","fifteen","sixteen",
                              "seventeen","eighteen","nineteen"]
    private static let tens=["twenty","thirty","forty","fifty","sixty","seventy","eighty","ninety"]
    private static func written(_ text:String) -> Double? {
        let tokens=text.lowercased().split { $0==" " || $0=="-" }.map(String.init)
        guard let word=tokens.first else { return nil }
        if let index=words.firstIndex(of:word) { return Double(index) }
        guard let index=tens.firstIndex(of:word) else { return nil }
        let ones=tokens.count==2 ? words.firstIndex(of:tokens[1]) : 0
        return ones.map { Double((index+2)*10+$0) }
    }

    private static let estimate:NSRegularExpression? = {
        let digit=words[1...9].joined(separator:"|")
        let spelled=#"(?:\#(words.joined(separator:"|"))|(?:\#(tens.joined(separator:"|")))(?:[ -](?:\#(digit)))?)(?![\p{L}-])"#
        let integer=#"(?:\d+|\#(spelled))"#
        let exp=#"(?:\s*\(\s*[-\u2212]1\s*\)|\s*\^?[-\u2212]1|⁻¹)"#
        let perMass=#"(?:\s*/\s*kg|\s+kg\#(exp))"#
        let perTime=#"(?:\s*/\s*(?:min|h|day)|\s+(?:min|h|day)\#(exp))"#
        let rate=#"(?-i:(?:[munµμ]?g|mL|[mu]?mol|IU)\#(perMass)(?:\s+LBM)?(?:\#(perTime))?)"#
        let area=#"(?-i:J\s*/\s*cm(?:²|\^?2|\s*\(\s*2\s*\)))"#
        let unit=#"(?:\#(area)|\#(rate)|%|percent\b|percentage points?\b|(?-i:mmol\s*/\s*mol|(?:[munµμ]?g|[mu]?mol)\s*/\s*[munpd]?[lL]|[munµμ]?g|kg)|(?:days?|hours?|months?|years?|weeks?|minutes?|min|seconds?|mm\s*Hg|mg/day|mL|cm|mm|points?|IU|bpm|beats\s*/\s*min)\b)"#
        let level=#"(?<level>\d{1,2}(?:\.\d+)?)\s*(?:%|percent)\s*(?:CI|confidence interval(?:\s*\[\s*CI\s*\])?)\s*[:,]?\s*"#
        let bounds=#"(?<low>\#(signed))\s*%?\s*(?:to|,|[-\u2013])\s*(?<high>\#(signed))\s*%?"#
        let interval=#"(?:\#(level))?\#(bounds)"#
        let fraction=#"(?<part>\#(integer))(?:\s*/\s*|\s+of\s+)(?<base>\#(integer))"#
        let pct=#"(?<pct>\#(decimal))\s*%"#
        let nested=#"(?<open>[\[(])\s*(?:\#(fraction)|(?=[+\u2212.\d-])(?:\#(pct)(?:\s*;\s*(?=\d)|(?=\s*[\])])))?(?:\#(interval))?)\s*(?<close>[\])])"#
        let comma=#",\s*(?:(?<comma>\#(decimal))\s*%|(?<numerator>\d+)\s*/\s*(?<denominator>\d+))"#
        let count=#"(?:(?<separator>\s+of\s+|\s*/\s*)(?<total>\#(integer)))?"#
        let people=#"(?:patients|women|men|participants|subjects|pts)"#
        let population=#"(?:\s+of\s+(?:(?:the\s+)?(?<after>\d+)\s+)?\#(people)\b)?"#
        let point=#"(?:[+\u2212-]\s*)?\#(decimal)"#
        let pattern=#"(?<![\p{L}\p{N}.\u2212+-])(?<point>\#(point)|\#(spelled))\#(count)(?:\s+\#(people)(?=\s*\())?(?:\s*(?:±|\+/-)\s*(?<spread>\#(decimal)))?(?:\s*(?<unit>\#(unit)))?(?:\s*(?:\#(nested)|\#(comma)))?\#(population)(?![\p{L}\p{N}])"#
        return try? NSRegularExpression(pattern:pattern,options:.caseInsensitive)
    }()

    private struct Estimate {
        let literal,unit,scale:String
        let point:Double
        let confidence:Double?
        let interval,dispersion,countPercent,fraction:Bool

        init?(_ hit:NSTextCheckingResult,in text:NSString,pressure:Bool,change:Bool) {
            func group(_ name:String) -> String {
                let r=hit.range(withName:name)
                return r.location==NSNotFound ? "" : text.substring(with:r)
            }
            func number(_ name:String) -> Double? {
                let label=group(name)
                return Double(label.replacing("−",with:"-").filter { !$0.isWhitespace }) ?? TrialStatistics.written(label)
            }
            guard let p=number("point"),p.isFinite else { return nil }
            point=p
            literal=text.substring(with:hit.range)
            unit=group("unit")
            scale=unit.lowercased()=="percent" ? "%" : TrialMeasurement.normalized(unit)
                .replacing(#/\s*/\s*/#,with:"/").replacing("−",with:"-")
                .replacing(#/\s*\(\s*(-1|2)\s*\)/#,with: { String($0.1) })
            dispersion = !group("spread").isEmpty
            confidence=number("level")
            interval = !group("low").isEmpty
            if let confidence,!(confidence>0 && confidence<100) { return nil }
            let pct=number("pct") ?? number("comma")
            countPercent=pct != nil
            if let pct,!(0...100).contains(pct) || p<0 || (p==0 && pct>0) || p.rounded() != p ||
                !unit.isEmpty || dispersion || (interval && confidence==nil) { return nil }
            if interval {
                let center=pct ?? p
                guard let low=number("low"),let high=number("high"),low.isFinite,high.isFinite,
                      low<=center,center<=high else { return nil }
                if countPercent || scale=="%" || scale.hasPrefix("percentage point") {
                    guard low >= (change && !countPercent ? -100 : 0),high<=100 else { return nil }
                }
            }
            if !group("open").isEmpty {
                guard group("close")==(group("open")=="(" ? ")" : "]") else { return nil }
            }
            // A systolic/diastolic pair is not a proportion. For counts,
            // check the printed percentage to its displayed decimal place.
            let ratio=number("part") ?? number("numerator")
            let total=number("total") ?? number("base") ?? number("denominator")
            fraction=total != nil
            if pressure && group("separator").contains("/") {
                guard let total,total>0,p>total,!countPercent,!dispersion,!interval,
                      ratio==nil,unit.isEmpty || scale=="mmhg" else { return nil }
                return
            }
            if let total=total ?? (countPercent ? number("after") : nil) {
                let n=ratio ?? p
                guard total>0,total.isFinite,n>=0,n.rounded()==n,n<=total,!dispersion,
                      ratio==nil ? unit.isEmpty : scale=="%",
                      group("after").isEmpty || !fraction,
                      ratio==nil || group("total").isEmpty else { return nil }
                if let printed=ratio==nil ? pct : p {
                    let label=ratio != nil ? group("point") : group("pct")+group("comma")
                    let places=label.split(separator:".").dropFirst().first?.count ?? 0
                    guard abs(100*n/total-printed)<=0.5*pow(10.0,-Double(places))+1e-10 else { return nil }
                }
            }
        }
    }

    // A secondary contrast has its own scale and interval. Keep its
    // reported direction verbatim, even if the query reverses the arms.
    private static let effect:NSRegularExpression? = {
        let label=#"(HR|OR|RR|hazard ratio|odds ratio|risk ratio|relative risk|odds ratio reduction|relative risk reduction|risk difference|mean difference|absolute difference|between[- ]group difference)"#
        let pct=#"(?:%|percent)"#
        let point=#"\#(label)(?:\s*[:,=]\s*|\s+)(\#(signed))\s*(\#(pct))?"#
        let level=#"(\d{1,2}(?:\.\d+)?)\s*\#(pct)\s*(?:CI|confidence interval)\s*[:,]?\s*"#
        let bounds=#"(\#(signed))\s*(\#(pct))?\s*(?:to|,|[-\u2013])\s*(\#(signed))\s*(\#(pct))?"#
        let test=#"(?:\s*[,;]\s*p\s*(?:=|<|>|≤|≥)\s*(?:0?\.\d+|[01]))?"#
        let pattern=#"(?:\s*\(\s*|\s*;\s*)(\#(point)\s*[,;]\s*\#(level)\#(bounds)\#(test))\s*\)?\s*\.?\s*$"#
        return try? NSRegularExpression(pattern:pattern,options:.caseInsensitive)
    }()

    private static func contrast(_ text:inout String) -> String? {
        let s=text as NSString
        guard let hit=effect?.firstMatch(in:text,range:NSRange(location:0,length:s.length)) else { return nil }
        func field(_ i:Int) -> String {
            let r=hit.range(at:i)
            return r.location==NSNotFound ? "" : s.substring(with:r)
        }
        func number(_ i:Int) -> Double? { Double(field(i).replacing("−",with:"-")) }
        guard let p=number(3),let level=number(5),level>0,level<100,
              let lo=number(6),let hi=number(8),lo.isFinite,hi.isFinite,lo<=p,p<=hi,
              text.filter({ $0=="(" }).count==text.filter({ $0==")" }).count else { return nil }
        let label=field(2).lowercased()
        let percent = !field(4).isEmpty
        if label.hasSuffix("reduction") {
            guard percent,hi<=100 else { return nil }
        } else if !label.hasSuffix("difference") {
            guard !percent,p>0,lo>=0 else { return nil }
        }
        guard percent || (field(7).isEmpty && field(9).isEmpty) else { return nil }
        text=s.substring(to:hit.range.location)
        return field(1).trimmingCharacters(in:.whitespaces)
    }

    // "between-group difference (95% CI) of -0.4% (-0.6, -0.2)"
    // puts the level before the estimate, not before the interval.
    private static func changeContrast(_ text:inout String) -> String? {
        // A non-numeric interpretation of the interval is not evidence
        // for either arm. Keep it in the citation, not the contrast.
        let body=text.replacing(#/(?i),\s*which (?:met|satisfied) [\p{L}\s-]{1,100}\.?\s*$/#,with:"")
        if let m=body.firstMatch(of:#/(?i),\s*(?:with\s+)?(?:a\s+)?(between\s*[- ]\s*group difference of\s+([+−-]?\d+(?:\.\d+)?)\s*%\s*\(\s*(\d{1,2}(?:\.\d+)?)\s*%\s*CI\s*[:,]?\s*([+−-]?\d+(?:\.\d+)?)\s*(?:,|to)\s*([+−-]?\d+(?:\.\d+)?)\s*\))\s*\.?\s*$/#) {
            guard let level=Double(m.3),level>0,level<100,
                  let p=Double(m.2.replacing("−",with:"-")),
                  let lo=Double(m.4.replacing("−",with:"-")),
                  let hi=Double(m.5.replacing("−",with:"-")),
                  lo.isFinite,hi.isFinite,lo<=p,p<=hi else { return nil }
            text=String(body[..<m.range.lowerBound])
            return String(m.1)
        }
        guard let m=body.firstMatch(of:#/(?i),\s*(?:with\s+)?(?:a\s+)?(between\s*[- ]\s*group difference\s*\(\s*(\d{1,2}(?:\.\d+)?)\s*%\s*CI\s*\)\s+of\s+([+−-]?\d+(?:\.\d+)?)\s*%\s*\(\s*([+−-]?\d+(?:\.\d+)?)\s*(?:,|to)\s*([+−-]?\d+(?:\.\d+)?)\s*\))\s*\.?\s*$/#),
              let level=Double(m.2),level>0,level<100,
              let p=Double(m.3.replacing("−",with:"-")),
              let lo=Double(m.4.replacing("−",with:"-")),
              let hi=Double(m.5.replacing("−",with:"-")),
              lo.isFinite,hi.isFinite,lo<=p,p<=hi else { return nil }
        text=String(body[..<m.range.lowerBound])
        return String(m.1)
    }

    // Each arm must independently label both observations. Match only
    // parallel sequences; never subtract them to manufacture a change.
    private func trajectory(_ text:String) -> (String,String,TrialReconstruction.Field)? {
        let times=text.matches(of:#/(?i)\bat (?:baseline|endpoint|(?:day|week|month|hour|year) \d+|\d+[ -](?:days?|hours?|weeks?|months?|years?))\b/#)
        guard (4...12).contains(times.count),times.count.isMultiple(of:2),let estimate=Self.estimate else { return nil }
        let labels=times.map { String($0.0) }
        let keys=labels.map(TrialMeasurement.normalized)
        let width=keys.count/2
        let sequence=Array(keys.prefix(width))
        guard keys[0]=="at baseline",sequence==Array(keys.suffix(width)),Set(sequence).count==width,
              !sequence.dropLast().contains("at endpoint") else { return nil }
        let index:Int
        switch requestedPhase {
        case .baseline where measurement.visit==nil: index=0
        case .final where measurement.visit==nil && sequence.last=="at endpoint": index=width-1
        case nil:
            guard let visit=measurement.visit,let position=sequence.firstIndex(of:visit) else { return nil }
            index=position
        default: return nil
        }
        var masked=text
        for time in times.reversed() { masked.replaceSubrange(time.range,with:"@t@") }
        let raw=masked as NSString
        let hits=estimate.matches(in:masked,range:NSRange(location:0,length:raw.length))
        guard hits.count==keys.count else { return nil }
        let values=hits.compactMap { Estimate($0,in:raw,pressure:false,change:false) }
        guard values.count==keys.count,let first=values.first,!first.unit.isEmpty,
              values.allSatisfy({ !$0.fraction && !$0.countPercent && $0.scale==first.scale &&
                  $0.confidence==first.confidence && $0.interval==first.interval && $0.dispersion==first.dispersion &&
                  ($0.scale != "%" || (0...100).contains($0.point)) }),
              measurement.unit==nil || measurement.unit==first.scale else { return nil }
        let marked=NSMutableString(string:masked)
        for hit in hits.reversed() { marked.replaceCharacters(in:hit.range,with:"@v@") }
        let layout=String(marked).lowercased().replacing(#/\s+/#,with:" ").replacing(#/\s*,\s*/#,with:" ")
        let form=layout.replacing(#/@[ib]@/#,with:"@g@")
            .replacing(#/\bfrom @v@ @t@ to @v@ @t@/#,with:"@v@ @t@ and @v@ @t@")
            .replacing(#/@v@ @t@(?: (?:and )?@v@ @t@)+/#,with:"@pair@")
        guard form.wholeMatch(of:#/@o@ (?:was |were )?@pair@ (?:in|for) @g@ (?:versus|vs\.?|and) @pair@ (?:in|for) @g@ ?\.?/#) != nil ||
              form.wholeMatch(of:#/@o@ in @g@ was @pair@ (?:versus|vs\.?|and) @pair@ in @g@ ?\.?/#) != nil,
              let left=layout.range(of:"@i@"),let right=layout.range(of:"@b@") else { return nil }
        let positions=left.lowerBound<right.lowerBound ? (index,index+width) : (index+width,index)
        return (values[positions.0].literal,values[positions.1].literal,
                .init(requestedPhase==nil ? "Visit" : "Outcome phase",labels[index]))
    }

    // Two changes followed by an explicit, ordered treatment list.
    // "From" is not necessarily study baseline and the follow-up is not
    // necessarily the final visit. Neither is a reported change value.
    private func followUp(_ text:String,target:String) -> (String,String,[TrialReconstruction.Field])? {
        guard requestedPhase==nil,measurement.visit==nil,extraUnit==nil,analysis==nil,
              let m=text.wholeMatch(of:Self.orderedCourse) else { return nil }
        if let short=m.1 {
            let words=target.lowercased().split(separator:" ")
            let initials=String(words.compactMap(\.first))
            let expanded=String(words.flatMap { word in
                word.hasPrefix("intra") ? [word.first,word.dropFirst(5).first].compactMap { $0 } : [word.first].compactMap { $0 }
            })
            guard [initials,expanded].contains(short.lowercased()) else { return nil }
        }
        let spans=[m.4,m.5,m.6,m.7].map(String.init)
        let parsed=spans.compactMap { $0.wholeMatch(of:Self.coursePoint) }
        guard parsed.count==4,Set(parsed.map { TrialMeasurement.normalized(String($0.3)) }).count==1,
              Set(parsed.map { $0.2 != nil }).count==1,
              let interval=Int(m.8.split(separator:" ")[0]),interval>0 else { return nil }
        let values=parsed.compactMap { Double($0.1) }
        guard values.count==4,values.allSatisfy({ $0.isFinite }),
              parsed.allSatisfy({ $0.3 != "%" || (Double($0.1) ?? .infinity)<=100 }) else { return nil }
        if let trend=m.2 {
            let up=trend.lowercased()=="increased"
            for i in [0,2] where up ? values[i]>=values[i+1] : values[i]<=values[i+1] { return nil }
        }
        if let p=m.3 {
            guard let number=Double(p),number>0,number<=0.05 else { return nil }
        }
        let forward=m.9=="@i@"
        let details=[TrialReconstruction.Field("First listed start",spans[0]),
                     .init("Second listed start",spans[2]),.init("Follow-up",String(m.8))]
        return (spans[forward ? 1 : 3],spans[forward ? 3 : 1],details)
    }
    private static let coursePoint=#/(?i)(\d+(?:\.\d+)?)(?:\s*(?:±|\+\s*/\s*-\s*)(\d+(?:\.\d+)?))?\s*(mm\s*Hg|kg|cm|mm|bpm|%|points?)/#
    private static let orderedCourse=#/(?i)(?:results\s*:\s*)?@o@(?:\s*\(\s*([a-z]{2,6})\s*\))? (?:(?:was|were) )?(?:both )?(?:(increased|decreased)(?: significantly(?: \( *p *< *(0?\.\d+) *\))?)?|changed) from ([^@,;]+?) to ([^@,;]+?) and from ([^@,;]+?) to ([^@,;]+?) *, *respectively *, *(\d+ (?:weeks?|months?|days?|years?) after) (?:the addition of |starting )?(@[ib]@) (?:or|and) @[ib]@ ?\.?/#

    // Two local pairs may use opposite word orders. Parallel lists need
    // explicit "respectively"; mere proximity or a p-value cannot link them.
    private enum Pairing { case labelled, sharedUnitAllowed }

    private static func pairing(_ layout:String) -> Pairing? {
        let link=layout.replacing(#/@[ib]@/#,with:"@g@")
        let tags=link.matches(of:#/@[gv]@/#)
        guard tags.count==4,let metric=link.range(of:"@o@") else { return nil }
        let shape=tags.map { $0.0=="@g@" ? "G" : "V" }.joined()
        let gaps=(0..<3).map { i in
            String(link[tags[i].range.upperBound..<tags[i+1].range.lowerBound])
                .trimmingCharacters(in:CharacterSet(charactersIn:" ,()[]:"))
        }
        let outside=metric.upperBound<=tags[0].range.lowerBound || metric.lowerBound>=tags[3].range.upperBound
        let contrast=#/(?:and|v\.?|versus|vs\.?|while|whereas|(?:as )?compared (?:with|to)|rather than|than)(?: in| with| for)?/#
        if shape=="GGVV" || shape=="VVGG" {
            let groups=shape=="GGVV" ? gaps[0] : gaps[2]
            let values=shape=="GGVV" ? gaps[2] : gaps[0]
            let linked=shape=="GGVV" && gaps[1].wholeMatch(of:#/(?:had|showed|required|reported) (?:significantly )?(?:(?:higher|lower) )?@o@(?: of)?/#) != nil
            let compared=shape=="GGVV" && groups.wholeMatch(of:#/(?:was|were) (?:more|less) @o@ than/#) != nil
            guard outside || linked || compared,link.contains(#/\brespectively\s*\)?\s*\.?$/#),
                  compared || groups.wholeMatch(of:#/(?:and|or|versus|vs\.?)/#) != nil,
                  values.wholeMatch(of:#/(?:and|versus|vs\.?)/#) != nil,
                  linked || gaps[1].wholeMatch(of:#/(?:was|were|are|had|showed|received|in|for|with|receiving|taking|treated with|of|of in)?/#) != nil else { return nil }
            return .sharedUnitAllowed
        }
        guard ["VGVG","GVGV","GVVG","VGGV"].contains(shape),
              gaps[1].wholeMatch(of:contrast) != nil else { return nil }
        func local(_ gap:String,groupFirst:Bool) -> Bool {
            if groupFirst {
                return gap.wholeMatch(of:#/(?:(?:was|were|had|showed|reported|experienced|achieved|received|=|in|by)|(?:was|were) (?:observed|reported|seen) in|(?:had|experienced|showed|reported) @o@ (?:of|in|at))?/#) != nil
            }
            return gap.wholeMatch(of:#/(?:@o@ )?(?:of )?(?:in|for|with|on|from|receiving|taking|using|given|treated with|who received|assigned to|of)?/#) != nil
        }
        guard local(gaps[0],groupFirst:shape.first=="G"),local(gaps[2],groupFirst:shape.last=="V"),
              outside || gaps[0].contains("@o@") else { return nil }
        return shape=="GVVG" && gaps[0]=="by" && gaps[2]=="in" ? .sharedUnitAllowed : .labelled
    }

    // Split independent outcome clauses only at top level. A semicolon
    // inside a CI, a test or a parenthesized arm list is not a new result.
    private func results(_ literal:String) -> [String] {
        var start=literal.startIndex,parts=[String]()
        let separators=literal.matches(of:#/(?i)(?:;\s*(?!\s*(?:p\s*[=<>≤≥]|HR\b|OR\b|RR\b|\d{1,2}\s*%\s*(?:CI|confidence interval)))|,\s*(?:whereas|while)\s+)/#)
        for separator in separators {
            let before=literal[start..<separator.range.lowerBound]
            let balance=before.reduce(0) { depth,c in
                depth + ("([".contains(c) ? 1 : ")]".contains(c) ? -1 : 0)
            }
            guard balance==0 else { continue }
            parts.append(String(before).trimmingCharacters(in:.whitespaces))
            start=separator.range.upperBound
        }
        parts.append(String(literal[start...]).trimmingCharacters(in:.whitespaces))
        return parts
    }

    private static let stratum=#/(?i)^(?:in|among)\s+(?:the\s+)?((?:women|men|children|adults|participants|patients)(?:\s+(?:with|aged|receiving)\s+[\p{L}\d+.-]+(?:\s+[\p{L}\d+.-]+){0,6}?)?)(?:\s+subgroup)?\s*,\s*/#

    private func scopedClause(_ text:String) -> (body:String,population:String?)? {
        if let m=text.firstMatch(of:Self.stratum) {
            guard let population,TrialMeasurement.normalized(String(m.1))==TrialMeasurement.normalized(population) else { return nil }
            return (String(text[m.range.upperBound...]),String(m.1))
        }
        guard population==nil else { return nil }
        return (text,nil)
    }

    // A sentence can name both arms twice, with the estimates in the
    // opposite order from the contrast. Check both lists and the printed
    // direction before masking the repeated labels for the pair parser.
    private func checkedContrast(_ clause:String) -> String {
        guard clause.contains(", with "),requestedPhase==nil,population==nil,
              let m=clause.wholeMatch(of:#/(?i)(?:however, )?(?:the )?([^,;]+?) was (shorter|longer|higher|lower) in (?:the )?([\p{L}\d -]+?) group than in (?:the )?([\p{L}\d -]+?) group (\(p\s*[=<]\s*(?:0?\.\d+|1)\)), with ((\d+(?:\.\d+)?)(?:\s*±\s*\d+(?:\.\d+)?)?\s*(days?|hours?|weeks?|months?|minutes?|points?|%) for (?:the )?([\p{L}\d -]+?) group and (\d+(?:\.\d+)?)(?:\s*±\s*\d+(?:\.\d+)?)?\s*(days?|hours?|weeks?|months?|minutes?|points?|%) for (?:the )?([\p{L}\d -]+?) group)\.?/#),
              measurement.matches(String(m.1),pairedUnit:nil,visit:nil),
              let x=Double(m.7),let y=Double(m.10),x != y,m.8.lowercased()==m.11.lowercased(),
              !["shorter","longer"].contains(m.2.lowercased()) || !["%","point","points"].contains(m.8.lowercased())
        else { return clause }
        let names=[m.3,m.4,m.9,m.12].map { $0.lowercased() }
        guard names[0] != names[1],Set(names.prefix(2))==Set(names.suffix(2)),
              (names[0]==names[2] ? x>y : y>x)==["higher","longer"].contains(m.2.lowercased()) else { return clause }
        for label in [m.9,m.12] {
            let word=String(label)
            let hits=[treatment.match(word),control.match(word)].compactMap { $0 }
            guard hits.count==1,hits[0].range==NSRange(location:0,length:word.utf16.count) else { return clause }
        }
        return "\(m.1) was \(m.6) \(m.5)"
    }

    // A named pair may govern more than one outcome. In subsequent
    // clauses require "respectively" and keep each local test with its
    // own measurement. Never reuse a visit, subgroup or phase this way.
    private func sharedPair(_ literal:String,source:Evidence,question:String) -> TrialReconstruction? {
        guard analysis==nil,population==nil,requestedPhase==nil,measurement.visit==nil,extraUnit==nil,
              literal.contains("respectively"),let a=treatment.match(literal),let b=control.match(literal),
              NSIntersectionRange(a.range,b.range).length==0,
              !literal.lowercased().contains(#/\b(?:baseline|change|adjusted|interaction|subgroup|among|except|only|not|may|might|could|if|without|after|before|during)\b/#) else { return nil }
        let clauses=literal.replacing(#/(?i)(?:; |, (?:while|whereas) )/#,with:"\n")
            .replacing(#/\.$/#,with:"").components(separatedBy:"\n")
        let forward=a.range.location<b.range.location
        let raw=literal as NSString,first=raw.substring(with:forward ? a.range : b.range)
        let second=raw.substring(with:forward ? b.range : a.range)
        guard (2...5).contains(clauses.count),first.lowercased() != second.lowercased() else { return nil }
        var labels=Set<String>(),record:TrialReconstruction?
        for (i,clause) in clauses.enumerated() {
            let body:String
            if i==0 {
                guard let left=treatment.match(clause),let right=control.match(clause) else { return nil }
                let text=NSMutableString(string:clause)
                text.replaceCharacters(in:forward ? right.range : left.range,with:"@2@")
                text.replaceCharacters(in:forward ? left.range : right.range,with:"@1@")
                body=String(text)
            } else { body=clause }
            guard let m=body.wholeMatch(of:#/(?i)(?:the )?([\p{L}\d-]+(?: [\p{L}\d-]+){0,6}) (?:was|were) ((\d+(?:\.\d+)?)\s*(%|mmhg|bpm|kg|cm|mm|mg\/dl|mmol\/l))( in (?:the )?@1@(?: group)?)? (?:and|versus|vs\.?) ((\d+(?:\.\d+)?)\s*(%|mmhg|bpm|kg|cm|mm|mg\/dl|mmol\/l))( in (?:the )?@2@(?: group)?)?(,? respectively)? \((p\s*([<>=])\s*(0?\.\d+|[01](?:\.0+)?))\)/#),
                  (m.5 != nil)==(i==0),(m.9 != nil)==(i==0),i==0 || m.10 != nil,
                  m.4.lowercased()==m.8.lowercased(),let x=Double(m.3),let y=Double(m.7),x.isFinite,y.isFinite,
                  m.4 != "%" || max(x,y)<=100,let p=Double(m.13),p>0,p<=1,!(p==1 && m.12==">"),
                  labels.insert(m.1.lowercased()).inserted else { return nil }
            guard endpoint.match(String(m.1)) != nil else { continue }
            guard record==nil,measurement.matches(String(m.1),pairedUnit:TrialMeasurement.normalized(String(m.4)),visit:nil) else { return nil }
            var anchor=source
            anchor.mark(literal,question:question)
            guard anchor.literalRange != nil else { return nil }
            var proofs=[Evidence]()
            for item in a.proofs+b.proofs where !proofs.contains(item) {
                guard item.book==source.book,item.origin?.digest==source.origin?.digest,
                      TrialGlossary.allowed(item),item.literalRange != nil else { return nil }
                proofs.append(item)
            }
            var fields=[TrialReconstruction.Field(first,String(m.2)),.init(second,String(m.6))]
            if !forward { fields.reverse() }
            fields.append(.init("Endpoint test",String(m.11)))
            let anchors=[TrialReconstruction.Anchor(role:"Measurements",source:anchor)] +
                proofs.map { .init(role:"Definition",source:$0) }
            record=TrialReconstruction(kind:.statistics,endpoint:String(m.1),fields:fields,anchors:anchors)
        }
        return record
    }

    func attribute(_ literal:String,source:Evidence,question:String) -> TrialReconstruction? {
        guard TrialGlossary.allowed(source),literal.count<=800,!literal.contains("@"),
              !literal.contains(where:\.isNewline),!PolarEvidence.nonAssertion(literal),
              !TrialMeasurement.unsafeScale(literal) else { return nil }
        if let pair=routePair,let contrast=pair.match(literal) {
            var anchor=source
            anchor.mark(literal,question:question)
            guard anchor.literalRange != nil else { return nil }
            var fields=[TrialReconstruction.Field(contrast.first,contrast.x),.init(contrast.second,contrast.y)]
            if !contrast.forward { fields.reverse() }
            fields.append(.init("Endpoint test",contrast.test))
            return .init(kind:.statistics,endpoint:contrast.endpoint,fields:fields,
                         anchors:[.init(role:"Route comparison",source:anchor)])
        }
        if let record=sharedPair(literal,source:source,question:question) { return record }
        let originalParts=results(literal)
        var parts=originalParts.map(checkedContrast)
        if parts.count==1 && population==nil && (requestedPhase != nil || measurement.visit != nil) {
            // Do not split the comma joining a leading visit to its endpoint.
            let boundaries=literal.matches(of:#/(?i),\s*(?=(?:the\s+)?(?:least squares|adjusted|mean|baseline|final|change)\b)/#)
                .filter { separator in
                    !literal[..<separator.range.lowerBound].contains(
                        #/(?i)\b(?:at|by|after|over|within) (?:baseline|endpoint|\d+[ -](?:days?|hours?|weeks?|months?|years?)|(?:day|week|month|hour|year) \d+)$/#)
                }
            if !boundaries.isEmpty {
                var start=literal.startIndex
                parts=(boundaries.map(\.range)+[literal.endIndex..<literal.endIndex]).map { end in
                    defer { start=end.upperBound }
                    return String(literal[start..<end.lowerBound]).trimmingCharacters(in:.whitespaces)
                }
            }
        }
        guard parts.count>1 else {
            return attributeClause(parts[0],sentence:literal,source:source,question:question)
        }
        // A null contrast for another endpoint may precede a second,
        // independently labelled pair. Never lend it the second test,
        // or let either clause supply an absent arm for the other.
        if literal.lowercased().contains(#/\bnot\b/#) {
            guard parts.count==2,parts[1] != originalParts[1],
                  originalParts[1].lowercased().hasPrefix("however, "),
                  !originalParts[1].lowercased().contains(#/\bnot\b/#),
                  let other=parts[0].wholeMatch(of:#/(?i)(?:the )?(?:groups|arms) did not differ in terms of [\p{L} -]+ with [^,;()]+? \(p\s*=\s*(0?\.\d+|1)\)/#),
                  let p=Double(other.1),p>=0.05,p<=1,
                  endpoint.expression.firstMatch(in:parts[0],range:NSRange(location:0,length:parts[0].utf16.count))==nil
            else { return nil }
        }
        guard !literal.lowercased().contains(#/\b(?:if|could|possibly|may|might|expected|neither|without|subset|interaction|adjusted for)\b/#),
              population != nil || !literal.lowercased().contains(#/\bsubgroup\b/#),
              parts.allSatisfy({ treatment.match($0) != nil && control.match($0) != nil &&
                  $0.contains(where:\.isNumber) }) else { return nil }
        var selected:String?
        for clause in parts {
            let range=NSRange(clause.startIndex...,in:clause)
            guard endpoint.expression.firstMatch(in:clause,range:range) != nil else { continue }
            guard let mention=endpoint.match(clause) else { return nil }
            if population != nil,clause.firstMatch(of:Self.stratum) != nil,scopedClause(clause)==nil { continue }
            // Exclude a repeated endpoint only with an explicit, different
            // qualifier. A malformed second pair is still a conflict.
            let methods=clause.matches(of:Self.analysisLabel)
            if let analysis,methods.count==1,TrialAnalysis.key(String(methods[0].0)) != analysis { continue }
            let times=clause.matches(of:Self.visitPattern)
            if let visit=measurement.visit,times.count==1,TrialMeasurement.normalized(String(times[0].0)) != visit { continue }
            let marked=(clause as NSString).replacingCharacters(in:mention.range,with:"@o@")
            if let requestedPhase,let cue=PhaseCue(marked),requestedPhase != cue.phase { continue }
            guard selected==nil else { return nil }
            selected=clause
        }
        guard let selected else { return nil }
        return attributeClause(selected,sentence:literal,source:source,question:question)
    }

    private static let visitPattern=#/(?i)\b(?:at|by|after|over|within|from baseline to) (?:\d+(?:[-\u{2013}]\d+)?[ -](?:days?|hours?|hrs?|h|weeks?|months?|years?)|(?:day|week|month|hour|year) \d+)\b/#

    private func attributeClause(_ clause:String,sentence:String,source:Evidence,question:String) -> TrialReconstruction? {
        guard let (literal,stratum)=scopedClause(clause),
              !literal.lowercased().contains(#/\b(?:among|in) (?:the )?(?:men|women|children|adults|patients with|participants with|patients aged|participants aged)\b/#) else { return nil }
        guard let a=treatment.match(literal),let b=control.match(literal),let o=endpoint.match(literal) else { return nil }
        let original=literal as NSString
        var roles=[(a,"@i@"),(b,"@b@"),(o,"@o@")]
        roles.sort { $0.0.range.location>$1.0.range.location }
        var boundary=original.length,proofs=[Evidence]()
        let marked=NSMutableString(string:literal)
        for (mention,tag) in roles {
            guard NSMaxRange(mention.range)<=boundary else { return nil }
            boundary=mention.range.location
            marked.replaceCharacters(in:mention.range,with:tag)
            for p in mention.proofs where !proofs.contains(p) {
                guard p.book==source.book,p.origin?.digest==source.origin?.digest,
                      p.literalRange != nil,TrialGlossary.allowed(p) else { return nil }
                proofs.append(p)
            }
        }
        var text=String(marked)
        var method:String?
        let methods=text.matches(of:Self.analysisLabel)
        if let analysis {
            guard methods.count==1,let m=methods.first,TrialAnalysis.key(String(m.0))==analysis,
                  text[..<m.range.lowerBound].last=="(",text[m.range.upperBound...].first==")",
                  !text[..<m.range.lowerBound].contains(#/@[ib]@/#),
                  text[..<m.range.lowerBound].contains(#/(?i)(?:^|@o@\s+)(?:at|by|within|after|over) (?:\d+[ -](?:days?|hours?|weeks?|months?|years?)|(?:day|week|month|hour|year) \d+)\s*\($/#) else { return nil }
            method=String(m.0)
            text.removeSubrange(text.index(before:m.range.lowerBound)..<text.index(after:m.range.upperBound))
        } else if !methods.isEmpty { return nil }
        // Do not silently shorten a derived endpoint to its analyte or
        // move a statistic from one endpoint to a related one.
        guard !text.lowercased().contains(#/@o@\s+(?:auc|area under (?:the )?curve|cmax|cmin|tmax|half[- ]life|to baseline ratio)\b|\b(?:auc|area under (?:the )?curve|cmax|cmin|tmax) (?:of|for) @o@/#) else { return nil }
        let cue=PhaseCue(text)
        let name=original.substring(with:o.range)
        guard let reduced=pairedUnits(text,target:name,phase:cue?.phase) else { return nil }
        var review=literal
        if reduced != text {
            guard let checked=pairedUnits(literal,target:name,phase:cue?.phase) else { return nil }
            review=checked
            text=reduced
        }
        review=review.replacing(#/(?i)\b\d{1,2}(?:\.\d+)?\s*%\s*(?=CI\b|confidence interval\b)/#,with:"")
        func record(_ x:String,_ y:String,_ extra:[TrialReconstruction.Field]) -> TrialReconstruction? {
            var anchor=source
            anchor.mark(sentence,question:question)
            guard anchor.literalRange != nil else { return nil }
            var fields=[TrialReconstruction.Field(original.substring(with:a.range),x),
                        TrialReconstruction.Field(original.substring(with:b.range),y)] + extra
            if let stratum { fields.append(.init("Population",stratum)) }
            let anchors=[TrialReconstruction.Anchor(role:"Measurements",source:anchor)] +
                proofs.map { .init(role:"Definition",source:$0) }
            return TrialReconstruction(kind:.statistics,endpoint:original.substring(with:o.range),fields:fields,anchors:anchors)
        }
        if text.matches(of:#/(?i)\bat baseline\b/#).count>1 {
            guard extraUnit==nil,method==nil,measurement.reviewable(review,ordinaryReview:true),
                  let (x,y,time)=trajectory(text) else { return nil }
            return record(x,y,[time])
        }
        guard measurement.reviewable(review) else { return nil }
        // A named change interval is not an endpoint visit. Retain
        // "increase"/"decrease" verbatim, never manufacture a signed value.
        if let interval=measurement.visit,interval.hasPrefix("from baseline to ") {
            guard requestedPhase == .relative,method==nil,extraUnit==nil,
                  let m=text.wholeMatch(of:#/(?i)(?:the )?((?:mean )?(?:relative|percent|percentage) change) in @o@ (from baseline to (?:week|day|month|year|hour) \d+) (?:showed|was) (?:a |an )?((\d+(?:\.\d+)?)\s*% (?:increase|decrease)) (?:in|for) (?:the )?(@[ib]@)(?: group)? (?:and|versus) (?:a |an )?((\d+(?:\.\d+)?)\s*% (?:increase|decrease)) (?:in|for) (?:the )?@[ib]@(?: group)?(?: \((p\s*[=<]\s*(?:0?\.\d+|1))\))?\.?/#),
                  TrialMeasurement.normalized(String(m.2))==interval,
                  let left=Double(m.4),let right=Double(m.7),left>0,right>0,left<=100,right<=100 else { return nil }
            let values=[String(m.3),String(m.6)]
            var fields=[TrialReconstruction.Field("Outcome phase",String(m.1)),.init("Visit",String(m.2))]
            if let test=m.8 { fields.append(.init("Reported test",String(test))) }
            let forward=m.5=="@i@"
            return record(values[forward ? 0 : 1],values[forward ? 1 : 0],fields)
        }
        if text.lowercased().contains("respectively"),text.lowercased().contains(" and from "),
           let (x,y,details)=followUp(text,target:name) { return record(x,y,details) }
        if let requestedPhase {
            guard let cue,requestedPhase==cue.phase, !needsBaseline || cue.fromBaseline else { return nil }
        } else if cue?.phase == .baseline { return nil }
        let change=cue?.phase.isChange==true
        if cue != nil {
            guard !text.lowercased().contains(#/\b(?:difference in|change in (?:the )?(?:baseline|final)|baseline[- ]adjusted|adjusted for|adjusting for|compared (?:with|to) baseline|versus baseline)\b|@o@ (?:change|at baseline) (?:and|or)\b/#) else { return nil }
        }
        let changeDifference=change ? Self.changeContrast(&text) : nil
        let secondary=changeDifference ?? Self.contrast(&text)
        let context=text.lowercased()
        guard !context.contains(#/\b(?:if|could|possibly|may|might|expected|not|neither|without|subgroup|subset|versus baseline|interaction|adjusted for|odds ratio|hazard ratio|relative risk)\b/#),
              change || !context.contains(#/\bchange in (?:the )?@o@|@o@ change\b/#),
              cue?.phase == .reduction || !context.contains(#/\b(?:difference|reduction|decrease|increase|improvement|decline|loss) in (?:the )?@o@|@o@ (?:difference|reduction|increase|decrease)\b/#),
              !context.contains(#/@o@\s+(?:and|or)\b|\b(?:and|or)\s+@o@/#) else { return nil }
        // Remove only a single trailing statistical test, keeping it
        // verbatim. Never move it across an endpoint or analysis clause.
        var test:String?
        // A labelled test block or between-arm difference is not a third
        // measurement. Do not assign its interval or p-value to either arm.
        if let tail=text.firstMatch(of:#/(?i)\s+\(\s*(?:log[- ]rank test|difference between groups|between[- ]group difference|absolute difference|mean difference|risk difference)\b[^@()]*\)\s*(?::\s*(?:the )?difference\b[^@]*)?\.?\s*$/#) {
            // A log-rank block can be followed by a separate difference
            // analysis. Neither is an arm value or a single contrast.
            let separateAnalysis=tail.0.lowercased().contains(#/^\s+\(\s*log[- ]rank test\b[^()]*\)\s*:\s*(?:the )?difference\b/#)
            guard secondary==nil,separateAnalysis || !tail.0.lowercased().contains(#/\b(?:ci|confidence interval)\b/#) else { return nil }
            text=String(text[..<tail.range.lowerBound])
        } else if let match=text.firstMatch(of:#/(?i)[,; (]+(p\s*(?:=|<|>|≤|≥)\s*(?:0?\.\d+|[01]))\s*\)?\s*[.]?\s*$/#) {
            guard secondary==nil else { return nil }
            test=String(match.1)
            text=String(text[..<match.range.lowerBound])
        }
        var visit:String?
        let visits=text.matches(of:Self.visitPattern)
        if let point=visits.first {
            guard visits.count==1,cue?.phase != .baseline,!point.0.lowercased().hasPrefix("from baseline to "),
                  TrialMeasurement.normalized(String(point.0))==measurement.visit || (change && measurement.visit==nil),
                  point.range.lowerBound==text.startIndex ||
                  text[..<point.range.lowerBound].trimmingCharacters(in:.whitespaces).hasSuffix("@o@") ||
                  (change && text[..<point.range.lowerBound].lowercased().contains(#/@o@ (?:change|from baseline|change from baseline)\s*$/#)) else { return nil }
            visit=String(point.0)
            text.removeSubrange(point.range)
        } else if measurement.visit != nil { return nil }
        // A decrease may be printed in both physical and percent terms.
        // Preserve each complete span; a percent is not a second unit of
        // measure and cannot be substituted for an absolute change.
        var combined=[(primary:String,span:String)]()
        var concentration:String?
        if cue?.phase == .reduction || cue?.phase == .absolute {
            let doses=text.matches(of:#/(?i)\bin the (\d+(?:\.\d+)?\s*%) @[ib]@ group\b/#)
            if let dose=doses.first {
                guard doses.count==2,dose.1==doses[1].1,
                      let amount=Double(dose.1.dropLast().trimmingCharacters(in:.whitespaces)),
                      amount>0,amount<=100 else { return nil }
                concentration=String(dose.1)
                for m in doses.reversed() { text.removeSubrange(m.output.1.startIndex..<m.output.1.endIndex) }
            }
            let pairs=text.matches(of:#/(?i)(([+−-]?\d+(?:\.\d+)?)\s*(?:mm\s*Hg|bpm|percentage points?|points?))\s*\(\s*([+−-]?\d+(?:\.\d+)?)\s*%\s*\)/#)
            if !pairs.isEmpty {
                guard pairs.count==2 else { return nil }
                for pair in pairs {
                    guard let value=Double(pair.2.replacing("−",with:"-")),
                          let percent=Double(pair.3.replacing("−",with:"-")),
                          value.isFinite,abs(percent)<=100,value.sign==percent.sign,
                          (value==0)==(percent==0) else { return nil }
                    combined.append((String(pair.1),String(pair.0)))
                }
                for pair in pairs.reversed() { text.replaceSubrange(pair.range,with:pair.1) }
            }
        }
        let raw=text as NSString
        guard let estimate=Self.estimate else { return nil }
        let hits=estimate.matches(in:text,range:NSRange(location:0,length:raw.length))
        let pressure=measurement.name.contains(#/\bblood pressure\b/#)
        guard hits.count==2,let first=Estimate(hits[0],in:raw,pressure:pressure,change:change),
              let second=Estimate(hits[1],in:raw,pressure:pressure,change:change),first.fraction==second.fraction,
              first.interval==second.interval,first.countPercent==second.countPercent,
              first.confidence==second.confidence else { return nil }
        if first.dispersion != second.dispersion {
            let unqualified=first.dispersion ? second : first
            guard unqualified.point==0,!first.unit.isEmpty,first.scale==second.scale else { return nil }
        }
        let markedValues=NSMutableString(string:text)
        for hit in hits.reversed() { markedValues.replaceCharacters(in:hit.range,with:"@v@") }
        var layout=String(markedValues).lowercased()
            .replacing(#/\s+/#,with:" ")
            .replacing(#/\b(?:the|a|an|those|patients?|participants?|subjects?|groups?|arms?|recipients?)\b/#,with:" ")
            .replacing(#/-treated\b/#,with:" ")
            .replacing(#/\s+/#,with:" ")
            .trimmingCharacters(in:.whitespaces)
        if cue?.literal.lowercased().hasSuffix("endpoint")==true && change {
            layout=layout.replacing(#/\bfrom baseline to (?:study )?endpoint\b/#,with:"from baseline")
        }
        if cue?.phase == .reduction,
           let claim=layout.firstMatch(of:#/@o@ in @[ib]@ was (greater|smaller) \( ?@v@ ?\) than in @[ib]@ \( ?@v@ ?\) ?\.?$/#) {
            guard first.point.sign==second.point.sign,abs(first.point) != abs(second.point),
                  (abs(first.point)>abs(second.point))==(claim.1=="greater") else { return nil }
            layout=layout.replacing("was "+claim.1,with:"was")
        }
        // A colon on each arm makes these two list entries unambiguous.
        if layout.contains(#/@o@ (?:was|were) (?:similar between )?\s*[(\[]\s*@[ib]@ :\s*@v@\s*;\s*@[ib]@ :\s*@v@\s*[\])]\s*\.?$/#) {
            layout=layout.replacing(";",with:" versus ")
                .replacing(#/\s+/#,with:" ")
        }
        guard !layout.contains(where:\.isNumber),!layout.contains(";"),
              !layout.contains(#/[+−-]\s+@v@/#),
              !layout.contains(#/@v@\s*(?:[/^%]|\b(?:per|of hundred|thousand|hundred|million|billion)\b)|[/^]\s*@v@/#),
              !layout.contains(#/(?:[<>≤≥~≈]|\b(?:less than|more than|at least|at most|under|over))\s*@v@|\b(?:ci|confidence interval)\b|±|\+\/-/#),
              let left=layout.range(of:"@i@"),let right=layout.range(of:"@b@"),
              let pairing=Self.pairing(layout) else { return nil }
        let armFirst=left.lowerBound < right.lowerBound
        let shared=first.unit.isEmpty && !second.unit.isEmpty
        guard shared ? pairing == .sharedUnitAllowed : first.scale==second.scale else { return nil }
        if let required=extraUnit ?? measurement.unit,required != second.scale { return nil }
        let points=second.scale.hasPrefix("percentage point")
        guard !points || change else { return nil }
        if change {
            // An unqualified request can show a labelled signed delta
            // for review, but never reinterpret an ordinary event rate.
            guard !first.fraction,!first.countPercent,!second.scale.isEmpty,
                  cue?.phase != .relative || second.scale=="%",
                  cue?.phase != .absolute || second.scale != "%",
                  changeDifference==nil || second.scale=="%",
                  requestedPhase != nil || cue?.phase == .reduction || [first,second].contains(where:{ $0.literal.contains(#/^[+−-]/#) }),
                  !layout.contains(#/\b(?:ratio|odds|hazard|risk difference|versus baseline|final|endpoint)\b|@v@\s*(?:from|to|at baseline)\b/#),
                  !layout.contains(#/@v@.*@o@|@o@\s+(?:at|by|after|over|within)\s+baseline/#) else { return nil }
        }
        if second.scale=="%" || points {
            let valid=(change ? -100.0 : 0.0)...100.0
            guard valid.contains(first.point),valid.contains(second.point) else { return nil }
        }
        var values=[first.literal,second.literal]
        if !combined.isEmpty {
            guard combined.map(\.primary)==values else { return nil }
            values=combined.map(\.span)
        }
        var fields=[TrialReconstruction.Field]()
        if shared { fields.append(.init("Shared unit",second.unit)) }
        if let concentration { fields.append(.init("Group concentration",concentration)) }
        if let cue { fields.append(.init("Outcome phase",cue.literal)) }
        if let visit { fields.append(.init("Visit",visit)) }
        if let method { fields.append(.init("Analysis",method)) }
        if let test { fields.append(.init("Reported test",test)) }
        if let secondary { fields.append(.init("Reported contrast",secondary)) }
        return record(values[armFirst ? 0 : 1],values[armFirst ? 1 : 0],fields)
    }
}

enum PolarEvidence {
    // A retrieval hint only: a different procedure, an omitted comparison
    // or an inferior result is not in itself proof of a negative answer.
    struct CounterSearch {
        private let focus:Set<String>
        private let comparison:Bool
        private let annotation:Bool
        private let inclusion:Bool

        init(_ question:String) {
            let q=question.lowercased()
            focus=searchTerms(q).subtracting(["did","authors","our","paper","use","system","approach","model","proposed","method","other","also","any","some","work","does","they","have"])
            comparison=q.contains(#/\b(?:compar\w*|baseline\w*|better|worse|outperform\w*|beat|versus|previous work)\b/#)
            annotation=q.contains(#/\b(?:annotat\w*|crowdsourc\w*|label(?:ed|ling|ing)?)\b/#)
            inclusion=q.contains(#/\b(?:include\w*|contain\w*|support\w*|handle\w*|allow\w*)\b/#)
        }

        func weight(_ text:String) -> Int? {
            var best=0
            for sentence in text.lowercased().split(separator:#/[.!?;]\s+/#) {
                let denies=sentence.contains(#/\b(?:not|no|never|cannot|without|neither|unlike|instead|unable|excluded?|omitted?|lack(?:s|ed)?|restricted to|limited to)\b|n['’]t\b/#)
                let contrast=comparison && sentence.contains(#/\b(?:lower|worse|below|inferior|underperform\w*|falls? short|less effective|on par|no (?:significant )?difference|baseline\w*|compared (?:with|to|against))\b/#)
                let method=annotation && sentence.contains(#/\b(?:annotat\w*|label(?:led|ed|ing|ling))\b/#) &&
                    sentence.contains(#/\b(?:by|manual\w*|automatic\w*|experts?|students?|professionals?|workers?|crowd\w*)\b/#)
                let constraint=inclusion && sentence.contains(#/\b(?:only|exactly|exclusively|skip\w*|ignore\w*|limited to|restricted to|exact(?:ly)? match\w*)\b/#)
                guard denies || contrast || method || constraint else { continue }
                let overlap=focus.intersection(searchTerms(String(sentence))).count
                let adverse=contrast && sentence.contains(#/\b(?:lower|worse|inferior|below|underperform\w*)\b.{0,65}\b(?:previous\w*|baseline\w*|prior|reported)\b/#)
                guard overlap>0 || adverse || method else { continue }
                let weight=min(overlap,5)*2 + (denies ? 5 : 0) + (adverse ? 8 : 0) + (method ? 4 : 0) + (constraint ? 2 : 0)
                best=max(best,weight)
            }
            return best>0 ? best : nil
        }
    }

    // Recall-only associations. These may nominate a passage for ranking,
    // never establish a synonym, a direction or a verdict for the verifier.
    static func searchTerms(_ text:String) -> Set<String> {
        let terms=Finding.keywords(text)
        return Set(terms.map { word in
            switch word {
            case "evaluate","evaluated","evaluating","evaluation","assess","assessed","assessment","test","tested","testing","experiment","experiments","benchmark": return "evaluation"
            case "analyse","analyze","analyzed","analysed","analysis","analyses": return "analysis"
            case "use","uses","used","using","employ","employed","utilize","utilized","adopt","adopted","apply","applied": return "use"
            case "collect","collected","collection","gather","gathered","gathering","acquired","acquisition": return "collection"
            case "annotate","annotated","annotations","annotation","labels","labeling","labelling","labeled","labelled": return "annotation"
            case "corpus","corpora","data","dataset","datasets": return "dataset"
            case "compare","compared","comparison","contrast","baseline","versus","outperform","outperforms": return "comparison"
            case "metrics","metric","measure","measures","score","scores","precision","recall","accuracy","map","mrr","f1": return "metric"
            case "pretrained","pretraining","trained","training","train": return "train"
            case "human","humans","manual","manually","participants","annotators","workers": return "human"
            case "crowdsourcing","crowdsourced","mturk","turk","crowdworkers": return "crowdsourcing"
            case "languages","language","multilingual","bilingual","lingual","monolingual": return "language"
            case "show","shows","provide","provided","report","reported","present","presented","describe","described": return "report"
            case "suggest","suggested","propose","proposed","introduce","introduced","proposal": return "proposal"
            default: return word
            }
        })
    }

    // Extract a single action with explicit arguments. Stronger scope and
    // comparison questions stay on the existing, literal verification path.
    struct Action {
        let agent:String
        let predicate:String
        let object:String
        let claim:String
        private var purpose:Purpose?

        // A purpose belongs to a specific instrument. It does not by itself
        // establish that the intended result was achieved.
        private struct Purpose:Equatable {
            let verb:String
            let target:String

            static func split(_ phrase:String) -> (String,Purpose)? {
                if let task=phrase.wholeMatch(of:#/([\w-]+(?: [\w-]+){0,4}) for (annotation|classification|training|evaluation|analysis|detection|prediction)/#) {
                    return (argument(String(task.1)),Purpose(verb:action(String(task.2)),target:""))
                }
                let normalized=phrase.replacing(#/ for (collect|gather|assess|train|test|predict|extract|detect)ing /#) { " to "+$0.1+" " }
                    .replacing(#/ for (?:the )?data collection$/#,with:" to collect data")
                    .replacing(#/ for (?:the )?(collection|assessment|evaluation|annotation|classification|analysis|detection|prediction|extraction|measurement|training) of /#) { " to "+action(String($0.1))+" " }
                guard let m=normalized.wholeMatch(of:#/([\w-]+(?: [\w-]+){0,4}?) (?:in order )?to (collect|gather|evaluate|assess|analyze|label|annotate|train|test|classify|detect|expand|predict|generate|measure|extract|identify|compare|construct) ([\w-]+(?: [\w-]+){0,5})/#),
                      !m.3.contains(#/\b(?:to|for|with|via|by|if|unless|when|instead|and|or)\b/#) else { return nil }
                return (argument(String(m.1)),Purpose(verb:action(String(m.2)),target:argument(String(m.3))))
            }

            // "We collected X using Y" establishes the instrument, but
            // "we did not collect X" does not identify a rejected instrument.
            func matches(_ clause:Substring, tool:String) -> Bool {
                guard let m=clause.wholeMatch(of:#/([\w-]+) ([\w-]+(?: [\w-]+){0,5}) using ([\w-]+(?: [\w-]+){0,5})/#),
                      (target.isEmpty || argument(String(m.2))==target), argument(String(m.3))==tool,
                      !clause.contains(#/\b(?:not|no|without|rather|except|instead|never|unless|if|only|before|after|and|or)\b/#) else { return false }
                let source=action(String(m.1))
                if verb.hasSuffix("y") {
                    let stem=String(verb.dropLast())
                    return [verb,stem+"ies",stem+"ied"].contains(source)
                }
                return [verb,verb+"s",verb+(verb.hasSuffix("e") ? "d" : "ed")].contains(source)
            }
        }

        private static let scope = #/\b(?:not|never|no|without|except|or|and|other|every|all|only|each|both|either|neither|exactly|at least|at most|than|versus|compared|against|more|less|better|worse|before|after|always|sometimes|automatically)\b|n't\b|\d|[,;:]/#

        private static func actor(_ text:String) -> String {
            if ["they","the authors","we","us"].contains(text) { return "we" }
            return text.replacing(#/^(?:their|this|our) /#,with:"the ")
        }

        private func ownsAction(_ subject:Substring) -> Bool {
            if agent=="we" { return subject=="we" || subject=="us" }
            guard !subject.hasPrefix("their ") else { return false }
            return Self.actor(String(subject))==agent
        }

        // Accept a dropped letter only in a generic self-reference, never
        // in an entity, measurement, predicate or named comparator.
        private static func genericEvaluation(_ q:String) -> Bool {
            guard let m=q.wholeMatch(of:#/(?:is|was) (?:there )?(?:any |a )?(?:human|manual) (?:evaluation|assessment)(?: performed| conducted| involved(?: in evaluating this ([a-z]+))?)?/#) else { return false }
            guard let noun=m.1 else { return true }
            return ["model","method","approach","system","work","framework"].contains { name in
                name==noun || (name.count>=6 && name.count==noun.count+1 && noun.difference(from:name).count==1)
            }
        }

        private static func argument(_ text:String) -> String {
            text.replacing(#/^(?:any |a |an |the )/#,with:"")
                .replacing(#/\b(?:manual|human) (?:assessments?|evaluations?)\b/#,with:"human evaluation")
                .replacing(#/\bdata set(s?)\b/#) { "dataset"+$0.1 }
                .replacing(#/\bpre-trained\b/#,with:"pretrained")
                .replacing(#/\bjudgement(s?)\b/#) { "judgment"+$0.1 }
        }

        private static func action(_ verb:String) -> String {
            switch verb {
            case "use","uses","used","employ","employs","employed","utilize","utilizes","utilized": return "use"
            case "carry out","carries out","carried out","conduct","conducted","conducts","perform","performs","performed","run","ran","runs","do": return "conduct"
            case "collect","collects","collected","gather","gathers","gathered","collection": return "collect"
            case "introduce","introduces","introduced","propose","proposes","proposed": return "propose"
            case "evaluate","evaluates","evaluated","assess","assessed","assesses","evaluation","assessment": return "evaluate"
            case "analyze","analyzes","analyzed","analyse","analyses","analysed","analysis": return "analyze"
            case "annotation": return "annotate"
            case "classification": return "classify"
            case "detection": return "detect"
            case "prediction": return "predict"
            case "extraction": return "extract"
            case "measurement": return "measure"
            case "training": return "train"
            default: return verb
            }
        }

        // Change grammatical form only. Keep the object, its modifiers and
        // the original verb's negation. A plan or mention is not an event.
        private static func event(_ verb:String, _ phrase:String) -> (String,String) {
            let predicate=action(verb)
            if predicate=="conduct",
               let m=phrase.wholeMatch(of:#/(?:(?:a|an|the) )?(assessment|evaluation|analysis|measurement|collection) of ([\w-]+(?: [\w-]+){0,5})/#) {
                return (action(String(m.1)),argument(String(m.2)))
            }
            if predicate=="evaluate" {
                if let m=phrase.wholeMatch(of:#/([\w-]+(?: [\w-]+){0,4}) for (coherence|accuracy|consistency|fluency|quality|bias|reliability|robustness)/#) {
                    return ("evaluate",String(m.2)+" of "+argument(String(m.1)))
                }
                if let m=argument(phrase).wholeMatch(of:#/(coherence|accuracy|consistency|fluency|quality|bias|reliability|robustness) of (.+)/#) {
                    return ("evaluate",String(m.1)+" of "+argument(String(m.2)))
                }
            }
            return (predicate,argument(phrase))
        }

        init?(_ question:String) {
            let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines).replacing(#/[?.]+$/#,with:"")
            guard !q.contains(Self.scope) else { return nil }
            var nounPhrase:String?
            if Self.genericEvaluation(q) {
                agent="we"
                predicate="conduct"
                object="human evaluation"
            } else if q.contains(#/^(?:do|did) (?:they|the authors) (?:suggest|propose|discuss|describe) (?:any )?(?:future |possible )?extensions? (?:to|of) this work$/#) {
                agent="this work"
                predicate="extend"
                object="future work"
                claim="this work can be extended."
                return
            } else if let m=q.wholeMatch(of:#/(is|was|are|were) ([\w-]+(?: [\w-]+){0,5}) (used|employed|utilized|evaluated|assessed|conducted|performed|carried out|proposed|introduced|collected|gathered) by ([\w-]+(?: [\w-]+){0,3})/#) {
                agent=Self.actor(String(m.4))
                predicate=Self.action(String(m.3))
                object=Self.argument(String(m.2))
                claim="\(m.2) \(m.1) \(m.3) by \(m.4)."
                return
            } else if let m=q.wholeMatch(of:#/(?:do|does|did) ([\w-]+(?: [\w-]+){0,3}?) (use|employ|utilize|evaluate|assess|measure|analyze|analyse|conduct|perform|carry out|run|do|propose|introduce|collect|gather) ([\w-]+(?: [\w-]+){0,11})/#) {
                agent=Self.actor(String(m.1))
                let event=Self.event(String(m.2),String(m.3))
                predicate=event.0
                if predicate=="use", let (tool,goal)=Purpose.split(String(m.3)) {
                    object=tool
                    purpose=goal
                    if goal.target.isEmpty { nounPhrase=String(m.3) }
                } else {
                    guard event.1.split(separator:" ").count<=6 else { return nil }
                    object=event.1
                    // Determiners can be ignored for matching, but the
                    // hypothesis should remain a grammatical sentence.
                    if m.3=="the "+object || m.3=="a "+object || m.3=="an "+object {
                        nounPhrase=String(m.3)
                    }
                }
            } else { return nil }
            guard !object.isEmpty, !object.contains(#/\b(?:if|when|under|using|instead|also|additional|same|own)\b/#) else { return nil }
            let verb=agent=="we" ? predicate : predicate+"s"
            let complement=purpose.map { $0.target.isEmpty ? "" : " to \($0.verb) \($0.target)" } ?? ""
            claim="\(agent) \(verb) \(nounPhrase ?? object)\(complement)."
        }

        // A target named later in the sentence cannot fill this verb's
        // object slot. Negation must belong to this predicate, not a modifier.
        func align(_ statement:String) -> Bool? {
            let text=statement.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
                .replacing(#/[.]+$/#,with:"")
            if predicate=="extend" {
                guard text.contains(#/^(?:(?:this|our) work can be extended to|we (?:plan|propose) to extend (?:this|our) work (?:to|by)) [a-z]/#),
                      !text.contains(#/\b(?:not|never|if|unless|but|whether)\b/#) else { return nil }
                return true
            }
            // Only affirmative findings license a finite complement. The
            // embedded clause still needs its own actor; NLI sees both.
            let s=text.replacing(#/^(?:we (?:show|showed|find|found|demonstrate|demonstrated|confirm|confirmed)|our results (?:show|demonstrate|confirm)) that /#,with:"")
            if s != text && s.contains(#/\b(?:may|might|could|unless|if|whether|apparently|possibly|likely|probably)\b/#) { return nil }
            // Bind two finite predicates to one explicit actor only. Never
            // transfer negation, a modifier or a second subject across "and".
            if s.contains(" and "), !s.contains(#/\b(?:not|without|never|only|no|neither|or|unless|if|but|except|instead|whether|who|that|which|when|while)\b/#) {
                let clauses=s.components(separatedBy:" and ")
                let verb=#/^(?:collect(?:s|ed)?|gather(?:s|ed)?|evaluate[ds]?|assess(?:es|ed)?|use[ds]?|employ(?:s|ed)?|conduct(?:s|ed)?|perform(?:s|ed)?|introduce[ds]?|propose[ds]?) [\w-]+(?: [\w-]+){0,7}$/#
                if clauses.count==2, !clauses[0].contains(#/\b(?:to|for|using|by|via)\b/#),
                   let (subject,first)=ownedClause(clauses[0]),first.contains(verb) {
                    let second=clauses[1].replacing(#/^then /#,with:"")
                    if second.contains(verb) { return bind(clauses[0]) ?? bind(subject+" "+second) }
                }
            }
            return bind(s)
        }

        private func ownedClause(_ text:String) -> (String,Substring)? {
            let words=agent.split(separator:" ").count
            let parts=text.split(separator:" ",maxSplits:words)
            guard words>0, parts.count>words else { return nil }
            let subject=text[..<parts[words-1].endIndex]
            guard ownsAction(subject) else { return nil }
            return (String(subject),parts[words])
        }

        private func bind(_ statement:String) -> Bool? {
            var s=statement
            if let purpose {
                if let (_,clause)=ownedClause(s),purpose.matches(clause,tool:object) { return true }
                if let m=s.wholeMatch(of:#/(?:in order )?to ([\w-]+(?: [\w-]+){1,6}), ([\w-]+(?: [\w-]+){2,10})/#) {
                    s=String(m.2)+" to "+m.1
                }
            }
            if let passive=s.wholeMatch(of:#/([\w-]+(?: [\w-]+){0,5}) (?:is|was|are|were) (not )?(used|employed|utilized|evaluated|assessed|conducted|performed|carried out|proposed|introduced|collected|gathered) by ([\w-]+(?: [\w-]+){0,3})/#) {
                guard purpose==nil else { return nil }
                guard ownsAction(passive.4), Self.action(String(passive.3))==predicate,
                      Self.argument(String(passive.1))==object else { return nil }
                return passive.2==nil
            }
            if agent=="we", purpose==nil,
               let result=s.wholeMatch(of:#/our (assessment|evaluation|analysis|measurement) of ([\w-]+(?: [\w-]+){0,5}) (?:showed|shows|found|revealed|indicated|demonstrated) (.+)/#) {
                guard Self.action(String(result.1))==predicate, Self.argument(String(result.2))==object,
                      !result.3.contains(#/\b(?:if|unless|not|never|without|no|instead)\b/#) else { return nil }
                return true
            }
            guard let m=s.wholeMatch(of:#/(?:in this (?:work|paper|study), |here, )?([\w-]+(?: [\w-]+){0,3}?) (?:also )?((?:(?:do|does|did) not |never )?)(use[ds]?|employ(?:ed|s)?|utilize[ds]?|evaluate[ds]?|assess(?:ed|es)?|measure[ds]?|analy[sz]e[ds]?|conduct(?:s|ed)?|perform(?:ed|s)?|(?:carry|carries|carried) out|runs?|ran|propose[ds]?|introduce[ds]?|collect(?:ed|s)?|gather(?:s|ed)?) (.+)/#),
                  ownsAction(m.1) else { return nil }
            var target=String(m.4)
            guard !target.contains(#/\b(?:not|only|never|except|without|instead|neither|unless|but|although|rather|no|whereas|however)\b|n't\b|[;?]/#) else { return nil }
            if let purpose {
                guard Self.action(String(m.3))==predicate,
                      let (tool,goal)=Purpose.split(target), tool==object, goal.verb==purpose.verb else { return nil }
                // A specific affirmative use demonstrates a general purpose.
                // Denying one use never rules out other uses.
                guard goal.target==purpose.target || (purpose.target.isEmpty && m.2.isEmpty) else { return nil }
                return m.2.isEmpty
            }
            if m.2.isEmpty, let relative=target.firstMatch(of:#/,? which (?:shows?|showed|reveals?|revealed|indicates?|indicated|demonstrates?|demonstrated) /#) {
                target=String(target[..<relative.range.lowerBound])
            }
            let event=Self.event(String(m.3),target)
            guard event.0==predicate else { return nil }
            if predicate=="conduct" && object=="human evaluation" {
                guard target.contains(#/^(?:(?:a|one|two|three|several|multiple|\d+) )?(?:manual|human) (?:evaluation|assessment)s?(?:$| (?:using|to|on|with|in) )/#) else { return nil }
            } else {
                guard event.1==object else { return nil }
            }
            return m.2.isEmpty
        }
    }

    // A shared predicate can cover two explicitly named materials. One
    // public artifact or a different team's release cannot stand for both.
    private struct JointAvailability {
        let materials:Set<String>
        let claim:String

        init?(_ question:String) {
            let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
            guard let m=q.wholeMatch(of:#/are (?:both )?their (code|data|dataset|corpus|model|software|annotations) and (?:their )?(code|data|dataset|corpus|model|software|annotations) (?:public|publicly available)\??/#),
                  m.1 != m.2 else { return nil }
            materials=[String(m.1),String(m.2)]
            claim="our \(m.1) and \(m.2) are publicly available."
        }

        func align(_ sentence:String) -> Bool? {
            let s=sentence.lowercased().replacing(#/\.$/#,with:"")
            let names:Set<String>, status:String
            if let m=s.wholeMatch(of:#/our (\w+) and (?:our )?(\w+) are (.+)/#) {
                names=[String(m.1),String(m.2)]
                status=String(m.3)
            } else if let m=s.wholeMatch(of:#/our (?:system|project|package|toolkit), including (?:our )?(\w+) and (?:our )?(\w+), is (.+)/#) {
                names=[String(m.1),String(m.2)]
                status=String(m.3)
            } else { return nil }
            guard names==materials else { return nil }
            if status=="both not publicly available" { return false }
            guard !status.contains(#/\b(?:not|no|never|unless|only|except|neither|without|restricted|if|request|approval|private|but|however|excluding|will|may|could|might|would|plan|registered|subscribers|members|authorized|permission|limited)\b|n't\b/#),
                  status.contains(#/^(?:public|publicly available|available as an open[ -]source (?:project|package))(?:$| (?:on|at|for free|and) )/#) else { return nil }
            return true
        }
    }

    // Lexical overlap is not measurement identity. Keep the metric, its
    // averaging convention, units and evaluation condition in the same slot.
    private struct Measurement {
        let owner:String
        let verb:String
        let target:Target
        let claim:String

        struct Target {
            let metric:String
            let value:String?
            let condition:String

            init?(_ phrase:String) {
                let text=phrase.replacing(#/^(?:an?|the) /#,with:"")
                    .replacing(#/\b(macro|micro|weighted)[ -](?:averaged[ -])?f[ -]?1(?:[ -]score)?\b/#) { $0.1+" f1" }
                    .replacing(#/\bf[ -]?1(?:[ -]score)?\b/#,with:"f1")
                    .replacing(#/\b(\d+(?:\.\d+)?) (?:percent\b|%)/#) { $0.1+"%" }
                guard let m=text.wholeMatch(of:#/(?:(\d+(?:\.\d+)?(?:%| ms| seconds?| minutes?| hours?)?) )?((?:(?:macro|micro|weighted) )?(?:f1|precision|recall)|accuracy|error rate|(?:training|inference) (?:time|latency)|latency|throughput|memory usage|performance)(?: of (\d+(?:\.\d+)?(?:%| ms| seconds?| minutes?| hours?)?))?((?: on | for | in | with )[\w-]+(?: [\w-]+){0,6})?/#),
                      m.1==nil || m.3==nil,
                      !text.contains(#/\b(?:and|or|but|not|except|only|all|either|both|than|versus|against|without|if|unless|before|after)\b/#) else { return nil }
                metric=String(m.2)
                value=(m.1 ?? m.3).map(String.init)
                condition=m.4.map(String.init) ?? ""
            }
        }

        init?(_ question:String) {
            let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
                .replacing(#/[?.]+$/#,with:"")
                .replacing(#/\bmeasure how well they perform on (longer|shorter) sequences(?: specifically)?$/#) { "measure performance on "+$0.1+" sequences" }
            guard let m=q.wholeMatch(of:#/(?:do|does|did) ([\w-]+(?: [\w-]+){0,3}?) (achieve|obtain|report|measure|evaluate) (.+)/#),
                  !m.1.contains(#/\b(?:not|never|only|all|either|both|each|and|or|other|also)\b/#),
                  let metric=Target(String(m.3)) else { return nil }
            owner=["they","the authors","the paper","this paper"].contains(m.1) ? "we" :
                String(m.1).replacing(#/^their /#,with:"our ")
            verb=String(m.2)
            target=metric
            claim=owner+" "+verb+(owner=="we" ? " " : "s ")+m.3+"."
        }

        func align(_ sentence:String) -> Bool? {
            let s=sentence.lowercased().replacing(#/\.$/#,with:"")
            guard let m=s.wholeMatch(of:#/([\w-]+(?: [\w-]+){0,3}?) ((?:(?:did|does|do) not |never )?)(achieve[ds]?|obtain(?:ed|s)?|report(?:ed|s)?|measure[ds]?|evaluate[ds]?) (.+)/#),
                  m.1==owner, m.3.hasPrefix(verb), let observed=Target(String(m.4)),
                  observed.metric==target.metric, observed.condition==target.condition else { return nil }
            let affirmative=m.2.isEmpty
            // Reporting a value establishes that the metric was reported.
            // Denying a specific value does not deny reporting the metric.
            guard observed.value==target.value || (affirmative && verb=="report" && target.value==nil) else { return nil }
            return affirmative
        }
    }

    // Parse the positive proposition first. Only a negator attached to
    // that predicate can deny it; a missing mention is never a denial.
    private struct DirectPredicate {
        let subject:String
        let predicate:String
        let complement:String
        let claim:String
        let auxiliary:Bool

        private static func subject(_ phrase:Substring) -> String {
            if phrase=="they" || phrase=="the authors" { return "we" }
            return String(phrase).replacing(#/^their /#,with:"our ")
        }

        private static func key(_ text:String) -> String {
            text.replacing(#/\bannotated by hand\b/#,with:"manually annotated")
                .replacing(#/\bdata sets?\b/#) { $0.output.hasSuffix("s") ? "datasets" : "dataset" }
                .replacing(#/\bpre-trained\b/#,with:"pretrained")
                .replacing(#/\bregularisation\b/#,with:"regularization")
        }

        // Last resort for previously unparsed English questions. The
        // tagger proposes a boundary only; no tokens may be discarded or
        // reordered except for moving the leading auxiliary. Fail closed
        // on ambiguous boundaries or missing local language resources.
        init?(grammar question:String) {
            let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines).replacing(#/[?.]+$/#,with:"")
            guard q.count<=240, q.wholeMatch(of:#/[a-z]+(?: [a-z0-9-]+){2,24}/#) != nil,
                  !q.contains(#/\b(?:not|no|never|without|except|only|all|any|some|every|each|both|either|neither|than|versus|against|other|same|more|less|and|or|if|unless|always|sometimes|ever|before|after|whether|which|who|what|where|when|why|how|that|instead|also|solely|exactly|often|likely|significantly|possibly|perhaps|might|would|could|should)\b/#)
            else { return nil }
            let words=q.split(separator:" ")
            let aux=String(words[0])
            let copula=["is","are","was","were"].contains(aux)
            guard copula || ["do","does","did","can"].contains(aux) else { return nil }
            let tagger=NLTagger(tagSchemes:[.lexicalClass])
            tagger.string=q
            let range=q.startIndex..<q.endIndex
            tagger.setLanguage(.english,range:range)
            let tags=tagger.tags(in:range,unit:.word,scheme:.lexicalClass,options:[.omitWhitespace,.omitPunctuation])
            guard tags.count==words.count,zip(tags,words).allSatisfy({ $0.0 != nil && q[$0.1]==$1 }) else { return nil }
            let boundaries=tags.indices.dropFirst(2).filter { i in
                guard tags[i-1].0 == .noun else { return false }
                if copula {
                    return tags[i].0 == .adjective || (tags[i].0 == .verb && words[i].hasSuffix("ed"))
                }
                return tags[i].0 == .verb && !words[i].hasSuffix("ing")
            }
            guard boundaries.count==1, let i=boundaries.first,
                  !tags[1..<i].contains(where:{ $0.0 == .verb || $0.0 == .pronoun || $0.0 == .conjunction }),
                  !["it","this","that","they","we","there","their","our"].contains(words[1]),
                  copula || i+1<words.count else { return nil }
            subject=words[1..<i].joined(separator:" ")
            auxiliary=copula || aux=="can"
            predicate=auxiliary ? aux : String(words[i])
            complement=words[(auxiliary ? i : i+1)...].joined(separator:" ")
            claim=subject+" "+aux+" "+words[i...].joined(separator:" ")+"."
        }

        init?(_ question:String) {
            let q=Self.key(question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines).replacing(#/[?.]+$/#,with:""))
            guard !q.contains(#/\b(?:not|no|never|without|except|each|all|every|both|only|either|neither|other|same|than|versus|against|and|or|instead|some|always|sometimes|if|unless|whether|exactly|more|less|better|worse|entire|solely|ever|before|after)\b|n't\b|[,;:]/#) else { return nil }
            if let m=q.wholeMatch(of:#/(is|are|was|were) ([\w-]+(?: [\w-]+){0,5}?) ((?:associated with|correlated with|linked to|multilingual|monolingual|bilingual|balanced|de-identified|anonymized|supervised|pretrained|publicly available|freely available|public|open-source|manually annotated|automatically annotated|annotated|reported|evaluated|tested|performed|conducted|included|required|necessary|provided|released|available|supported|based|affected|subject)(?: [\w-]+){0,6})/#) {
                subject=Self.subject(m.2)
                predicate=String(m.1)
                complement=String(m.3)
                auxiliary=true
            } else if let m=q.wholeMatch(of:#/can ([\w-]+(?: [\w-]+){0,4}?) ((?:be|use|handle|accept|support|detect|learn|generate|process|predict|identify|perform)(?: [\w-]+){1,7})/#) {
                subject=Self.subject(m.1)
                predicate="can"
                complement=String(m.2)
                auxiliary=true
            } else if let m=q.wholeMatch(of:#/(?:do|does|did) ([\w-]+(?: [\w-]+){0,6}?) (include|contain|require|need|support|allow|provide|accept|annotate|crowdsource|test|train|fine-tune|release|assume|report|hurt|harm|affect|reduce|increase|improve|degrade) ([\w-]+(?: [\w-]+){0,8})/#) {
                subject=Self.subject(m.1)
                predicate=String(m.2)
                complement=String(m.3)
                auxiliary=false
            } else { return nil }
            guard !["it","this","that","there"].contains(subject) else { return nil }
            let singular=q.hasPrefix("does ") || (q.hasPrefix("did ") && subject != "we" && !subject.hasSuffix("s"))
            claim=subject+" "+predicate+(!auxiliary && singular ? "s " : " ")+complement+"."
        }

        // Non-modal, unqualified zero objects only. Never transform
        // "no additional data", "no evidence" or a different subject.
        func normalized(_ statement:String) -> String {
            let text=statement.lowercased().replacing(#/\.$/#,with:"")
            guard ["require","need","include","contain"].contains(predicate),
                  !complement.contains(#/\b(?:evidence|additional|further|more|extra|significant|any)\b/#),
                  text==subject+" "+predicate+"s no "+complement else { return statement }
            return subject+" does not "+predicate+" "+complement+"."
        }

        func align(_ statement:String) -> Bool? {
            let s=Self.key(statement.lowercased().replacing(#/\.$/#,with:""))
                .replacing(#/^(?:in this (?:paper|study|work), |we (?:found|show|confirmed) that )/#,with:"")
            guard s.hasPrefix(subject+" ") else { return nil }
            let phrase=String(s.dropFirst(subject.count+1))
            if auxiliary {
                if phrase==predicate+" "+complement { return true }
                if phrase==predicate+" not "+complement || (predicate=="can" && phrase=="cannot "+complement) { return false }
                return nil
            }
            let verbs=["harm","hurt"].contains(predicate) ? ["harm","hurt"] : [predicate]
            // A "without" adjunct shares the matrix subject only for a
            // single, asserted result. Keep the entire clause for NLI.
            if ["harm","hurt"].contains(predicate),
               let m=phrase.wholeMatch(of:#/(?:improves?|improved|increases?|increased|reduces?|reduced|maintains?|maintained) (?:accuracy|recall|precision|performance|latency|cost|memory usage) without (?:harming|hurting) (.+)/#),
               m.1==complement { return false }
            for verb in verbs {
                let past=verb=="hurt" ? verb : verb+(verb.hasSuffix("e") ? "d" : "ed")
                if [verb,verb+"s",past].contains(where:{ phrase==$0+" "+complement }) { return true }
                if ["do not ","does not ","did not "].contains(where:{ phrase==$0+verb+" "+complement }) ||
                    phrase=="never "+past+" "+complement { return false }
            }
            return nil
        }
    }

    struct Comparison {
        let subject:String
        let target:String
        let direction:String

        init?(_ question:String) {
            guard let m=question.lowercased().wholeMatch(of:#/(?:do|did|does) (?:the )?([\w-]+)(?: models?| approaches?| methods?| systems?)? perform (better|worse) than (?:the )?(?:previous )?([\w-]+)(?: models?| approaches?| methods?| systems?| ones?)?\??/#),
                  m.1 != m.3, !["it","they","this","their","our","model","method","system"].contains(String(m.1)) else { return nil }
            subject=String(m.1)
            target=String(m.3)
            direction=String(m.2)
        }

        func matches(_ statement:String) -> Bool {
            let relations=statement.lowercased().matches(of:#/\b([\w-]+)(?: models?| approaches?| methods?| systems?)? (?:performs?|performed|produces?|produced|achieves?|achieved|yields?|yielded) (better|worse)(?: results?| scores?| performance)? than (?:the )?(?:previous )?([\w-]+)\b/#)
            return relations.count==1 && relations.first.map {
                $0.1==subject && $0.2==direction && $0.3==target
            }==true
        }
    }
    struct PassageTrace:Codable,Equatable {
        let book:UUID
        let page:Int
        var outcome="notExamined"
        var windows=[String:Int]()
        var attribution:[String:Int]?
        var scores=[InferenceScores]()
        var links:[LinkTest]?
        var selectedLink:Bridge?
        var trialCandidates,trialBindings:Int?
        var preflightReason:String?
        var reviewScreen:String?
        var entityScreen:String?
        var contrastGap:String?

        mutating func record(_ reason:String) {
            windows[reason,default:0]+=1
            let stages=["empty","attribution","definitionScreen","linkedReview","spellingReview","relation","anchor","threshold","supported","conflict"]
            if (stages.firstIndex(of:reason) ?? 0) > (stages.firstIndex(of:outcome) ?? -1) {
                outcome=reason
            }
        }
    }
    // Decision gates, not calibrated probabilities. Contradiction scores
    // have a lower range and require an explicit local negation.
    static func decision(_ score:InferenceScores, statement:String) -> Bool? {
        let negative=statement.contains(#/\b(?:no|not|never|without|cannot)\b/#)
        if negative && score.contradiction>=0.70 && score.entailment<=0.30 { return false }
        if !negative && score.entailment>=0.90 && score.contradiction<=0.10 { return true }
        return nil
    }

    struct Window {
        let literal:String
        let statement:String
        let linked:Bool
        var bridge:Bridge? = nil
    }

    enum Bridge:String,Codable { case identity, proposition, relation }
    struct LinkTest:Codable,Equatable {
        let kind:Bridge
        let statementScore:InferenceScores
        let passageScore:InferenceScores
        let agreed:Bool
    }

    // A discourse link is a candidate proof, not evidence by itself. Bind
    // only explicit references to the immediately preceding sentence, with
    // the complete original pair as the inseparable unit of citation.
    private struct Discourse {
        let frame:DirectPredicate

        func connect(_ context:String,_ result:String,literal:String) -> Window? {
            guard literal.count<=600, context.hasSuffix("."),result.hasSuffix("."),
                  !literal.contains(where:\.isNewline),
                  !literal.lowercased().contains(#/\b(?:perhaps|might|could|may|would|possibly|unlikely|apparently|suggests?|potentially|except|unless|if|only|neither|either|but|however|whereas|although|significant|significantly|insufficient|inconclusive)\b/#)
            else { return nil }
            func link(_ kind:Bridge,_ statement:String) -> Window {
                Window(literal:literal,statement:statement,linked:true,bridge:kind)
            }
            let first=context.lowercased(), second=result.lowercased()
            // A single named object, optionally followed by a defined
            // acronym. Do not borrow a name from a comparator or list.
            let object=context.replacing(#/^(.+) was (assessed|evaluated|examined|tested|analyzed|studied|selected|used)\.$/#) {
                "We "+$0.2+" "+$0.1+"."
            }
            if let m=object.wholeMatch(of:#/We (?:assessed|evaluated|examined|tested|analyzed|studied|selected|used) ((?:(?:[Tt]he|[Oo]ur) )?[\w-]+(?: [\w-]+){0,4}?)(?: \(([A-Z]{2,6})\))?\./#),
               m.1.lowercased()==frame.subject, frame.subject != "we",
               !frame.subject.contains(#/\b(?:with|for|in|as|on|versus|of|using|from|by|into|to|whether|that|which|via|its|their)\b/#) {
                var references=["It"]
                let words=m.1.split(separator:" ").filter { !["the","our"].contains($0.lowercased()) }
                guard let head=words.last else { return nil }
                if words.count>1 { references.append("This "+head.lowercased()) }
                if let short=m.2 {
                    let initials=String(words.compactMap(\.first)).uppercased()
                    guard initials==String(short) else { return nil }
                    references.append(String(short))
                }
                guard let word=references.first(where:{ result.hasPrefix($0+" ") }) else { return nil }
                return link(.identity,frame.subject+result.dropFirst(word.count))
            }
            // An explicit response to an embedded question carries the
            // entire proposition, not just the nearest noun phrase.
            if let m=first.wholeMatch(of:#/(?:we |this study )(?:tested|investigated|examined|assessed|evaluated) whether (.+\.)/#),
               m.1==frame.claim, frame.subject != "we",
               let response=second.wholeMatch(of:#/(?:we found that )?this was (not )?the case\./#) {
                if response.1==nil { return link(.proposition,String(m.1)) }
                let aux=frame.auxiliary ? frame.predicate : "does"
                let rest=frame.auxiliary ? frame.complement : frame.predicate+" "+frame.complement
                return link(.proposition,frame.subject+" "+aux+" not "+rest+".")
            }
            // A symmetric nominal relation has two endpoints. Require
            // both and the relation type; a null p-value is not a denial.
            guard let m=first.wholeMatch(of:#/(?:we |this study )(?:tested|investigated|examined|assessed|evaluated) the (association|correlation) between ([\w -]+) and ([\w -]+)\./#),
                  !m.2.contains(" and "), !m.3.contains(" and "), m.2 != m.3,
                  let tail=frame.complement.firstMatch(of:#/^(associated|correlated) with (.+)$/#),
                  (tail.1=="associated")==(m.1=="association"),
                  Set([String(m.2),String(m.3)])==Set([frame.subject,String(tail.2)]) else { return nil }
            let kind=String(m.1)
            let denied=["no "+kind+" was found.","we found no "+kind+".","no "+kind+" was observed.","we observed no "+kind+"."]
            let affirmed=["this "+kind+" was confirmed.","this "+kind+" was observed."]
            guard denied.contains(second) || affirmed.contains(second) else { return nil }
            return link(.relation,frame.subject+" "+frame.predicate+(denied.contains(second) ? " not " : " ")+frame.complement+".")
        }
    }

    // Do not pick the nearest capitalized word. Require one explicit name,
    // and a compatible type for demonstratives such as "this dataset".
    private struct Antecedent {
        let name:String
        let kind:String?

        init?(_ introduction:String) {
            if let m=introduction.wholeMatch(of:#/We (?:introduce|present|developed|created|built) (?:the )?([A-Z][\w-]*)(?: (system|model|dataset|application|method|corpus|parser))?\./#) {
                name=String(m.1)
                kind=m.2.map(String.init)
            } else if let m=introduction.wholeMatch(of:#/(?:Our|The proposed) (system|model|dataset|application|method|corpus|parser) (?:is|is called|is named) ([A-Z][\w-]*)\./#) {
                name=String(m.2)
                kind=String(m.1)
            } else if let m=introduction.wholeMatch(of:#/We (?:call|named) our (system|model|dataset|application|method|corpus|parser) ([A-Z][\w-]*)\./#) {
                name=String(m.2)
                kind=String(m.1)
            } else if let m=introduction.wholeMatch(of:#/([A-Z][\w-]*) is our (?:proposed )?(system|model|dataset|application|method|corpus|parser)\./#) {
                name=String(m.1)
                kind=String(m.2)
            } else { return nil }
            guard !["it","this","that","they","we","our","a","the"].contains(name.lowercased()) else { return nil }
        }

        func subject(for question:String) -> String {
            guard let kind else { return name }
            let words=question.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "-" }
            if let index=words.firstIndex(of:Substring(name.lowercased())) {
                guard words.dropFirst(index+1).first==Substring(kind) else { return name }
                let article=words[..<index].last=="the" ? "the " : ""
                return article+name+" "+kind
            }
            // A generic author reference is permitted only for the
            // explicitly defined type. A named question must match by name.
            if words.dropFirst().prefix(2).elementsEqual(["their",Substring(kind)]) { return "our "+kind }
            return name
        }
    }

    // Resolve only an immediately adjacent, single-subject reference. Keep
    // the two original sentences together for highlighting and inspection.
    static func windows(_ passage:String, question:String="") -> [Window] {
        windows(passage,question:question,frame:DirectPredicate(question))
    }

    private static func windows(_ passage:String,question:String,frame:DirectPredicate?) -> [Window] {
        var output=[Window]()
        let discourse=frame.map { Discourse(frame:$0) }
        var prior:Range<String.Index>?
        for match in passage.matches(of:#/(?:[^.!?;\n]|\.(?=\d))+(?:[.!?;](?=\s|$)|$)/#) {
            let literal=String(match.output).trimmingCharacters(in:.whitespacesAndNewlines)
            defer { prior=match.range }
            guard !literal.isEmpty, literal.count<=600 else { continue }
            if let prior, let discourse,
               let link=discourse.connect(String(passage[prior]).trimmingCharacters(in:.whitespaces),
                                          literal,literal:String(passage[prior.lowerBound..<match.range.upperBound]).trimmingCharacters(in:.whitespaces)) {
                output.append(link)
                continue
            }
            if let pronoun=literal.firstMatch(of:#/^(?:It|This (system|model|dataset|application|method|corpus|parser)) (.+)$/#) {
                guard let prior, passage[prior].hasSuffix("."),
                      !passage[prior.upperBound..<match.range.lowerBound].contains("\n"),
                      let intro=Antecedent(String(passage[prior]).trimmingCharacters(in:.whitespaces)),
                      pronoun.1==nil || pronoun.1.map(String.init)==intro.kind
                else { continue }
                let pair=String(passage[prior.lowerBound..<match.range.upperBound]).trimmingCharacters(in:.whitespaces)
                output.append(Window(literal:pair,statement:intro.subject(for:question)+" "+pronoun.2,linked:true))
            } else {
                output.append(Window(literal:literal,statement:literal,linked:false))
            }
        }
        return output
    }

    static func terms(_ text:String) -> Set<String> {
        let ignore:Set<String>=["did","will","would","could","should","any","some","our","authors","paper","work","study","method","approach","system","model","proposed","other","only","each","one","use","using","used","provide","conduct","performed","perform","based"]
        return Set(Finding.keywords(text).subtracting(ignore).map { word in
            if word.hasPrefix("evaluat") { return "evaluation" }
            if word.hasPrefix("annotat") { return "annotation" }
            if word.hasPrefix("crowdsourc") { return "crowdsourcing" }
            if word.hasPrefix("train") { return "training" }
            if word.hasPrefix("availab") { return "available" }
            if word=="manual" || word=="manually" { return "human" }
            if word=="app" { return "application" }
            return word.count>4 && word.hasSuffix("s") ? String(word.dropLast()) : word
        })
    }

    static func statement(_ question:String) -> String? {
        let q=question.lowercased().trimmingCharacters(in:.whitespacesAndNewlines).replacing(#/[?.]+$/#,with:"")
        if let frame=Comparison(q) { return "\(frame.subject) performs \(frame.direction) than \(frame.target)." }
        guard !q.contains(#/\b(?:not|never|no|without|except|or|every|all|any language)\b|n't\b|[?;]/#) else { return nil }
        if q.contains(#/^(?:(?:do|did) (?:they|the authors) (?:do|conduct|perform|run) (?:any |a )?|(?:is|was) )(?:manual|human) evaluation(?: performed)?$/#) {
            return "the authors performed a human evaluation."
        }
        if let m=q.firstMatch(of:#/^(is|are|was|were) there (.+)$/#) { return "there \(m.1) \(m.2)." }
        // A pronoun or explicit author subject gives an unambiguous split,
        // even for verbs not in the noun-phrase parser's vocabulary.
        if let m=q.firstMatch(of:#/^(?:do|did) (?:they|the authors) ([a-z][\w-]* .+)$/#) {
            return "the authors \(m.1)."
        }
        if let m=q.firstMatch(of:#/^(do|does|did) (.+?) (assume|recommend|experiment|try|propose|add|tackle|fine-tune|translate|reduce|give|stack|apply|evaluate|compare|report) (.+)$/#) {
            return "\(m.2) \(m.1) \(m.3) \(m.4)."
        }
        if let m=q.firstMatch(of:#/^(is|are|was|were) (.+?) ((?:a|an|the|more|less|higher|lower|better|worse|faster|slower|smaller|larger|used|verified|performed|evaluated|trained|tested|conducted|done|caused|affected|based|capable|able|possible|available|publicly|decidable|open|significant|related|different|similar|supported|provided|included|released|necessary|sufficient)\b.*)$/#) {
            return "\(m.2) \(m.1) \(m.3)."
        }
        if let m=q.firstMatch(of:#/^(does|did|do|can|could|would|will|should|has|have) (.+?) ((?:use|have|include|provide|evaluate|perform|support|conduct|do|run|work|compare|beat|outperform|improve|report|collect|test|explore|release|make|show|find|achieve|require|need|train|take|generate|consider|contain|apply|demonstrate|automatically|address|generalize|extend|been|used|tested|evaluated)\b.*)$/#) {
            return "\(m.2) \(m.1) \(m.3)."
        }
        return nil
    }

    static func attributionFailure(_ question:String, to sentence:String) -> String? {
        let q=question.lowercased(), s=sentence.lowercased()
        if let frame=Comparison(q) {
            return frame.matches(s) && !s.contains(#/\b(?:might|may|could|would|not|never|whether|unclear|hypothesis)\b/#) ? nil : "comparator"
        }
        // "Compare to" and "compare against" name the same operation.
        // Bind the comparator to the authors' verb, not a nearby mention.
        if let m=q.wholeMatch(of:#/(?:do|did) (?:they|the authors) compare (?:against|to|with) (?:the )?(state-of-the-art|previous|existing|baseline)(?: models?| systems?| methods?)?\??/#) {
            guard let match=s.firstMatch(of:#/^we (?:(?:investigate|evaluate|test|apply|assess) [\w -]+ and )?(?:(?:do|did) not )?compare(?:d)? (?:it |our (?:model|method|system|approach) )?(?:to|with|against) (?:the |following |existing )*(state-of-the-art|previous|existing|baseline)(?= (?:models?|methods?|systems?)\b|[.:]|$)/#),
                  match.1==m.1, !s.contains(#/\b(?:if|unless|whether|instead|except|only|without|could|would|may|might|plan|intend)\b/#) else { return "comparator" }
            return nil
        }
        // Never erase quantifiers just because retrieval treats them as stopwords.
        if q.contains(#/\bonly\b/#) && !s.contains(#/\b(?:only|exclusively|solely)\b/#) { return "scope" }
        if q.contains(#/\bother\b/#) && !s.contains(#/\b(?:other|additional|another|beyond)\b/#) { return "scope" }
        if q.contains(#/\b(?:each|exactly|both)\b/#) && !q.matches(of:#/\b(?:each|exactly|both)\b/#).allSatisfy({s.contains($0.output)}) { return "scope" }
        func normalizedTerms(_ value:String) -> Set<String> {
            let normalized=value.replacing(#/\b(?:experiments?|experimented|experimenting)\b/#,with:"experiment")
                .replacing(#/\b(?:proposes?|proposed|proposing)\b/#,with:"propose")
                .replacing(#/\b(?:reports?|reported|reporting)\b/#,with:"report")
                .replacing(#/\b(?:tries|tried|trying)\b/#,with:"try")
                .replacing(#/\b(?:assumes?|assumed|assuming)\b/#,with:"assume")
                .replacing(#/\b(?:tests?|tested|testing)\b/#,with:"test")
                .replacing(#/\b(?:adds?|added|adding)\b/#,with:"add")
            return terms(normalized)
        }
        let needed=normalizedTerms(q), found=normalizedTerms(s)
        guard !needed.isEmpty, needed.isSubset(of:found) else { return "missingTerms" }
        guard !s.contains(#/\b(?:might|could|perhaps|hypothetically|unclear|unknown|future work|plan to|whether|would)\b/#) else { return "hedge" }
        if q.contains(#/\b(?:they|their|authors)\b/#) &&
            !s.contains(#/\b(?:we|our|this (?:study|paper|work))\b/#) { return "author" }
        if q.contains(#/\b(?:manual|human) evaluation\b/#) &&
            s.contains(#/\b(?:propose|intend|plan|hope|expect|decided) to\b/#) { return "intent" }
        if q.contains(#/\b(?:available|released|open source)\b/#),
           let subject=q.firstMatch(of:#/\b(application|app|dataset|code|model|corpus|software)\b/#) {
            let name=subject.1=="app" ? "application" : String(subject.1)
            guard let at=s.range(of:name), s[at.upperBound...].contains(#/^(?:\s+(?:is|was|has|been|now|not|made|publicly|freely|currently|also))*\s+(?:available|released|open source)\b/#) else { return "owner" }
        }
        return nil
    }

    // A study motivation can repeat every term in the question without
    // asserting an outcome. Check the speech act before lexical or NLI
    // scoring, irrespective of which predicate parser handled the query.
    static func nonAssertion(_ sentence:String) -> Bool {
        let s=sentence.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        return s.hasSuffix("?") || unresolved(s) ||
            s.contains(#/\b(?:aims?|aimed|aiming) (?:at|to)\b|\b(?:designed|intended|undertaken|conducted|planned|performed) to (?:assess|determine|explore|clarify|test|identify|investigate|evaluate|examine|establish)\b/#) ||
            s.contains(#/\b(?:the|our|this) (?:primary |secondary |main )?(?:aim|purpose|objective|goal|hypothesis|research question) (?:of |is |was )|^(?:objectives?|aims?|purpose|hypothesis):/#) ||
            s.contains(#/\b(?:hypothesi[sz](?:ed|e)|speculate[d]?|intend(?:ed)?|sought|seek) (?:that|to)\b/#)
    }

    static func unresolved(_ sentence:String) -> Bool {
        sentence.lowercased().contains(#/\b(?:inconclusive|equivocal|undetermined|unresolved|uncertain|unproven|controversial|inconsistent evidence|conflicting (?:evidence|results)|remains? to be (?:seen|established|determined)|cannot be (?:determined|established|excluded|confirmed))\b/#)
    }

    // Preserve an existing answer. Only a previously unanswered question
    // can acquire a new citation from the supplemental evidence pool.
    static func annotate(_ first:Finding,candidates:[Evidence],more:[Evidence],context:[Evidence]=[],
                         trials:TrialContext=TrialContext()) async throws -> Finding {
        let original=candidates+more
        let additional=context.prefix(19).filter { item in
            !original.contains(where:{ $0.book==item.book && $0.page==item.page && $0.quote==item.quote })
        }
        let pool=original+additional+trials.results
        var trace=pool.map { PassageTrace(book:$0.book,page:$0.page) }
        var result=first
        guard let check=first.checks?.first,check.category != "Provider declined",
              check.category != "Contradicted",check.category != "Ambiguous" else {
            for i in trace.indices { trace[i].outcome=first.checks?.first?.category ?? "noCheck" }
            result.passageTrace=trace
            return result
        }
        var verdict=try await resolve(first,candidates:pool,trace:&trace,contextStart:original.count,trials:trials)
        let comparison=verdict.checks?.first?.comparison
        if first.sources.isEmpty, verdict.polarity != nil {
            verdict.passageTrace=trace
            return verdict
        }
        // A reported comparison without a causal verdict still needs
        // the original review suggestions. Merge them only after voting.
        let reported=first.sources.isEmpty && comparison != nil
        if reported {
            result=verdict
            result.checks?[0].reviewSources=check.reviewSources
        }
        if first.sources.count==1,check.accepted,let cited=first.sources.first {
            if let evidence=verdict.sources.first, evidence.book==cited.book,
               evidence.page==cited.page,evidence.quote==cited.quote,
               evidence.answerSpan?.contains(first.answer)==true,
               verdict.polarity != nil || comparison != nil {
                // Preserve the accepted quote; highlight both premises when
                // the new verdict depends on a verified discourse link.
                if comparison != nil || trace.contains(where:{ $0.selectedLink != nil }) {
                    result=Finding(id:first.id,question:first.question,scope:first.scope,answer:first.answer,
                                   sources:[evidence],direct:first.direct,checks:first.checks)
                }
                result.polarity=verdict.polarity
                result.checks?[0].comparison=comparison
                result.checks?[0].audit=(check.audit ?? [])+(verdict.checks?.first?.audit ?? [])
                result.checks?[0].corroboratingSources=verdict.checks?.first?.corroboratingSources
            } else {
                result.checks?[0].category="Quoted passage"
                result.checks?[0].explanation="Quoted evidence only. No verified yes/no conclusion."
            }
        }
        if result.polarity==nil && !more.isEmpty {
            let screened=try await screen(first.question,more)
            let eligible=zip(more,screened).compactMap { $1.isEmpty ? $0 : nil }
            var review=check.reviewSources ?? []
            for entry in eligible where review.count<3 && !review.contains(entry) {
                review.append(entry)
            }
            if review.count==3 && eligible.contains(where:{ !review.contains($0) }) {
                let ranked=try await CrossEncoder.shared.rank(first.question,eligible)
                if let extra=ranked.first(where:{ !review.contains($0) }) { review.append(extra) }
            }
            if !review.isEmpty { result.checks?[0].reviewSources=review }
        }
        if let links=verdict.checks?.first?.comparisonLinks {
            result.checks?[0].comparisonLinks=links
        }
        if result.polarity==nil,result.checks?.first?.comparison==nil {
            result.checks?[0].reconstruction=verdict.checks?.first?.reconstruction
            result.checks?[0].studyScope=verdict.checks?.first?.studyScope
            result.checks?[0].cohort=verdict.checks?.first?.cohort
            result.checks?[0].statistics=verdict.checks?.first?.statistics
            let gaps=Set(trace.compactMap(\.contrastGap))
            if result.sources.isEmpty,!check.accepted,check.category=="Insufficient evidence",
               gaps.count==1,let code=gaps.first,let gap=ContrastGap(rawValue:code) {
                result.checks?[0].explanation=check.reason+" "+gap.explanation
            }
        }
        if result.polarity==nil {
            if comparison==nil || reported, let bound=verdict.checks?.first?.reviewSources {
                let old=result.checks?.first?.reviewSources ?? []
                result.checks?[0].reviewSources=bound+old.filter { !bound.contains($0) }
            }
            // Unverified contexts remain review-only. Preserve previous
            // suggestions and never use these as corroborating sources.
            if !additional.isEmpty {
                let reasons=try await screen(first.question,additional)
                var review=result.checks?.first?.reviewSources ?? []
                let previous=review.count
                for (source,reason) in zip(additional,reasons) where reason.isEmpty {
                    guard !review.contains(where:{ $0.book==source.book && $0.page==source.page &&
                            $0.quote.contains(source.quote) }) else { continue }
                    review.append(source)
                    if review.count==previous+3 { break }
                }
                if review.count>previous { result.checks?[0].reviewSources=review }
            }
            for i in trace.indices where trace[i].outcome=="selected" && result.checks?.first?.comparison==nil {
                trace[i].outcome="citationMismatch"
                trace[i].selectedLink=nil
            }
        }
        result.passageTrace=trace
        return result
    }

    static func resolve(_ first:Finding,candidates:[Evidence]) async throws -> Finding {
        var trace=candidates.map { PassageTrace(book:$0.book,page:$0.page) }
        var result=try await resolve(first,candidates:candidates,trace:&trace)
        result.passageTrace=trace
        return result
    }

    // The offline verifier accepts at most ten passages per request.
    private static func screen(_ question:String,_ candidates:[Evidence]) async throws -> [String] {
        var results=[String]()
        for start in stride(from:0,to:candidates.count,by:10) {
            let group=Array(candidates.dropFirst(start).prefix(10))
            let checks=try await CrossEncoder.verifier.preflight(question,group,strict27:true)
            guard checks.count==group.count else { throw LocalError("Incomplete evidence screening.") }
            results+=checks
        }
        return results
    }

    private static func trial(_ frame:TrialComparison,first:Finding,candidates:[Evidence],
                              trace:inout [PassageTrace],contextStart:Int,trials:TrialContext) async throws -> Finding {
        let q=first.question
        var check=EvidenceCheck(question:q,candidates:candidates.count,rank:nil,margin:nil,scores:nil,
                                agreement:false,accepted:false,category:"Insufficient evidence")
        var review=[Evidence]()
        var links=[TrialLink]()
        var spellingReview=[Evidence]()
        func abstain(_ reason:String) -> Finding {
            check.explanation=reason
            if !review.isEmpty || !spellingReview.isEmpty { check.reviewSources=review+spellingReview }
            if !links.isEmpty { check.comparisonLinks=links }
            return Finding(question:q,scope:first.scope,answer:Ollama.refusal,sources:[],checks:[check])
        }
        let screened=try await screen(q,candidates)
        let spelling=TrialComparison.screeningForm(q)
        let spellingFrame=TrialComparison(spelling)
        var usable=[Evidence:String]()
        var seen=Set<TrialComparison.Direction>()
        var best:Finding?,bestRank = -Double.infinity
        for (i,entry) in candidates.enumerated() {
            try Task.checkCancellation()
            let glossary=trials.glossaries[entry.book]
            let screenedOut = !screened[i].isEmpty
            if screenedOut {
                trace[i].preflightReason=screened[i]
                trace[i].outcome="preflight"
                // The original veto stays terminal for answers. Only offer
                // the exact sentence for inspection if the unchanged gate
                // also clears the full, case-preserving spelling variant.
                if ["Date, quantity or unit not confirmed","Named entity not confirmed"].contains(screened[i]),
                   let spellingFrame,spellingFrame.unambiguous,
                   spelling != q || TrialComparison.screeningForm(entry.quote) != entry.quote {
                    let tokenizer=NLTokenizer(unit:.sentence)
                    tokenizer.setLanguage(.english)
                    tokenizer.string=entry.quote
                    for span in tokenizer.tokens(for:entry.quote.startIndex..<entry.quote.endIndex) {
                        let raw=String(entry.quote[span]).trimmingCharacters(in:.whitespacesAndNewlines)
                        let normalized=TrialComparison.screeningForm(raw)
                        guard !nonAssertion(raw),raw.count<=800,!raw.contains(where:\.isNewline),
                              spellingFrame.mentionsAllRoles(normalized,ordinaryReview:false),
                              spellingFrame.missingRoles(in:normalized).isEmpty else { continue }
                        var original=entry
                        original.mark(raw,question:q)
                        guard original.literalRange != nil else { continue }
                        let input=Evidence(book:entry.book,page:entry.page,quote:normalized,scanned:entry.scanned)
                        let reasons=try await screen(spelling,[input])
                        trace[i].reviewScreen=reasons.first
                        if reasons==[""] {
                            trace[i].record("spellingReview")
                            if spellingReview.count<3 && !spellingReview.contains(where:{ $0.answerSpan==raw }) {
                                spellingReview.append(original)
                            }
                            break
                        }
                    }
                }
            }
            // A dose may appear in an arm definition rather than a result.
            // Only a complete binding and a separately screened literal
            // joint excerpt may put that combination into review.
            let missingName="Named entity not confirmed"
            let missingQuantity="Date, quantity or unit not confirmed"
            guard !screenedOut || (glossary != nil && [missingName,missingQuantity].contains(screened[i])) else { continue }
            if !screenedOut { trace[i].outcome="empty" }
            var observations=frame.observations(entry.quote,source:entry,glossary:glossary)
                .filter { (!screenedOut && i<candidates.count-trials.results.count) || !$0.definitions.isEmpty }
            if !screenedOut,i>=candidates.count-trials.results.count,
               let path=trials.cohorts.first(where:{ $0.result==entry }),let direction=path.direct {
                observations.append(.init(literal:entry.quote,direction:direction,paired:true,
                                          definitions:[path.assignment]))
            }
            trace[i].trialCandidates=observations.count
            trace[i].trialBindings=observations.filter { $0.direction != nil }.count
            if observations.isEmpty && !screenedOut {
                trace[i].record("attribution")
                let missing=frame.missingRoles(in:entry.quote)
                trace[i].attribution=missing.isEmpty ? ["unresolvedRelation":1] : missing
            }
            for observation in observations {
                var source=entry
                let literal=observation.literal
                source.mark(literal,question:q)
                guard source.literalRange != nil else { trace[i].record("anchor");continue }
                let definitions=observation.definitions
                let joint=(definitions.compactMap(\.answerSpan)+[literal]).joined(separator:"\n")
                if !definitions.isEmpty {
                    let fresh=definitions.filter { usable[$0]==nil }
                    for (definition,reason) in zip(fresh,try await screen(q,fresh)) {
                        usable[definition]=reason
                    }
                    let complete=observation.direction != nil
                    guard joint.count<=1800,(screened[i] != missingQuantity || complete),
                          definitions.allSatisfy({ $0.literalRange != nil &&
                              (usable[$0]=="" || usable[$0]==missingName || (complete && usable[$0]==missingQuantity)) }),
                          try await CrossEncoder.verifier.preflight(q,[
                            Evidence(book:entry.book,page:entry.page,quote:joint,scanned:false)
                          ],strict27:true)==[""] else {
                        trace[i].record("definitionScreen");continue
                    }
                    if links.count<3 && !links.contains(where:{ $0.result.book==entry.book && $0.result.answerSpan==literal }) {
                        links.append(TrialLink(result:source,definitions:definitions))
                    }
                    // A structurally opposite finding can require review
                    // even when it cannot independently authorize a verdict.
                    if let direction=observation.direction { seen.insert(direction) }
                    // A linked review suggestion cannot reopen a rejected
                    // source, even if the joint text passes screening.
                    guard !screenedOut,definitions.allSatisfy({ usable[$0]=="" }) else {
                        trace[i].record("linkedReview");continue
                    }
                }
                if definitions.isEmpty && i<candidates.count-trials.results.count && review.count<3 &&
                   !review.contains(where:{ $0.answerSpan==literal }) {
                    review.append(source)
                }
                guard let direction=observation.direction else {
                    trace[i].record("attribution")
                    if trace[i].attribution==nil { trace[i].attribution=[:] }
                    trace[i].attribution?["unresolvedContrast",default:0]+=1
                    continue
                }
                // Explicit conflicting results veto a conclusion even when
                // one of them is below threshold. Never vote by frequency.
                seen.insert(direction)
                guard i<contextStart || observation.paired else { trace[i].record("attribution");continue }
                let null=direction == .notSignificant
                let metric=frame.outcome, group=frame.intervention, other=frame.comparator
                let frequency=RouteComparison(frame)?.match(literal) != nil
                let relation=frequency ? (direction == .higher ? "more frequent" : "less frequent") :
                    (direction == .higher ? "higher" : "lower")
                let claim=null ? "there was a significant difference in \(metric) between \(group) and \(other)." :
                    "\(metric) was significantly \(relation) in \(group) than in \(other)."
                let resolved=null ? "\(metric) did not differ significantly in \(group) compared with \(other)." :
                    "\(metric) was significantly \(relation) in \(group) compared with \(other)."
                // Check the precise extracted relation and the unaltered
                // source independently. A score on resolved text alone
                // cannot authorize an observation, even with a named pair.
                guard EvidenceRelation.missing(q,answer:literal,passage:entry.quote)==nil,
                      try await EvidenceRelation.rejection(q,answer:resolved,passage:resolved)==nil else {
                    trace[i].record("relation");continue
                }
                let raw=literal.lowercased()
                let score=try await CrossEncoder.verifier.classify(claim,evidence:raw,scientific:true)
                let aligned=try await CrossEncoder.verifier.classify(claim,evidence:resolved,scientific:true)
                trace[i].scores += [score,aligned]
                guard decision(score,statement:raw) == !null,decision(aligned,statement:resolved) == !null else {
                    trace[i].record("threshold");continue
                }
                if !definitions.isEmpty {
                    // The binding is an extra requirement, not an alternative
                    // to either the raw or the resolved evidence gate.
                    let jointScore=try await CrossEncoder.verifier.classify(claim,evidence:joint.lowercased(),scientific:true)
                    trace[i].scores.append(jointScore)
                    guard decision(jointScore,statement:joint.lowercased()) == !null else {
                        trace[i].record("threshold");continue
                    }
                }
                trace[i].record("supported")
                let matches=first.sources.first.map { $0.book==entry.book && $0.page==entry.page &&
                    $0.quote==entry.quote && literal.contains(first.answer) } ?? false
                let rank=(null ? score.contradiction : score.entailment)+(matches ? 2 : 0)
                guard rank>bestRank else { continue }
                bestRank=rank
                // Group differences do not imply causation. A separate
                // yes/no verdict requires a direct causal assertion.
                var polarity:Bool?
                if !null, (frame.requested==nil || frame.requested==direction),
                   raw.hasPrefix(group+" significantly ") || raw.hasPrefix("the "+group+" significantly "),
                   raw.contains(#/\bsignificantly (?:increased|decreased|reduced)\b/#),
                   try await EvidenceRelation.rejection(q,answer:raw,passage:raw)==nil {
                    let verb=frame.requested==nil ? "affected" : direction == .higher ? "increased" : "decreased"
                    let effect=try await CrossEncoder.verifier.classify(
                        "\(group) \(verb) \(metric) compared with \(other).",evidence:raw,scientific:true)
                    trace[i].scores.append(effect)
                    if decision(effect,statement:raw)==true { polarity=true }
                }
                let accepted=EvidenceCheck(question:q,candidates:candidates.count,rank:i+1,margin:nil,scores:score,
                    agreement:false,accepted:true,explanation:"Observed comparison, not proof of causation.",
                    audit:["Comparison tested: "+claim],category:"Reported outcome",origin:source.origin,
                    comparison:frame.report(direction),
                    comparisonLinks:definitions.isEmpty ? nil : [TrialLink(result:source,definitions:definitions)])
                best=Finding(question:q,scope:first.scope,answer:literal,sources:[source],
                             direct:true,checks:[accepted],polarity:polarity)
            }
        }
        if trials.opposingOnsets.count>=2 {
            for i in candidates.indices where trials.opposingOnsets.contains(where:{
                $0.book==candidates[i].book && $0.page==candidates[i].page &&
                $0.origin?.digest==candidates[i].origin?.digest && candidates[i].quote.contains($0.quote)
            }) {
                trace[i].outcome="conflict"
                trace[i].contrastGap=ContrastGap.conflictingOnsets.rawValue
            }
            return abstain(ContrastGap.conflictingOnsets.explanation)
        }
        if seen.count>1 {
            for i in trace.indices where trace[i].outcome=="supported" { trace[i].outcome="conflict" }
            return abstain("Reported comparisons disagree.")
        }
        if var best,let rank=best.checks?.first?.rank {
            trace[rank-1].outcome="selected"
            if !review.isEmpty || !spellingReview.isEmpty { best.checks?[0].reviewSources=review+spellingReview }
            return best
        }
        // Do not add reconstructed fragments to the voting pool. Each
        // contributing passage must already have cleared original preflight.
        let eligible=zip(candidates.dropLast(trials.results.count),screened).compactMap { $1.isEmpty ? $0 : nil }
        check.reconstruction=try TrialReconstruction.build(frame,question:q,from:eligible)
        // A scope record never enters the inference pool. Require one
        // document, all source checks and a fresh combined preflight.
        if trials.studyReviews.count==1,let record=trials.studyReviews.first {
            let sources=record.anchors.map(\.source)
            let joint=sources.compactMap(\.answerSpan).joined(separator:"\n")
            if let head=sources.first,joint.count<=1800,
               sources.allSatisfy({ $0.literalRange != nil && $0.book==head.book &&
                   $0.origin?.digest==head.origin?.digest && TrialGlossary.allowed($0) }) {
                let reasons=try await screen(q,sources)
                if reasons.allSatisfy({ ["","Named entity not confirmed","Date, quantity or unit not confirmed"].contains($0) }),
                   try await screen(q,[Evidence(book:head.book,page:head.page,quote:joint,scanned:false)])==[""] {
                    check.studyScope=record
                }
            }
        }
        if !TrialMeasurement.unsafeScale(q) {
            check.statistics=try await statistics(frame,question:q,eligible:eligible,trials:trials)
        }
        for path in trials.cohorts {
            try Task.checkCancellation()
            let sources=path.sources
            let joint=sources.compactMap(\.answerSpan).joined(separator:"\n")
            guard joint.count<=1800,sources.allSatisfy({ $0.literalRange != nil }) else { continue }
            // Individual name/quantity gaps can only yield review material.
            // No other veto can be repaired by combining the passages.
            let reasons=try await screen(q,sources)
            let veto=reasons.first { !["","Named entity not confirmed","Date, quantity or unit not confirmed"].contains($0) }
            let combined:String
            if let veto { combined=veto }
            else {
                let input=Evidence(book:path.result.book,page:path.result.page,quote:joint,scanned:false)
                combined=try await screen(q,[input]).first ?? "No preflight result"
            }
            if [.entityContext,.scopedContrast,.treatmentContext,.componentTests,.rankedOutcome].contains(path.record.kind) {
                for i in candidates.indices {
                    let source=candidates[i]
                    guard source.book==path.result.book,source.origin?.digest==path.result.origin?.digest,
                          source.page==path.result.page,let start=source.offset,let result=path.result.offset,
                          result>=start,result+path.result.quote.utf16.count<=start+source.quote.utf16.count,
                          source.quote.contains(path.result.quote) else { continue }
                    trace[i].entityScreen=combined.isEmpty ? "review only" : combined
                }
            }
            guard combined.isEmpty else { continue }
            check.cohort=path.record
            break
        }
        if check.cohort==nil,check.statistics==nil,check.reconstruction==nil,links.isEmpty {
            for i in candidates.indices where screened[i]=="Named entity not confirmed" {
                try Task.checkCancellation()
                trace[i].contrastGap=ContrastGap.identify(frame,in:candidates[i])?.rawValue
            }
        }
        return abstain("The evidence does not verify a result for both groups and the requested outcome.")
    }

    private static func statistics(_ frame:TrialComparison,question:String,eligible:[Evidence],
                                   trials:TrialContext) async throws -> TrialReconstruction? {
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        var visited=Set<String>(),best:TrialReconstruction?
        for book in Set(eligible.map(\.book)) {
            guard let matcher=try TrialStatistics(frame,glossary:trials.glossaries[book]) else { continue }
            for source in eligible where source.book==book && TrialGlossary.allowed(source) {
                try Task.checkCancellation()
                let text=source.quote
                tokenizer.string=text
                for span in tokenizer.tokens(for:text.startIndex..<text.endIndex) {
                    let literal=text[span].trimmingCharacters(in:.whitespacesAndNewlines)
                    guard literal.contains(where:\.isNumber),
                          let record=matcher.attribute(literal,source:source,question:question),
                          visited.insert(book.uuidString+literal).inserted else { continue }
                    let anchors=record.anchors.map(\.source)
                    let joint=anchors.compactMap(\.answerSpan).joined(separator:"\n")
                    guard joint.count<=1800,
                          try await screen(question,anchors).allSatisfy({ $0.isEmpty }),
                          try await screen(question,[Evidence(book:book,page:source.page,quote:joint,scanned:false)])==[""] else { continue }
                    // Conflicting estimates for the same question need adjudication.
                    if let previous=best {
                        guard previous.fields==record.fields,previous.anchors.first?.source.book==book else { return nil }
                    } else { best=record }
                }
            }
        }
        return best
    }

    private static func resolve(_ first:Finding,candidates:[Evidence],trace:inout [PassageTrace],
                                contextStart:Int = .max,trials:TrialContext=TrialContext()) async throws -> Finding {
        let category=first.checks?.first?.category
        // A failed span proposal is not a veto on independently screened
        // full statements. Never reopen ambiguity, conflict or provider decline.
        guard first.sources.count<=1, !["Provider declined","Contradicted","Ambiguous"].contains(category ?? ""),
              first.sources.count==1 || Ollama.canSupplement(first) || category=="Insufficient evidence" else {
            for i in trace.indices { trace[i].outcome="readerGate" }
            return first
        }
        let q=first.question
        func refusal(_ reason:String) -> Finding {
            let check=EvidenceCheck(question:q,candidates:candidates.count,rank:nil,margin:nil,scores:nil,
                agreement:false,accepted:false,explanation:reason,category:"Insufficient evidence")
            return Finding(question:q,scope:first.scope,answer:Ollama.refusal,sources:[],checks:[check])
        }
        if let comparison=TrialComparison(q) {
            return try await trial(comparison,first:first,candidates:candidates,trace:&trace,contextStart:contextStart,trials:trials)
        }
        let joint=JointAvailability(q)
        let measurement=Measurement(q)
        let action=Action(q)
        let structured=joint?.claim ?? measurement?.claim ?? action?.claim
        var direct=DirectPredicate(q)
        let existing=structured ?? direct?.claim ?? statement(q)
        if existing==nil { direct=DirectPredicate(grammar:q) }
        guard let claim=existing ?? direct?.claim, !candidates.isEmpty else {
            for i in trace.indices { trace[i].outcome="question" }
            return refusal("No unambiguous yes/no statement could be verified.")
        }
        let screened=try await screen(q,candidates)
        var supported:Finding?
        var selectedLink:Bridge?
        var verified=[(source:Evidence,strength:Double)]()
        var disputed=Set<Bool>()
        var best = -Double.infinity
        for (i,entry) in candidates.enumerated() {
            guard screened[i].isEmpty else { trace[i].outcome="preflight"; continue }
            try Task.checkCancellation()
            let passage=String(entry.quote.prefix(1800))
            trace[i].outcome="empty"
            for window in windows(passage,question:q,frame:direct) {
                // Extra windows can supply a linked proof only. They must
                // pass both the resolved-statement and original-pair gates.
                if i>=contextStart && window.bridge==nil {
                    trace[i].record("attribution")
                    if trace[i].attribution==nil { trace[i].attribution=[:] }
                    trace[i].attribution?["unboundContext",default:0]+=1
                    continue
                }
                // Expand only unambiguous auxiliary contractions. Citation
                // offsets always refer to the untouched source window.
                let expanded=window.statement
                    .replacing(#/\bcan[’']t\b/#,with:"cannot")
                    .replacing(#/\b(is|are|was|were|do|does|did|has|have|had)n[’']t\b/#) { $0.1+" not" }
                let sentence=direct?.normalized(expanded) ?? expanded
                let polarity:Bool?, failure:String?
                if nonAssertion(sentence) {
                    polarity=nil
                    failure="nonAssertion"
                } else if sentence.lowercased().contains(#/\b(?:no evidence|insufficient evidence|lack of evidence|not necessarily|not always|not known|not clear|not enough|not sure|cannot (?:tell|determine|establish|conclude|confirm)|do not know|did not (?:show|find|demonstrate) that|no significant (?:effect|difference))\b/#) {
                    polarity=nil
                    failure="uncertainDenial"
                } else if let joint {
                    polarity=joint.align(sentence)
                    failure=polarity==nil ? "sharedOwnership" : nil
                } else if let measurement {
                    polarity=measurement.align(sentence)
                    failure=polarity==nil ? "measurementIdentity" : nil
                } else if let action {
                    polarity=action.align(sentence)
                    failure=polarity==nil ? "argumentBinding" : nil
                } else if let direct {
                    polarity=direct.align(sentence)
                    failure=polarity==nil ? "predicateScope" : nil
                } else {
                    polarity=nil
                    failure=attributionFailure(q,to:sentence)
                }
                if let reason=failure {
                    trace[i].record("attribution")
                    if trace[i].attribution==nil { trace[i].attribution=[:] }
                    trace[i].attribution?[reason,default:0]+=1
                    continue
                }
                let relation=Comparison(q).map { "\($0.subject) performs \($0.direction) than \($0.target)" } ?? q
                guard try await EvidenceRelation.rejection(relation,answer:sentence,passage:sentence)==nil else {
                    trace[i].record("relation"); continue
                }
                var source=entry
                source.mark(window.literal,question:q)
                guard source.literalRange != nil else { trace[i].record("anchor"); continue }
                let evidence=expanded.lowercased().replacingOccurrences(of:"manual evaluation",with:"human evaluation")
                var score=try await CrossEncoder.verifier.classify(claim,evidence:evidence,scientific:true)
                trace[i].scores.append(score)
                var audit=["Verified claim: "+claim]
                if let bridge=window.bridge {
                    // Never infer solely from a rewritten statement. Check
                    // the intact source independently, with the same gates.
                    let original=window.literal.lowercased()
                    let raw=try await CrossEncoder.verifier.classify(claim,evidence:original,scientific:true)
                    let agreed=polarity != nil && decision(raw,statement:original)==polarity &&
                        decision(score,statement:evidence)==polarity
                    if trace[i].links==nil { trace[i].links=[] }
                    trace[i].links?.append(LinkTest(kind:bridge,statementScore:score,passageScore:raw,agreed:agreed))
                    guard agreed else {
                        // A resolved counterclaim can demand review, never a
                        // verdict, if the original pair fails its own gate.
                        if let polarity, decision(score,statement:evidence)==polarity {
                            disputed.insert(!polarity)
                        }
                        trace[i].record("threshold")
                        continue
                    }
                    audit.append("Discourse link: "+bridge.rawValue)
                    score=raw
                }
                guard let yes=decision(score,statement:evidence), polarity==nil || polarity==yes else {
                    trace[i].record("threshold"); continue
                }
                trace[i].record("supported")
                if let supported, supported.polarity != yes {
                    for k in trace.indices {
                        if trace[k].outcome=="notExamined" { trace[k].outcome="stoppedAtConflict" }
                        if trace[k].outcome=="supported" { trace[k].outcome="conflict" }
                    }
                    return refusal("Sources disagree on the answer.")
                }
                let strength=(yes ? score.entailment : score.contradiction)-score.neutral
                verified.append((source,strength))
                let same=first.sources.first.map { $0.book==source.book && $0.page==source.page &&
                    $0.quote==source.quote && window.literal.contains(first.answer) } ?? false
                let rank=strength+(same ? 2 : 0)-(window.bridge==nil ? 0 : 1)
                guard rank>best else { continue }
                best=rank
                selectedLink=window.bridge
                let check=EvidenceCheck(question:q,candidates:candidates.count,rank:i+1,margin:nil,scores:score,
                    agreement:false,accepted:true,explanation:window.bridge != nil ? "Verified against both cited sentences." :
                        window.linked ? "Subject identified in the preceding sentence." : "Direct statement about the requested subject.",
                    audit:audit,category:"Source detail",origin:source.origin)
                supported=Finding(question:q,scope:first.scope,answer:window.literal,sources:[source],direct:true,
                                  checks:[check],polarity:yes)
            }
        }
        if let polarity=supported?.polarity, disputed.contains(polarity) {
            for k in trace.indices where trace[k].outcome=="supported" { trace[k].outcome="conflict" }
            return refusal("An unresolved counterclaim requires review.")
        }
        if let rank=supported?.checks?.first?.rank, let primary=supported?.sources.first {
            trace[rank-1].outcome="selected"
            trace[rank-1].selectedLink=selectedLink
            // Only independently verified windows are eligible. Never use
            // review suggestions, the same page, another edition or a reprint
            // of the same sentence as a second supporting citation.
            var pages:Set<Int>=[primary.page]
            var spans=Set([primary.answerSpan?.lowercased() ?? ""])
            var others=[Evidence]()
            for (source,_) in verified.sorted(by:{ $0.strength>$1.strength }) {
                guard source.book==primary.book,source.origin?.digest==primary.origin?.digest,
                      !pages.contains(source.page),let span=source.answerSpan,
                      spans.insert(span.lowercased()).inserted else { continue }
                pages.insert(source.page)
                others.append(source)
                if others.count==2 { break }
            }
            if !others.isEmpty { supported?.checks?[0].corroboratingSources=others }
        }
        return supported ?? refusal("No cited statement establishes the answer for this subject.")
    }
}

enum EvidenceRelation {
    static func rejection(_ question:String,answer:String,passage:String) async throws -> String? {
        if let reason=missing(question,answer:answer,passage:passage) { return reason }
        if let claim=ScientificClaim(question) {
            return try await claim.rejection(answer:answer,passage:passage)
        }
        return try await PolarPremise.rejection(question,answer:answer,passage:passage)
    }
    static func missing(_ query:String, answer:String, passage:String) -> String? {
        guard !answer.isEmpty else { return nil }
        let q=query.lowercased()
        let text=passage.lowercased()
        let span=answer.lowercased()
        if span.contains(#/\b(?:inlineform|displayform|formularef|equationref)\d+\b/#) {
            return "The source contains an unresolved formula, not its mathematical content."
        }
        guard var range=text.range(of:span) else { return "No literal supporting statement" }
        let entity=CountEntity(q)
        if entity != nil, span.wholeMatch(of:#/\d+(?:,\d{3})*/#) != nil {
            guard let token=CountEntity.occurrences(span,in:text).first else { return "No standalone count in the source." }
            range=token.startIndex..<token.endIndex
        }
        let left=text[..<range.lowerBound].suffix(240)
        let right=text[range.upperBound...].prefix(240)
        let before=left.matches(of:#/[.!?]\s+/#).last?.range.upperBound ?? left.startIndex
        let after=right.firstMatch(of:#/[.!?](?:\s+|$)/#)?.range.lowerBound ?? right.endIndex
        let claim=String(left[before...])+span+String(right[..<after])
        if let reason=AnswerRole(q)?.mismatch(span,claim:claim) { return reason }
        if let entity, let value=span.firstMatch(of:#/\b\d+(?:,\d{3})*(?:\.\d+)?/#),
           !entity.matches(String(value.output),in:claim) {
            return "The cited number does not identify the requested count (\(entity.name))."
        }

        // Describing a task or framework does not identify its conventions.
        // Require an explicit designation, e.g. a named scheme or a tag set.
        if q.contains(#/\b(?:which|what)\b/#),
           let role=q.firstMatch(of:#/\b(scheme|schema|taxonomy|tagset|notation|encoding)\b/#) {
            let task=span.contains(#/\b(?:as |sequence )(?:label(?:l)?ing|tagging|classification)\b/#)
            let designation=claim.contains(role.1) || claim.contains(#/\b(?:labels|categories|classes|tags|encoded|denoted|called|named)\b/#)
            if task || (!designation && !answer.contains(#/\b[A-Z][A-Z0-9-]+\b/#)) {
                return "The passage describes the task but does not identify the requested convention."
            }
        }
        // A qualitative assessment or a range of task conditions cannot stand
        // in for a measured value or a comparison along a different axis.
        let magnitude=q.contains(#/\b(?:how (?:many|much|large|big|long|fast)|amount of|number of)\b/#)
        let measured=q.contains(#/\b(?:accuracy|performance|precision|recall|latency|error rate|f1(?:[ -]score)?)\b/#)
            && q.contains(#/\b(?:what|how much)\b/#)
            && !q.contains(#/\b(?:metr\w*|measur\w*|definition|method|type|model|system|technique|dataset)\b/#)
        if magnitude || measured {
            let numeric=span.contains(#/\b(?:\d+(?:[.,]\d+)*|zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|hundred|thousand|million|billion)\b/#)
            let ambiguous=span.contains(#/\b(?:or|and) (?:very )?(?:few|many|several|more|less)\b/#)
            if !numeric || ambiguous { return "The quotation does not give a specific quantity for the requested measure." }
        }
        if q.contains(#/\b(?:speed[ -]?up|faster|slower|runtime|latency|execution time)\b/#),
           !claim.contains(#/\b(?:speed\w*|fast\w*|slow\w*|runtimes?|latency|tim(?:e|es|ing)|throughput|milliseconds?|seconds?|minutes?|hours?|ms)\b/#) {
            return "The comparison does not report a time or speed measurement."
        }
        if q.contains(#/\b(?:model|network|architecture|system)s?\b/#),
           q.contains(#/\b(?:smaller|larger|bigger|heavier|lighter)\b/#),
           !claim.contains(#/\b(?:parameters?|weights?|memory|footprint|model size|[mg]b|(?:larger|bigger|smaller|lighter|heavier|compact) (?:model|network|architecture|system)s?)\b/#),
           !claim.contains(#/\b(?:model|network|architecture|system) (?:is|was) (?:\w+ ){0,2}(?:smaller|larger|bigger|heavier|lighter)\b/#) {
            return "The evidence does not compare the size of the models."
        }
        if q.contains(#/\b(?:generaliz\w*|generalis\w*|applicab\w*|transfer\w*|applied|extended|extrapolat\w*)\b/#),
           q.contains(#/\b(?:other|new|beyond|unseen|different|additional|another|elsewhere)\b/#),
           !(claim.contains(#/\b(?:generaliz\w*|generalis\w*|appl\w*|transfer\w*|extend\w*|extrapolat\w*|tested|evaluated)\b/#)
             && claim.contains(#/\b(?:beyond|elsewhere|(?:other|new|unseen|different|additional|another|across)(?: [\w-]+){0,3} (?:domains?|settings?|contexts?|populations?|groups?|fields?|tasks?|problems?|languages?|pairs?|datasets?|corpora|applications?|environments?|regions?|conditions?|samples?|cases?))\b/#)) {
            return "The source does not establish transfer to the requested setting."
        }
        if q.contains(#/\b(?:compare[ds]? (?:with|to|against)|relative to|better than|worse than|outperform\w*|versus)\b/#),
           !claim.contains(#/\b(?:compar\w*|relative to|than|outperform\w*|versus|vs|exceed\w*|improv\w*|surpass\w*|respectively|whereas|while|difference|gain\w*|tie[ds]?|similar|higher|lower)\b/#),
           TrialComparison(q)?.bind(answer) != .notSignificant {
            return "An isolated result does not establish a comparison."
        }
        if q.contains("language"), q.contains(#/\b(?:publish\w*|writ(?:e|ten)|printed|translated)\b/#),
           !claim.contains(#/\b(?:publish\w*|writ(?:e|ten)|printed|translated|authored|appeared|language of)\b/#) {
            return "The cited language is not linked to the requested publication or text."
        }
        // A parenthetical synonym defines a term; it doesn't enumerate the
        // items that the authors investigated.
        if q.contains(#/\b(?:considered|examined|included|selected|investigated|evaluated|analyzed|analysed)\b/#),
           let alias=right.firstMatch(of:#/^\s*\(([\w -]+)\)/#), q.contains(alias.1),
           !claim.contains(#/\b(?:consider(?:ed|s)?|examined?|included?|select(?:ed|s)?|investigated?|evaluated?|analy[sz]ed?|such as|namely)\b/#) {
            return "A definition does not specify the items investigated."
        }
        return nil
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
        if draft.checks?.first?.category=="Provider declined" { return draft }
        let proposal = draft.direct == true ? draft.answer : ""
        let (decision, scores) = try await CrossEncoder.verifier.verify(question, candidates: candidates,
                                                                      proposal: proposal, strict27: strict27)
        guard candidates.prefix(10).indices.contains(decision.index) else { throw LocalError("Invalid verification source.") }
        var source = candidates[decision.index]
        if source.origin != nil && !decision.answer.isEmpty { source.mark(decision.answer, question:question) }
        let ambiguousAnchor = Self.strict28 && source.origin != nil && !decision.answer.isEmpty && source.literalRange == nil
        let unsupported = Self.strict30 ? try await EvidenceRelation.rejection(question,answer:decision.answer,passage:source.quote) : nil
        let accepted = unsupported == nil && !ambiguousAnchor && !decision.answer.isEmpty && decision.answer == decision.span &&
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
        var reason = unsupported ?? (ambiguousAnchor ? "Answer repeated without a unique source location" : decision.reason)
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
        if strict27 && !accepted && (unsupported != nil || ["Contradicted", "Ambiguous"].contains(decision.category)) {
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
                               reviewSources: review,
                               canExpand: !accepted && unsupported == nil && !ambiguousAnchor &&
                                   ["Insufficient","Insufficient evidence"].contains(decision.category))]
        return result
    }
}
