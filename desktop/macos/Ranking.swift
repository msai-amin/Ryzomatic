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

// Research questions often name a role ("baseline", "source") instead of
// the method, corpus or measurement in the answer. Search for the statements
// that fill that role, without replacing the primary retrieval or its checks.
enum ResearchFacet {
    case polar

    static func retrieval(_ question:String) -> ResearchFacet? {
        isPolar(question) ? .polar : ResearchFacet(question)
    }
    case explanation, representation, results, attribution

    var additionalSearch:Bool {
        self == .explanation || self == .representation || self == .results || self == .attribution
    }
    case dimensions, featureImportance, modelVariant
    case inputLanguage, agreement, textDomain, service, workflow, languageModel
    case comparison, architecture, classification, metric, provenance, availability, quantity, dataset, languages

    static func isPolar(_ question:String) -> Bool {
        question.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
            .contains(#/^(?:do|does|did|am|are|is|was|were|can|could|may|might|has|have|had|shall|should|will|would|must)\b/#)
    }
    init?(_ question:String) {
        // A topic match cannot establish whether an action took place.
        // Keep yes/no questions on the primary, premise-checked route.
        guard !Self.isPolar(question) else { return nil }
        let q=question.lowercased()
        if q.contains("dimension") && q.contains(#/\b(?:embeddings?|vectors?)\b/#) {
            self = .dimensions
        } else if q.contains("feature") && q.contains(#/\b(?:predictive|important|importance|contribut\w*)\b/#) {
            self = .featureImportance
        } else if q.contains("language model") {
            self = .languageModel
        } else if q.contains("language") && q.contains(#/\b(?:inputs?|datasets?)\b/#) {
            self = .inputLanguage
        } else if q.contains("agreement") && q.contains(#/\b(?:measure|metric|coefficient|statistic)\b/#) {
            self = .agreement
        } else if q.contains("domain") && q.contains("text") {
            self = .textDomain
        } else if q.contains("services") {
            self = .service
        } else if q.contains("component") && q.contains("how") && q.contains("work") {
            self = .workflow
        } else if q.contains(#/\b(?:how big|how large|size of)\b/#) && q.contains("corpus") {
            self = .quantity
        } else if q.contains(#/\b(?:baseline\w*|state[ -]of[ -]the[ -]art|rival\w*|compet\w*|rule[ -]based)\b/#) {
            self = .comparison
        } else if q.contains("model") && q.contains(#/\b(?:test|evaluate|tested|evaluated)\b/#) && !q.contains("dataset") {
            self = .modelVariant
        } else if q.contains(#/\b(?:classifier\w*|classification algorithm\w*)\b/#) {
            self = .classification
        } else if q.contains(#/\b(?:architecture\w*|decoder\w*|encoder\w*)\b/#) {
            self = .architecture
        } else if q.contains(#/\b(?:metric\w*|evaluation measures?)\b/#) {
            self = .metric
        } else if q.contains(#/\b(?:download\w*|access\w*|availab\w*|obtain)\b/#) {
            self = .availability
        } else if q.contains(#/\b(?:sources?|collected|come from|origin\w*)\b/#) {
            self = .provenance
        } else if q.contains(#/\b(?:how (?:big|large|much|many)|size|number of)\b/#) {
            self = .quantity
        } else if q.contains(#/\blanguages?\b/#) && !q.contains("language model") {
            self = .languages
        } else if q.contains(#/\b(?:datasets?|data sets?|corpus|corpora|training data|test data)\b/#) {
            self = .dataset
        } else if q.contains(#/\b(?:why|reason|reasons|explanation)\b/#) {
            self = .explanation
        } else if q.contains(#/\b(?:features?|bilingual models?|representations?)\b/#) {
            self = .representation
        } else if q.contains(#/\b(?:performance|performer|worst|best performing)\b/#) {
            self = .results
        } else if q.contains(#/\b(?:sourced|publishers?|organisations?|organizations?)\b/#) {
            self = .attribution
        } else { return nil }
    }

    func weight(_ text:String) -> Int {
        switch self {
        case .polar: return 0 // Ranked by joint subject and predicate coverage below.
        case .explanation:
            if text.contains(#/\b(?:hence|owing to|because|attribut\w* to|due to|explain\w*|caused by|reason)\b/#) { return 4 }
        case .representation:
            if text.contains(#/\b(?:n-?grams?|unigrams?|bigrams?|trigrams?|bilingual|feature extraction|features? (?:include|consist|are))\b/#) { return 5 }
            if text.contains(#/\b(?:tokeniz\w*|features?|representations?)\b/#) { return 2 }
        case .results:
            if text.contains(#/\b(?:worst|lowest|underperform\w*|performances?|ranked|outperform\w*)\b/#) { return 5 }
            if text.contains(#/\b(?:results?|classification with|accuracy|precision|f1)\b/#) { return 2 }
        case .attribution:
            if text.contains(#/\b(?:headlines?|newspapers?|news (?:sources?|outlets?|agencies)|sourced from|published by)\b/#) { return 4 }
        case .dimensions:
            if text.contains(#/\b(?:embeddings?|vectors?)\b/#) && text.contains(#/\b(?:\d+[ -](?:d|dim\w*)|dimension\w*[^.]{0,36}\d+)\b/#) { return 5 }
        case .featureImportance:
            if text.contains("feature") && text.contains(#/\b(?:gains?|importance|contribut\w*|predictive|ablation)\b/#) { return 5 }
        case .modelVariant:
            if text.contains(#/\b(?:evaluat\w*|test\w*)\b[^.]{0,100}\bmodel\b/#) { return 5 }
        case .languageModel:
            if text.contains("language model") && text.contains("we use") { return 4 }
        case .workflow:
            if text.contains("component") && text.contains(#/\b(?:produces?|generates?|converts?)\b/#) { return 4 }
        case .agreement:
            if text.contains("agreement") && text.contains(#/\b(?:kappa|alpha|reliability|coefficient)\b/#) { return 5 }
        case .textDomain:
            if text.contains(#/\b(?:retriev\w*|collect\w*|extract\w*|download\w*)\b[^.]{0,100}\b(?:articles|reports|documents)\b/#) { return 4 }
        case .service:
            if text.contains("services") && text.contains("data from") { return 4 }
        case .inputLanguage:
            if text.contains(#/\b(?:restricted|limited|filtered) (?:the |our )?(?:data|dataset|corpus) to\b/#) { return 6 }
            if text.contains(#/\bwe (?:analy[sz]e|study|examine)\b[^.]{0,140}\b(?:magazine|newspaper|journal|publication)\b/#) { return 5 }
            return ResearchFacet.languages.weight(text)
        case .comparison:
            if text.contains(#/\b(?:re[- ]?implement\w*|compar\w* (?:with|against|to)|as (?:a|our|the) baseline|baseline (?:system|method|model)|one of (?:our|the) comparisons)\b/#) { return 4 }
            if text.contains(#/\b(?:baseline\w*|compet\w*|rival\w*|previous work|prior work|state[ -]of[ -]the[ -]art|outperform\w*)\b/#) { return 2 }
        case .architecture:
            if text.contains(#/\b(?:decoder|encoder|architecture|network|layer|model) (?:is|uses?|consists|contains|comprises|was|employs)\b/#) { return 4 }
            if text.contains(#/\b(?:encoder|decoder|architecture|hidden layers?|neural network)\b/#) { return 2 }
        case .classification:
            if text.contains(#/\bclassifiers?\b/#) {
                return text.contains(#/\b(?:us(?:e|ed|ing)|train\w*|employ\w*|implement\w*|based on|features?|kernel)\b/#) ? 4 : 2
            }
        case .metric:
            if text.contains(#/\b(?:metrics?|measur\w*|precision|recall|accuracy|f1|auc|error rate|bleu|rouge)\b/#) {
                return text.contains(#/\b(?:evaluat\w*|in terms of|measured|report\w*|score\w*)\b/#) ? 4 : 2
            }
        case .provenance:
            if text.contains(#/\b(?:collect\w*|gather\w*|obtain\w*|extract\w*|drawn|crawl\w*|sampl\w*|retriev\w*)\b.{0,65}\b(?:from|via|through|using|on)\b/#) { return 4 }
            if text.contains(#/\b(?:data source|data collection|sourced|derived from|originat\w*)\b/#) { return 2 }
        case .availability:
            if text.contains(#/\b(?:available|access\w*|download\w*|releas\w*|repository|shared|publicly)\b/#) {
                return text.contains(#/\b(?:data\w*|corpus|code|online|https?)\b/#) ? 4 : 2
            }
        case .quantity:
            if text.contains(#/\b\d[\d,.]*\s+(?:[a-z-]+\s+){0,2}(?:samples?|documents?|texts?|instances?|examples?|tokens?|sentences?|words?|pairs?|images?|participants?|records?|observations?|dialog\w*|articles?|entries|users?|cases?|subjects?|tuples?|tweets?|posts?|captions?|questions?|events?|files?)\b/#) {
                return text.contains(#/\d,\d{3}|\b(?:million|thousand|billion)\b/#) ? 5 : 3
            }
        case .dataset:
            if text.contains(#/\bdatabase\b/#) && text.contains(#/\b(?:our (?:analysis|analyses|study)|we used|we included)\b/#) { return 5 }
            if text.contains(#/\b(?:datasets?|data sets?|corpus|corpora|training data|test data|benchmarks?)\b/#) {
                return text.contains(#/\b(?:use[ds]?|using|train\w*|evaluat\w*|conduct\w*|experiment\w*|tested|employ\w*)\b/#) ? 4 : 2
            }
        case .languages:
            if text.contains(#/\b(?:languages?|multilingual|bilingual|dialects?|translated|linguistic)\b/#) {
                return text.contains(#/\b(?:train\w*|test\w*|evaluat\w*|cover\w*|consist\w*|includ\w*|corpus|corpora|dataset\w*)\b/#) ? 4 : 2
            }
        }
        return 0
    }

    func supplements(_ question:String, primary:[Evidence], rows:[(UUID,[Passage])], pages:Range<Int>? = nil) throws -> [Evidence] {
        let query=Finding.keywords(question)
        let polarTerms=self == .polar ? PolarEvidence.terms(question) : []
        let entity=CountEntity(question)
        let embeddingCorpus=self == .dataset && !query.isDisjoint(with:["embedding","embeddings"])
        let focus=query.subtracting(["model","models","use","used","dataset","data","system","their","they","what"])
        var seen=Set(primary.map(\.quote))
        var ranked:[(Int,Evidence)]=[]
        for (book,passages) in rows {
            for row in passages {
                try Task.checkCancellation()
                guard pages?.contains(row.page) ?? true, row.origin?.section != "References",
                      !row.text.isEmpty, !seen.contains(row.text),
                      !primary.contains(where: { $0.book==book && $0.page==row.page && $0.quote.contains(row.text) })
                else { continue }
                let lower=row.text.lowercased()
                if self == .polar {
                    let terms=PolarEvidence.terms(lower)
                    let common=polarTerms.intersection(terms)
                    guard !common.isEmpty else { continue }
                    let local=lower.split(separator:#/[.!?;]\s+/#).map {
                        common.intersection(PolarEvidence.terms(String($0))).count
                    }.max() ?? 0
                    let direct=lower.contains(#/\b(?:we|our|conducted|performed|annotated|evaluated|not|never|without)\b/#)
                    let score=local*5+common.count*2+(direct ? 2 : 0)
                    ranked.append((score,Evidence(book:book,page:row.page,quote:row.text,scanned:row.scanned,offset:row.start,origin:row.origin)))
                    seen.insert(row.text)
                    continue
                }
                var strength=embeddingCorpus && lower.contains(#/\bembeddings?\b[^.;]{0,140}\bfrequenc(?:y|ies) in\b/#)
                    ? 6 : weight(lower)
                if let entity, lower.matches(of:#/\b\d+(?:,\d{3})*\b/#).contains(where:{entity.supports($0.output,in:lower)}) {
                    strength=max(6,strength)
                }
                guard strength>0 else { continue }
                let matches=focus.intersection(Finding.keywords(row.text)).count
                let score=strength*2+min(3,matches)
                let evidence=Evidence(book:book,page:row.page,quote:row.text,scanned:row.scanned,offset:row.start,origin:row.origin)
                ranked.append((score,evidence))
                seen.insert(row.text)
            }
        }
        return ranked.sorted { $0.0 > $1.0 }.prefix(7).map(\.1)
    }
}

extension Ollama {
    func ranked(_ query: String, engine: Research, ids: Set<UUID>, pages: Range<Int>? = nil) async throws -> [Evidence] {
        var candidates = try await engine.expanded(query, within: ids, pages: pages)
        if researchAssets && Self.strict28 {
            // Include complementary passages even when a different section won the page.
            let supplements = await engine.companions(query, for: candidates, pages: pages)
            candidates += supplements
        }
        if !researchAssets { return Array(candidates.prefix(10)) }
        return try await CrossEncoder.shared.rank(query, candidates)
    }
}
