import Foundation

enum PaperComparison {
    struct Paper: Decodable {
        private static let search=Research()
        let id, question:String
        let paragraphs:[String]

        // Treat paragraph indices as evidence IDs, not PDF page numbers.
        func retrieve() async throws -> ([Evidence],[Evidence]) {
            let book=UUID()
            var index=BM25()
            index.replace(book,rows:paragraphs.enumerated().map {
                Passage(page:$0.offset,text:$0.element,vector:[],scanned:false)
            })
            let pool=try index.rank(question,within:[book]).prefix(10).map { pair in
                let n=pair.0.number
                return Evidence(book:book,page:n,quote:String(paragraphs[n].prefix(1200)),scanned:false)
            }
            let primary=Array(try await CrossEncoder.shared.rank(question,pool).prefix(3))
            guard let facet=ResearchFacet.retrieval(question) else { return (primary,[]) }
            let rows=paragraphs.enumerated().map {
                Passage(page:$0.offset,text:String($0.element.prefix(1200)),vector:[],scanned:false)
            }
            return (primary,try await Self.search.supplements(question,facet:facet,primary:primary,rows:[(book,rows)]))
        }
    }

    struct Result: Codable {
        var text=""
        var sources:[Int]=[]
        var ms=0
        var error:String?
        var blocked:Bool?
        var polarity:Bool?
        var trace:[PolarEvidence.PassageTrace]?
        var alternatives:[Alternative]?
        struct Alternative:Codable {
            let page:Int
            let span:String
        }
    }
    struct Row: Codable {
        let id:String
        let pool:[Int]
        let primary:[Int]
        let draft:Result?
        let strict:Result
    }
    static func measure(_ block:() async throws -> Finding) async throws -> Result {
        let start=Date()
        do {
            let hit=try await block()
            let ms=Int(-start.timeIntervalSinceNow*1000)
            return Result(text:hit.answer,sources:hit.sources.map(\.page),ms:ms,
                          blocked:hit.checks?.first?.category=="Provider declined" ? true : nil,
                          polarity:hit.polarity,trace:hit.passageTrace,
                          alternatives:hit.checks?.first?.corroboratingSources?.map {
                              Result.Alternative(page:$0.page,span:$0.answerSpan ?? "")
                          })
        } catch {
            try Task.checkCancellation()
            return Result(error:error.localizedDescription)
        }
    }

    static func start(_ home:URL) async throws -> Ollama {
        // APFS copy-on-write clone: mutations (including BYO import/delete)
        // are private to this run. Never fall back to a user's Ollama store.
        let source=Offline.root.appendingPathComponent("models").resolvingSymlinksInPath()
        guard clonefile(source.path,Offline.cache(home).path,0)==0 else {
            throw LocalError("Cannot clone test models, errno \(errno)")
        }
        let process=try await Offline.launch(home:home)
        let client=Ollama(bundled:true)
        for _ in 0..<100 {
            guard process.isRunning else { break }
            if let names=try? await client.models(), names.contains("llama3.2:1b") { return client }
            try await Task.sleep(for:.milliseconds(250))
        }
        throw LocalError("Disposable model server did not start.")
    }
    static func byo(_ client:Ollama, _ folder:URL) async throws {
        let before=try await client.models()
        let url=folder.appendingPathComponent("byo.gguf")
        let label="BYO compatibility"
        let imported=try await client.importFile(url,label:label)
        let own=Ollama(localPort:Offline.port)
        let listed=try await own.models()
        precondition(listed.contains(imported) && Offline.port != 11434)
        do {
            _=try await client.importFile(url,label:label)
            preconditionFailure("Duplicate was accepted")
        } catch let e as LocalError { precondition(e.localizedDescription.contains("already")) }
        do {
            _=try await client.importFile(folder.appendingPathComponent("papers.json"),label:"invalid")
            preconditionFailure("Invalid header accepted")
        } catch let e as LocalError { precondition(e.localizedDescription.contains("GGUF")) }
        for provider in [client,own.withProfile(nil)] {
            let answer=try await provider.ask(model:imported,history:[],source:"The observatory is in Lisbon.",
                                              question:"In which city is the observatory? Answer in one word.")
            guard !answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw LocalError("Empty answer") }
            print("BYO",provider.bundled ? "private" : "loopback",imported,"response:",answer.prefix(80))
        }
        do {
            try await own.removeImport(imported)
            preconditionFailure("External modification allowed")
        } catch is LocalError {}
        try await client.removeImport(imported)
        let after=try await own.models()
        precondition(after==before)
        print("PASS GGUF import, duplicate and invalid-header rejection, custom port, generation, removal and model isolation")
    }
    struct Edit:Decodable {
        let doc,original,changed:String
    }
    static func editControls(_ client:Ollama,model:String,folder:URL) async throws {
        precondition(!Ollama.strict)
        let pairs=try JSONDecoder().decode([Edit].self,from:Data(contentsOf:folder.appendingPathComponent("edits.json")))
        var preserved=0, corrected=0, rejected=0
        for pair in pairs {
            for input in [pair.original,pair.changed] {
                do {
                    let result=try await client.revisePassage(input,action:"Proofread",model:model)
                    if result==pair.original {
                        if input==pair.original { preserved+=1 } else { corrected+=1 }
                    } else {
                        print("Mismatch",model,pair.doc,input==pair.original ? "control":"perturbation")
                    }
                } catch {
                    try Task.checkCancellation()
                    print("Rejected",model,pair.doc,error.localizedDescription)
                    rejected+=1
                }
            }
        }
        print("Edits",model,"preserved",preserved,"corrected",corrected,"of",pairs.count,"rejected",rejected)
    }
    #if WRITER_EVALUATION
    // Isolate the additive search on exactly the primary and supplemental
    // paragraph IDs, ordering and 1,200-character excerpts used in build 23.
    private static func contextReplay(_ group:String,folder:URL,client:Ollama,model:String,name:String) async throws {
        let groups=[
            "window-first":["polar","independent","confirm"],
            "window-second":["transfer","sensitivity","trace","denial","divergent","explicit-no"],
            "window-third":["alignment","clauses","complements","semantic","context"],
            "window-abstracts":["pubmed","pubmed-confirm","pubmed-reserved","pubmed-final"],
            "window-regression":["","holdout","blind","fresh","unseen","full","focused","reserved","cross","premise"]
        ]
        guard let samples=groups[group] else { throw LocalError("Unknown context replay group.") }
        guard let revision=ProcessInfo.processInfo.environment["PAPER_RUN"],
              revision.wholeMatch(of:#/revision[0-9]+/#) != nil else { throw LocalError("Specify a replay revision.") }
        let file=folder.appendingPathComponent("\(group)-\(revision)-\(name).json")
        guard !FileManager.default.fileExists(atPath:file.path) else { throw LocalError("Keep first replay.") }
        var replay=[String:Result](), changes=0, contexts=0
        for sample in samples {
            let base=sample.isEmpty ? "papers" : sample+"-papers"
            let papers=try JSONDecoder().decode([Paper].self,from:Data(contentsOf:folder.appendingPathComponent(base+".json")))
            let previous=try Data(contentsOf:folder.appendingPathComponent(base+"-revision23-"+name+".jsonl"))
                .split(separator:10).map { try JSONDecoder().decode(Row.self,from:$0) }
            guard papers.map(\.id)==previous.map(\.id) else { throw LocalError("Replay input changed.") }
            for (p,old) in zip(papers,previous) where ResearchFacet.isPolar(p.question) {
                let book=UUID(),engine=Research()
                let texts=p.paragraphs.map { String($0.prefix(1200)) }
                try await engine.indexText(texts,id:book,embed:false)
                guard old.pool.starts(with:old.primary),old.pool.allSatisfy({ texts.indices.contains($0) }) else {
                    throw LocalError("Invalid archived candidate list.")
                }
                let pool=old.pool.map { Evidence(book:book,page:$0,quote:texts[$0],scanned:false) }
                let primary=Array(pool.prefix(old.primary.count))
                let more=Array(pool.dropFirst(primary.count))
                let extra=try await engine.evidenceWindows(p.question,for:primary,within:[book],pages:nil,supplements:more)
                let trials=try await engine.trialContext(p.question,pool:primary+more+extra,within:[book],pages:nil)
                contexts+=extra.count
                let current=try await measure {
                    try await client.polarAnswer(model:model,question:p.question,scope:"Paper",candidates:primary,more:more,context:extra,trials:trials)
                }
                replay[base+":"+p.id]=current
                let before=old.strict
                if current.text != before.text || current.sources != before.sources ||
                    current.polarity != before.polarity || current.blocked != before.blocked ||
                    current.error != nil || before.alternatives?.contains(where:{ oldSource in
                        current.alternatives?.contains(where:{ $0.page==oldSource.page && $0.span==oldSource.span }) != true
                    })==true {
                    changes+=1
                    print("Review changed answer or source",sample,p.id)
                }
            }
            print("Replayed",sample,name,replay.count,"contexts",contexts,"changes",changes)
        }
        try JSONEncoder().encode(replay).write(to:file,options:.withoutOverwriting)
        guard changes==0 else { throw LocalError("Investigate \(changes) changes.") }
        print("PASS",group,name,replay.count,contexts)
    }

    private static let retrievalSizes=["ei":26,"ei-blind":29,"ei-binding":33,"ei-links":30,
                                       "ei-sections":23,"ei-measure":33,"ei-visits":34,"ei-followup":24,"ei-screen":36,
                                       "ei-structure":39,"ei-records":34,"ei-cohort":31,"rctart":42,"rctart-reversed":42,
                                       "rctart-held":25,"rctart-held-reversed":25,
                                       "ctro":36,"ctro-reversed":36,"ctro-held":23,"ctro-held-reversed":23,
                                       "ctro-gl":10,"ctro-gl-reversed":10,"ei-prospective":22,"ei-attribution":23,
                                       "ei-collective":30,"ei-scope":31,"ei-entities":28,"ei-contrasts":23,"ei-routes":20,
                                       "ei-endpoints":17,"ei-phase":20]
    private struct RetrievalRun:Codable {
        let id:String
        let primary,extra,context,review:[Evidence]
        let verdict:Bool?
        let declined:Bool
        let comparison:TrialComparison.Report?
        let citation:Evidence?
        let candidates,bindings:Int
        let stages:[String:Int]
        let linked:[TrialLink]
        let reconstruction:TrialReconstruction?
        let cohort:TrialReconstruction?
        let statistics:TrialReconstruction?
        let studyScope:TrialReconstruction?
        let additional:[Evidence]
        let hasDefinitions:Bool
        let passageTrace:[PolarEvidence.PassageTrace]
    }
    // Replay only the attribution stage. Do not relabel archived Apple
    // retrieval, reader decisions or preflight traces as a live model run.
    private static func structureReplay(_ folder:URL,development:Bool) async throws {
        var count=0,passages=0,records=0
        let sets=["ei-screen","ei-structure","ei-records"]
        let samples=development ? sets : retrievalSizes.keys.sorted().filter {
            !sets.contains($0) && $0.hasPrefix("ei") && !["ei-cohort","ei-prospective","ei-attribution","ei-collective","ei-scope","ei-entities","ei-contrasts","ei-routes","ei-endpoints","ei-phase"].contains($0)
        }
        let revision=development ? "revision33" : "revision31"
        var paths=0
        for sample in samples {
            let inputs=try Data(contentsOf:folder.appendingPathComponent(sample+"-papers.json"))
            let archive=try Data(contentsOf:folder.appendingPathComponent(sample+"-"+revision+"-apple.json"))
            let papers=try JSONDecoder().decode([Paper].self,from:inputs)
            let runs=try JSONDecoder().decode([RetrievalRun].self,from:archive)
            guard papers.count==retrievalSizes[sample],papers.map(\.id)==runs.map(\.id) else {
                throw LocalError("Unpaired attribution replay.")
            }
            for (paper,run) in zip(papers,runs) {
                guard let frame=TrialComparison(paper.question),let book=run.primary.first?.book else {
                    throw LocalError("Missing archived question or document.")
                }
                let engine=Research()
                try await engine.indexText(paper.paragraphs,id:book,embed:false)
                let original=run.primary+run.extra
                let context=try await engine.trialContext(paper.question,pool:original+run.context,within:[book],pages:nil)
                for path in context.cohorts {
                    guard path.sources.allSatisfy({ e in
                        e.book==book && e.literalRange != nil && e.locate(in:paper.paragraphs[e.page])?.location==e.offset
                    }) else { throw LocalError("Broken cohort source: "+paper.id) }
                    paths+=1
                    if development { print("Candidate",paper.id,path.assignment.page,path.result.page,path.record.kind.rawValue) }
                }
                if development { count+=1;continue }
                let pool=original+run.context.prefix(19).filter { item in
                    !original.contains { $0.page==item.page && $0.quote==item.quote && $0.book==item.book }
                }
                let all=pool+context.results
                guard context.results==run.additional,all.count==run.passageTrace.count else {
                    throw LocalError("Changed trial context: "+paper.id)
                }
                var eligible=[Evidence]()
                for (i,t) in run.passageTrace.enumerated() {
                    let e=all[i]
                    guard t.book==e.book,t.page==e.page else { throw LocalError("Passage order mismatch.") }
                    guard let prior=t.trialCandidates else { continue }
                    let direct=i<pool.count && t.preflightReason==nil
                    if direct { eligible.append(e) }
                    let observations=frame.observations(e.quote,source:e,glossary:context.glossaries[book])
                        .filter { direct || !$0.definitions.isEmpty }
                    guard observations.count==prior,observations.filter({ $0.direction != nil }).count==t.trialBindings else {
                        throw LocalError("Changed candidate or binding count: "+paper.id)
                    }
                    passages+=1
                }
                if let record=try TrialReconstruction.build(frame,question:paper.question,from:eligible) {
                    for anchor in record.anchors {
                        let e=anchor.source
                        guard e.book==book,e.literalRange != nil,e.locate(in:paper.paragraphs[e.page])?.location==e.offset else {
                            throw LocalError("Unlocatable review record: "+paper.id)
                        }
                    }
                    records+=1
                }
                count+=1
            }
            print("Replayed",sample,count,passages,records)
        }
        print("PASS archived attribution",count,"papers",passages,"passages",records,"review records",paths,"cross-passage candidates")
    }
    private static func retrievalTest(_ folder:URL,client:Ollama,model:String,name:String,run:String,sample:String) async throws {
        let file=folder.appendingPathComponent(sample+"-"+run+"-"+name+".json")
        guard !FileManager.default.fileExists(atPath:file.path) else { throw LocalError("Keep first retrieval run.") }
        let papers=try JSONDecoder().decode([Paper].self,from:Data(contentsOf:folder.appendingPathComponent(sample+"-papers.json")))
        let count=retrievalSizes[sample]
        guard papers.count==count, Set(papers.map(\.id)).count==count else { throw LocalError("Unexpected retrieval set.") }
        var results=[RetrievalRun]()
        for paper in papers {
            let engine=Research(),id=UUID(),q=paper.question
            try await engine.indexText(paper.paragraphs,id:id)
            let primary=try await client.ranked(q,engine:engine,ids:[id])
            let extra=try await engine.supplements(q,for:primary,within:[id],pages:nil)
            let context=try await engine.evidenceWindows(q,for:primary,within:[id],pages:nil,supplements:extra)
            let trials=try await engine.trialContext(q,pool:primary+extra+context,within:[id],pages:nil)
            let answer=try await client.polarAnswer(model:model,question:q,scope:"Paper",candidates:primary,more:extra,context:context,trials:trials)
            let check=answer.checks?.first
            let trace=answer.passageTrace ?? []
            results.append(RetrievalRun(id:paper.id,primary:primary,extra:extra,context:context,
                                        review:check?.reviewSources ?? [],verdict:answer.polarity,
                                        declined:check?.category=="Provider declined",
                                        comparison:check?.comparison,citation:answer.sources.first,
                                        candidates:trace.compactMap(\.trialCandidates).reduce(0,+),
                                        bindings:trace.compactMap(\.trialBindings).reduce(0,+),
                                        stages:Dictionary(grouping:trace,by:\.outcome).mapValues(\.count),
                                        linked:check?.comparisonLinks ?? [],reconstruction:check?.reconstruction,
                                        cohort:check?.cohort,statistics:check?.statistics,studyScope:check?.studyScope,
                                        additional:trials.results,
                                        hasDefinitions:trials.glossaries[id] != nil,passageTrace:trace))
            if results.count%5==0 { print("Retrieved",results.count,"of",papers.count) }
        }
        try JSONEncoder().encode(results).write(to:file,options:.withoutOverwriting)
        print("PASS isolated retrieval run",results.count)
    }
    #endif
    static func run(_ mode:String) async throws {
        let edits=mode.hasPrefix("edits-")
        let name=edits ? String(mode.dropFirst(6)) : mode
        let folder=URL(fileURLWithPath:"Writer/evaluation",isDirectory:true)
        let home=folder.appendingPathComponent(UUID().uuidString)
        let fm=FileManager.default
        try fm.createDirectory(at:home,withIntermediateDirectories:false)
        defer {
            OwnedWorkers.shared.shutdown()
            try? fm.removeItem(at:home)
        }
        let client:Ollama, model:String
        switch name {
        case "byo": return try await byo(start(home),folder)
        case "apple":
            let apple=AppleGenerator()
            if let issue=apple.unavailable { throw LocalError(issue) }
            client=Ollama(native:apple,researchAssets:true)
            model=apple.name
        case "verifier": client=Ollama(researchAssets:true); model=""
        case "llama","qwen":
            client=try await start(home)
            model=name=="llama" ? "llama3.2:1b" : "qwen3:8b"
            guard try await client.models().contains(model) else { throw LocalError("Missing \(model)") }
        default: throw LocalError("Unknown comparison mode")
        }
        if edits { return try await editControls(client,model:model,folder:folder) }
        precondition(Ollama.strict30 && Offline.pro)
        let env=ProcessInfo.processInfo.environment
        let requested=env["PAPER_SET"] ?? "original"
        #if WRITER_EVALUATION
        if requested=="structure-replay" || requested=="cohort-development" {
            return try await structureReplay(folder,development:requested=="cohort-development")
        }
        if retrievalSizes[requested] != nil,let run=env["PAPER_RUN"] {
            try await retrievalTest(folder,client:client,model:model,name:name,run:run,sample:requested)
            return
        }
        if requested.hasPrefix("window-") {
            try await contextReplay(requested,folder:folder,client:client,model:model,name:name)
            return
        }
        #endif
        if requested=="trace-audit" {
            try auditTrace(folder)
            return
        }
        if requested=="review-rank" {
            try await reviewRank(folder)
            return
        }
        let evidence=requested=="evidence-regression" && ["revision11","revision11c","revision12","revision13","revision14","revision15","revision16","revision17","revision18","revision19","revision20","revision21","revision22","revision23"].contains(env["PAPER_RUN"] ?? "")
        let replay=evidence || (requested=="premise-regression" && env["PAPER_RUN"]=="revision10")
        var samples=replay ? ["original","holdout","blind","fresh","unseen","full","focused","reserved","cross"] : [requested]
        if evidence { samples.append("premise") }
        if requested=="polar-development" { samples=["polar","independent","confirm"] }
        if requested=="trace-development" { samples=["transfer","sensitivity"] }
        if requested=="alignment-development" { samples=["transfer","sensitivity","trace"] }
        if requested=="clauses-development" { samples=["transfer","sensitivity","trace","alignment"] }
        if requested=="semantic-development" { samples=["transfer","sensitivity","trace","alignment","clauses","complements"] }
        if requested=="context-development" { samples=["alignment","clauses","complements","semantic"] }
        if requested=="denial-validation" { samples=["denial","divergent"] }
        if requested=="negative-development" {
            samples=["transfer","sensitivity","trace","denial","divergent"]
            if ["revision20","revision21","revision22","revision23"].contains(env["PAPER_RUN"] ?? "") { samples.append("explicit-no") }
        }
        if requested=="denial-development" { samples=["alignment","clauses","complements","semantic","context"] }
        for sample in samples {
            try await evaluate(sample,replay:replay,client:client,model:model,name:name,folder:folder,home:home)
        }
    }

    static func auditTrace(_ folder:URL) throws {
        for prefix in ["transfer-","sensitivity-","trace-"] {
            let papers=try JSONDecoder().decode([Paper].self,from:Data(contentsOf:folder.appendingPathComponent(prefix+"papers.json")))
            let rows=try Data(contentsOf:folder.appendingPathComponent(prefix+"papers-revision13-apple.jsonl"))
                .split(separator:10).map { try JSONDecoder().decode(Row.self,from:$0) }
            guard rows.map(\.id)==papers.map(\.id) else { throw LocalError("Trace IDs differ") }
            var audit=[[[String:Int]]]()
            for (paper,row) in zip(papers,rows) {
                guard let trace=row.strict.trace, trace.map(\.page)==row.pool else { throw LocalError("Missing passage trace") }
                let lines=try trace.map { t -> [String:Int] in
                    guard let rejected=t.windows["attribution"] else { return [:] }
                    var counts=[String:Int]()
                    for w in PolarEvidence.windows(String(paper.paragraphs[t.page].prefix(1200))) {
                        if let reason=PolarEvidence.attributionFailure(paper.question,to:w.statement) {
                            counts[reason,default:0]+=1
                        }
                    }
                    guard counts.values.reduce(0,+)==rejected else { throw LocalError("Changed attribution outcome") }
                    return counts
                }
                audit.append(lines)
            }
            try JSONEncoder().encode(audit).write(to:folder.appendingPathComponent(prefix+"attribution13.json"),options:.withoutOverwriting)
            print("PASS trace audit",prefix,rows.count)
        }
    }

    struct RankingAudit:Codable {
        let id:String
        let before,after,review:[Int]
    }

    // Reuse identical candidate IDs and compare ordering without model drafts.
    static func reviewRank(_ folder:URL) async throws {
        for prefix in ["polar-","independent-","confirm-","transfer-"] {
            let root=folder.appendingPathComponent(prefix+"papers")
            let papers=try JSONDecoder().decode([Paper].self,from:Data(contentsOf:root.appendingPathExtension("json")))
            let rows=try Data(contentsOf:folder.appendingPathComponent(prefix+"papers-revision11c-apple.jsonl"))
                .split(separator:10).map { try JSONDecoder().decode(Row.self,from:$0) }
            guard rows.map(\.id)==papers.map(\.id) else { throw LocalError("Mismatched review pool.") }
            var audit=[RankingAudit]()
            for (paper,row) in zip(papers,rows) {
                let book=UUID()
                let extra=row.pool.dropFirst(row.primary.count).map { k in
                    Evidence(book:book,page:k,quote:String(paper.paragraphs[k].prefix(1200)),scanned:false)
                }
                var before=[Int](),after=[Int](),review=[Int]()
                if !extra.isEmpty {
                    let reasons=try await CrossEncoder.verifier.preflight(paper.question,extra,strict27:true)
                    guard reasons.count==extra.count else { throw LocalError("Incomplete passage screening.") }
                    let eligible=zip(extra,reasons).compactMap { $1.isEmpty ? $0 : nil }
                    let ranked=try await CrossEncoder.shared.rank(paper.question,eligible)
                    before=eligible.map(\.page)
                    after=ranked.map(\.page)+before.filter { k in !ranked.contains(where:{$0.page==k}) }
                    review=Array(before.prefix(3))
                    if let suggestion=ranked.first(where:{ !review.contains($0.page) }) {
                        review.append(suggestion.page)
                    }
                }
                audit.append(RankingAudit(id:paper.id,before:before,after:after,review:review))
            }
            try JSONEncoder().encode(audit).write(to:folder.appendingPathComponent(prefix+"review-final12.json"),options:.withoutOverwriting)
            print("PASS review rank",prefix,audit.count)
        }
    }

    static func evaluate(_ sample:String,replay:Bool,client:Ollama,model:String,name:String,folder:URL,home:URL) async throws {
        let env=ProcessInfo.processInfo.environment, fm=FileManager.default
        let prefix:String, count:Int
        switch sample {
        case "original": (prefix,count)=("",64)
        case "full": (prefix,count)=("full-",24)
        case "focused": (prefix,count)=("focused-",16)
        case "reserved": (prefix,count)=("reserved-",24)
        case "premise": (prefix,count)=("premise-",24)
        case "polar": (prefix,count)=("polar-",16)
        case "independent": (prefix,count)=("independent-",24)
        case "confirm": (prefix,count)=("confirm-",24)
        case "transfer": (prefix,count)=("transfer-",22)
        case "sensitivity": (prefix,count)=("sensitivity-",16)
        case "trace": (prefix,count)=("trace-",16)
        case "alignment": (prefix,count)=("alignment-",16)
        case "clauses": (prefix,count)=("clauses-",16)
        case "complements": (prefix,count)=("complements-",8)
        case "semantic": (prefix,count)=("semantic-",16)
        case "context": (prefix,count)=("context-",16)
        case "denial": (prefix,count)=("denial-",6)
        case "divergent": (prefix,count)=("divergent-",10)
        case "explicit-no": (prefix,count)=("explicit-no-",10)
        case "pubmed": (prefix,count)=("pubmed-",40)
        case "pubmed-confirm": (prefix,count)=("pubmed-confirm-",40)
        case "pubmed-reserved": (prefix,count)=("pubmed-reserved-",40)
        case "pubmed-final": (prefix,count)=("pubmed-final-",40)
        case "holdout": (prefix,count)=("holdout-",32)
        case "blind": (prefix,count)=("blind-",22)
        case "fresh": (prefix,count)=("fresh-",32)
        case "unseen": (prefix,count)=("unseen-",20)
        case "counts": (prefix,count)=("counts-",20)
        case "cross": (prefix,count)=("cross-",36)
        default: throw LocalError("Unknown academic sample")
        }
        let delta=env["PAPER_RUN"]=="revision7" && env["CLAIM_DELTA"]=="1" &&
            ["","holdout-","blind-","fresh-"].contains(prefix)
        let boundary=env["PAPER_RUN"]=="revision8" && env["BOUNDARY_DELTA"]=="1" &&
            ["","holdout-","blind-","fresh-","unseen-"].contains(prefix)
        let roles=env["PAPER_RUN"]=="revision9" && env["ROLE_DELTA"]=="1" &&
            ["","holdout-","blind-","fresh-","unseen-","cross-"].contains(prefix)
        let grammar=env["PAPER_RUN"]=="revision21" && !prefix.hasPrefix("pubmed-")
        let intent=["revision22","revision23"].contains(env["PAPER_RUN"] ?? "") && !prefix.hasPrefix("pubmed-")
        let targeted=intent || grammar || replay || delta || boundary || roles || env["PAPER_RUN"]=="retest"
        let run=env["PAPER_RUN"]=="revision23" ? "revision23-" :
            env["PAPER_RUN"]=="revision22" ? "revision22-" :
            env["PAPER_RUN"]=="revision21" ? "revision21-" :
            env["PAPER_RUN"]=="revision20" ? "revision20-" :
            env["PAPER_RUN"]=="revision19" ? "revision19-" :
            env["PAPER_RUN"]=="revision18" ? "revision18-" :
            env["PAPER_RUN"]=="revision17" ? "revision17-" :
            env["PAPER_RUN"]=="revision16" ? "revision16-" :
            env["PAPER_RUN"]=="revision15" ? "revision15-" :
            env["PAPER_RUN"]=="revision14" ? "revision14-" :
            env["PAPER_RUN"]=="revision13" ? "revision13-" :
            env["PAPER_RUN"]=="trace12" ? "trace12-" :
            env["PAPER_RUN"]=="revision12" ? "revision12-" :
            env["PAPER_RUN"]=="revision11c" ? "revision11c-" :
            env["PAPER_RUN"]=="revision11" ? (prefix=="polar-" ? "revision11b-" : "revision11-") :
            env["PAPER_RUN"]=="revision10" ? "revision10-" :
            env["PAPER_RUN"]=="revision9" ? "revision9-" :
            env["PAPER_RUN"]=="revision8" ? "revision8-" :
            env["PAPER_RUN"]=="revision7" ? "revision7-" :
            env["PAPER_RUN"]=="revision6b" ? "revision6b-" :
            env["PAPER_RUN"]=="revision6" ? "revision6-" :
            env["PAPER_RUN"]=="revision5" ? "revision5-" :
            env["PAPER_RUN"]=="revision4" ? "revision4-" :
            env["PAPER_RUN"]=="revision3b" ? "revision3b-" :
            env["PAPER_RUN"]=="revision3" ? "revision3-" :
            targeted ? "retest-" : env["PAPER_RUN"]=="baseline" ? "" : "candidate-"
        func read(_ split:String) throws -> [Paper] {
            try JSONDecoder().decode([Paper].self,from:Data(contentsOf:folder.appendingPathComponent(split+"papers.json")))
        }
        let papers=try prefix=="counts-" ?
            ["","holdout-","blind-","fresh-","unseen-"].flatMap(read).filter {
                $0.question.lowercased().contains(#/\b(?:how many|number of)\b/#)
            } : read(prefix)
        guard papers.count==count, Set(papers.map(\.id)).count==count else { throw LocalError("Academic sample mismatch") }
        print("Starting",prefix+name,count)
        let file=folder.appendingPathComponent(prefix+"papers-\(run)\(name).jsonl")
        if ["fresh-","unseen-","cross-","full-","focused-","reserved-","premise-","polar-","independent-","confirm-","transfer-","sensitivity-","trace-","alignment-","clauses-","complements-","semantic-","context-","denial-","divergent-","explicit-no-"].contains(prefix) && fm.fileExists(atPath:file.path) {
            throw LocalError("Fresh validation results already exist. Keep the first run.")
        }
        guard (run != "" && !prefix.hasPrefix("pubmed-")) || !fm.fileExists(atPath:file.path) else { throw LocalError("Refusing to replace a baseline or independent benchmark.") }
        // The grammar fallback only runs when the original parser produced no claim.
        // New validation sets always run in full.
        var affectedIDs=Set<String>()
        func affected(_ paper:Paper) -> Bool {
            if grammar || intent { return affectedIDs.contains(paper.id) }
            if replay && (run.hasPrefix("revision11") || run=="revision12-" || run=="revision13-" || run=="revision14-" || run=="revision15-" || run=="revision16-" || run=="revision17-" || run=="revision18-" || run=="revision19-" || run=="revision20-") { return ResearchFacet.isPolar(paper.question) }
            if replay { return ResearchFacet.isPolar(paper.question) || AnswerBoundary.fullTextCandidate(paper.question) }
            if roles { return AnswerRole(paper.question) != nil || ResearchFacet(paper.question)?.additionalSearch==true }
            if boundary { return AnswerBoundary.eligible(paper.question) }
            if delta { return ScientificClaim(paper.question) != nil }
            return ResearchFacet.isPolar(paper.question) ||
                paper.question.lowercased().contains(#/\bhow (?:many|large|big|much)\b|\bsize of\b/#)
        }
        var previous:[Row]=[]
        if targeted {
            let prior=run=="revision23-" ? "revision22-" : intent ? "revision21-" : grammar ? "revision20-" : run=="revision20-" ? "revision19-" : run=="revision19-" ? "revision18-" : run=="revision18-" ? "revision17-" : run=="revision17-" ? "revision16-" : run=="revision16-" ? "revision15-" : run=="revision15-" ? "revision14-" : run=="revision14-" ? "revision13-" : run=="revision13-" ? "revision12-" : run=="revision12-" ? "revision11c-" : replay ? (run.hasPrefix("revision11") ? "revision10-" : "revision9-") : roles ? "revision8-" : boundary ? "revision7-" : delta ? (prefix.isEmpty ? "revision6b-" : "revision6-") : "candidate-"
            let original=folder.appendingPathComponent(prefix+"papers-"+prior+name+".jsonl")
            previous=try Data(contentsOf:original).split(separator:10).map { try JSONDecoder().decode(Row.self,from:$0) }
            guard previous.map(\.id)==papers.map(\.id) else { throw LocalError("Cannot match prior paper run") }
            if grammar {
                for (paper,row) in zip(papers,previous) where ResearchFacet.isPolar(paper.question) {
                    if let trace=row.strict.trace,!trace.isEmpty,!trace.contains(where:{ $0.outcome=="question" }) { continue }
                    affectedIDs.insert(paper.id)
                }
            }
            if intent {
                for (paper,row) in zip(papers,previous) where ResearchFacet.isPolar(paper.question) {
                    if run=="revision23-" {
                        if row.pool.contains(where:{ PolarEvidence.unresolved(paper.paragraphs[$0]) }) { affectedIDs.insert(paper.id) }
                    } else if row.pool.contains(where:{ page in
                        PolarEvidence.windows(String(paper.paragraphs[page].prefix(1200)),question:paper.question)
                            .contains { PolarEvidence.nonAssertion($0.statement) }
                    }) { affectedIDs.insert(paper.id) }
                }
            }
            print("Targeted retest:",papers.filter(affected).count,"of",count)
        }
        let temp=home.appendingPathComponent("results")
        try Data().write(to:temp)
        let out=try FileHandle(forWritingTo:temp)
        for (n,paper) in papers.enumerated() {
            if targeted && !affected(paper) {
                try out.write(contentsOf:JSONEncoder().encode(previous[n])+Data([10]))
                continue
            }
            let (pool,extra)=try await paper.retrieve()
            let more=run=="revision10-" && ResearchFacet.isPolar(paper.question) ? [] : extra
            var proposal:Result?
            if !model.isEmpty {
                proposal=try await measure {
                    try await client.proposeSpan(model:model,question:paper.question,scope:"Paper",candidates:pool)
                }
            }
            let strict=try await measure {
                if ["revision11c-","revision12-","trace12-","revision13-","revision14-","revision15-","revision16-","revision17-","revision18-","revision19-","revision20-","revision21-","revision22-","revision23-"].contains(run) && ResearchFacet.isPolar(paper.question) {
                    return try await client.polarAnswer(model:model,question:paper.question,scope:"Paper",candidates:pool,more:more)
                }
                if run.hasPrefix("revision11") && ResearchFacet.isPolar(paper.question) {
                    let first=try await client.grounded(model:model,question:paper.question,scope:"Paper",candidates:pool+more)
                    return try await PolarEvidence.resolve(first,candidates:pool+more)
                }
                let first=try await client.grounded(model:model,question:paper.question,scope:"Paper",candidates:pool)
                // Reproduce the revision 7 supplement path for the new focused
                // control set without adding a bypass to the shipping app.
                if prefix=="focused-" && run=="revision7-" {
                    guard first.checks?.first?.category != "Provider declined" else { return first }
                    let retry=Array(pool.prefix(3))+Array(more.prefix(7))
                    var next=first
                    if !more.isEmpty && Ollama.canSupplement(first) {
                        next=try await client.extract(model:model,question:first.question,scope:first.scope,candidates:retry)
                    }
                    return try await client.verifiedRole(next,evidence:retry)
                }
                return try await client.supplement(first,model:model,candidates:pool,more:more)
            }
            let row=Row(id:paper.id,pool:(pool+more).map(\.page),primary:pool.map(\.page),draft:proposal,strict:strict)
            try out.write(contentsOf:JSONEncoder().encode(row)+Data([10]))
            if (n+1)%8==0 { print(name,n+1,"of",papers.count) }
        }
        try out.close()
        try Data(contentsOf:temp).write(to:file,options:.atomic)
    }
}
