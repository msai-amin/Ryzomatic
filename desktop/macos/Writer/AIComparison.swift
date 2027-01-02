import Foundation

private actor BlockedGenerator: OnDeviceGenerator {
    let name="Blocked fixture"
    let unavailable:String?=nil
    private(set) var calls=0
    func respond(to request:Ollama.Request,shape:ResponseShape) async throws -> String {
        calls += 1
        throw AppleRequestBlocked()
    }
}

private actor OrderFixture: OnDeviceGenerator {
    let name="Order fixture"
    let unavailable:String?=nil
    private(set) var calls=0
    func respond(to request:Ollama.Request,shape:ResponseShape) async throws -> String {
        calls+=1
        let prompt=request.messages.last?.content ?? ""
        if prompt.contains("Question: Did Vega affect recall") { throw AppleRequestBlocked() }
        return prompt.contains("Question: Did Vega affect memory") ? "Lima" : "NONE"
    }
}

private struct MockGenerator: OnDeviceGenerator {
    let name = "Fixture"
    var unavailable: String?
    func respond(to request: Ollama.Request, shape: ResponseShape) async throws -> String {
        precondition(shape == .cited)
        if request.messages.last!.content.contains("Lisbon") {
            return #"{"answer":"Lisbon","sources":[1]}"#
        }
        return #"{"answer":"Insufficient evidence","sources":[]}"#
    }
}

@main struct AIComparison {
    static func evidence(_ quote: String) -> Evidence {
        Evidence(book:UUID(),page:0,quote:quote,scanned:false)
    }
    static func checks() async throws {
        let relations=[
            ("Which component gives the most speedup?", "attention",
             "We got a higher score with attention.", "We achieved the largest speedup with attention."),
            ("Is this model smaller than the baseline?", "smaller",
             "The scores are better on smaller tasks.", "The model is smaller than the baseline."),
            ("How does the method compare with the control?", "81%",
             "The control was considered elsewhere. Accuracy was 81%.", "Accuracy was 81% versus 73% for the control."),
            ("Can this procedure be extended to other domains?", "procedure",
             "We apply this procedure without additional data.", "The procedure was tested in three other domains."),
            ("Which language was the article published in?", "Italian",
             "A dictionary of Italian was used.", "The article was published in Italian."),
            ("What factors were considered?", "variables",
             "Our analysis defines variables (factors) of interest.", "We included these variables (factors) in the analysis.")
        ]
        for (q,span,unrelated,related) in relations {
            precondition(EvidenceRelation.missing(q,answer:span,passage:unrelated) != nil)
            precondition(EvidenceRelation.missing(q,answer:span,passage:related) == nil)
        }
        let size="How large was the cohort?"
        let convention="Which tagging scheme was used?"
        precondition(EvidenceRelation.missing(convention,answer:"INLINEFORM2 = INLINEFORM3",
            passage:"Our tags have the form INLINEFORM2 = INLINEFORM3.") != nil)
        precondition(EvidenceRelation.missing(convention,answer:"sequence tagging",
            passage:"Our task is sequence tagging. Named labels appear elsewhere.") != nil)
        precondition(EvidenceRelation.missing(convention,answer:"BIO",
            passage:"We use BIO to annotate the boundaries.") == nil)
        precondition(EvidenceRelation.missing(convention,answer:"inside-outside",
            passage:"We use the inside-outside scheme.") == nil)
        precondition(ResearchFacet("  Did the authors collect their own dataset?")==nil)
        precondition(ResearchFacet("Which dataset was used?") == .dataset)
        precondition(EvidenceRelation.missing(size,answer:"very large",passage:"The cohort was very large.") != nil)
        precondition(EvidenceRelation.missing(size,answer:"twelve",passage:"It comprised twelve patients.") == nil)
        precondition(EvidenceRelation.missing("What was the reported accuracy?",answer:"high",passage:"Accuracy was high.") != nil)
        precondition(EvidenceRelation.missing("What was the reported accuracy?",answer:"93%",passage:"Accuracy was 93%.") == nil)
        precondition(EvidenceRelation.missing(size,answer:"55",passage:"A total of 55 patients.")==nil)
        let doc=UUID()
        let rows=(0..<12).map { Passage(page:$0,text:"We collected \($0+30) samples.",vector:[],start:10,scanned:true) }
        let facet=ResearchFacet(size)!
        let extra=try facet.supplements(size,primary:[],rows:[(doc,rows)],pages:2..<5)
        precondition(extra.map(\.page)==[2,3,4] && extra.allSatisfy { $0.book==doc && $0.offset==10 && $0.scanned })
        let bounded=try facet.supplements(size,primary:extra,rows:[(doc,rows)])
        precondition(bounded.count==7 && Set(bounded.map(\.page)).isDisjoint(with:[2,3,4]))
        print("PASS local evidence relationships, numeric support, bounded and page-scoped recovery")
        precondition(AIProvider.automatic.resolved(appleReady:true,bundled:true) == .apple)
        precondition(AIProvider.automatic.resolved(appleReady:false,bundled:true,detected:.builtIn) == .builtIn)
        precondition(AIProvider.automatic.resolved(appleReady:false,bundled:false) == .local)
        precondition(AIProvider.automatic.resolved(appleReady:false,bundled:true,detected:.studio) == .studio)
        precondition(AIProvider.studio.resolved(appleReady:true,bundled:true) == .studio)
        precondition(AIProvider.apple.resolved(appleReady:false,bundled:true) == .apple)
        precondition(AIProvider.local.resolved(appleReady:true,bundled:true) == .local)
        precondition(AIProvider.builtIn.resolved(appleReady:true,bundled:true) == .builtIn)
        let client=Ollama(native:MockGenerator(),researchAssets:true)
        let models=try await client.models()
        precondition(models == ["Fixture"] && client.researchAssets && !client.bundled)
        do {
            _ = try await client.send("tags")
            preconditionFailure("Native routing reached a server")
        } catch is LocalError {}
        let unavailable=Ollama(native:MockGenerator(unavailable:"Offline"))
        do {
            _ = try await unavailable.assist("Summarize",input:"Example",model:"Fixture")
            preconditionFailure("Unavailable provider silently changed")
        } catch let e as LocalError { precondition(e.localizedDescription=="Offline") }
        let last=evidence("Lisbon is the city where the study was conducted.")
        let offline=try await unavailable.proposeSpan(model:"Fixture",question:"Where?",scope:"Test",candidates:[last])
        let noModel=try await Ollama(researchAssets:true).proposeSpan(model:"",question:"Where?",scope:"Test",candidates:[last])
        precondition(offline.sources.isEmpty && noModel.sources.isEmpty && offline.answer == Ollama.refusal)
        let found=try await client.grounded(model:"Fixture",question:"Where was the study conducted?",
            scope:"Test",candidates:(1...4).map {evidence("Other sample \($0)")}+[last])
        precondition(found.sources.map(\.book)==[last.book])
        let samples=[evidence("The first sample weighed 78 mg."), evidence("The second sample weighed 96 mg.")]
        let vague=Ollama.reviewSection("Review",paragraph:"Both samples were weighed.",sources:samples)
        precondition(!vague.generated && vague.text.contains("78 mg") && vague.text.contains("96 mg"))
        let precise=Ollama.reviewSection("Review",paragraph:"The first sample weighed 78 mg while the second sample weighed 96 mg.",sources:samples)
        precondition(precise.generated)
        let remote=try JSONDecoder().decode(Ollama.Model.self,from:Data(#"{"name":"test","remote_host":"example.invalid"}"#.utf8))
        precondition(!remote.local)
        print("PASS provider selection, unavailable handling, local-only inventory and cross-batch source mapping")
    }
    static func detailControls() async throws {
        if ProcessInfo.processInfo.environment["POLAR_CALIBRATION"]=="1" {
            let trials=[
                ("the authors conducted a manual review.","we conducted a manual review.","we did not conduct a manual review.","manual review is common."),
                ("the corpus is public.","our corpus is public.","the corpus is not public.","the corpus may become public."),
                ("the classifier uses tags.","the classifier uses tags.","the classifier does not use tags.","tags are available for the classifier."),
                ("the weights were frozen.","we froze the weights.","the weights were not frozen.","freezing weights is optional."),
                ("the network supports images.","the network supports images.","the network does not support images.","images were collected."),
                ("the sample was randomized.","the sample was randomized.","the sample was not randomized.","the sample size was estimated.")
            ]
            for (claim,yes,no,unknown) in trials {
                for text in [yes,no,unknown] {
                    let s=try await CrossEncoder.verifier.classify(claim,evidence:text,scientific:true)
                    print("Calibration",text,Int(s.entailment*1000),Int(s.contradiction*1000))
                }
            }
        }
        let comparison="How does accuracy compare with the control?"
        let automation="Does the system automatically select the bandwidth?"
        let claims=[
            (comparison,"81%","Accuracy was 81% versus 73% for the control.",true),
            (comparison,"higher","Accuracy was higher than the control.",true),
            (comparison,"similar","Accuracy was similar to the control.",true),
            (comparison,"faster","Runtime was faster than the control.",false),
            (comparison,"81%","We compared accuracy with the control. Accuracy was 81%.",false),
            (comparison,"81%","Accuracy reached 81% when compared with the control.",false),
            (comparison,"higher","Accuracy was higher than a random guess.",false),
            ("How does the method compare to the state of the art?","outperformed","Our method outperformed the previous best.",true),
            (automation,"automatically selects","The system automatically selects the bandwidth using a validation split.",true),
            (automation,"bandwidth","The system automatically selects the learning rate. We fixed the bandwidth.",false),
            (automation,"bandwidth","We trained several systems with different bandwidth settings.",false),
            (automation,"automatically select","The system does not automatically select the bandwidth.",false),
            (automation,"does not automatically select","The system does not automatically select the bandwidth.",true)
        ]
        for (question,answer,passage,expected) in claims {
            let reason=try await EvidenceRelation.rejection(question,answer:answer,passage:passage)
            guard (reason==nil)==expected else { throw LocalError("Unexpected claim result: \(passage) / \(reason ?? "accepted")") }
        }
        print("PASS",claims.count,"semantic claim contrasts")
        let polar:[(String,String,String,Bool)]=[
            ("Is Atlas faster than Orion?","faster","Atlas is faster than Orion.",true),
            ("Is Atlas faster than Orion?","faster","Atlas is faster than Vega. Orion is larger.",false),
            ("Is Atlas faster than Orion?","faster","Orion is faster than Atlas.",false),
            ("Is Atlas faster than Orion?","faster","Atlas is faster than Vega on Orion.",false),
            ("Is Atlas faster than Orion?","not faster","Atlas is not faster than Orion.",true),
            ("Is Atlas faster than Orion?","faster","Atlas is not faster than Orion.",false),
            ("Is the problem decidable?","practical","The condition is practical.",false),
            ("Is the problem decidable?","decidable","The problem is decidable.",true),
            ("Does the system use labels?","labels","The system uses labels.",true),
            ("Does the system use labels?","labels","Labels are mentioned in related work.",false),
            ("Does the system use labels?","does not use labels","The system does not use labels.",true),
            ("Does the system use labels?","labels","The system does not use labels.",false)
        ]
        for (q,a,s,ok) in polar {
            let reason=try await EvidenceRelation.rejection(q,answer:a,passage:s)
            guard (reason==nil)==ok else { throw LocalError("Polar check failed: "+s+" / "+a+" / "+(reason ?? "accepted")) }
        }
        print("PASS",polar.count,"polar premise checks")
        try await semanticControl()
        try await counterControls()
        try await attributionControls()
    }

    private static func semanticControl() async throws {
        let engine=Research(), book=UUID()
        let query="Did they evaluate the dataset?"
        let related=Passage(page:8,text:"We assessed the corpus.",vector:[],start:57,scanned:true)
        var passages=(1...7).map { Passage(page:$0,text:"Dataset \($0) was archived.",vector:[],scanned:false) }
        passages += [related,related,Passage(page:9,text:"We tested the corpus.",vector:[],scanned:false)]
        let initial=try ResearchFacet.polar.supplements(query,primary:[],rows:[(book,passages)],pages:1..<9)
        let expanded=try await engine.supplements(query,facet:.polar,primary:[],rows:[(book,passages)],pages:1..<9)
        guard initial.count==7, Array(expanded.prefix(7))==initial, expanded.count==8,
              let hit=expanded.last,hit.page==8,hit.quote==related.text,hit.book==book,hit.scanned,hit.offset==57 else {
            throw LocalError("Lost semantic recovery, scope or provenance.")
        }
        print("PASS semantic supplement, preserved pool, page scope and offsets; Apple embeddings:",await engine.semantic)
    }

    private static func counterControls() async throws {
        try await comparisonControls()
        try await sectionControls()
        try await measurementControls()
        try await screeningControls()
        try await reconstructionControls()
        try await cohortControls()
        try await statisticControls()
        try await contextControls()
        let book=UUID(), q="Does Atlas use tags?"
        func page(_ n:Int,_ s:String) -> Evidence {
            Evidence(book:book,page:n,quote:s,scanned:false,offset:20*n)
        }
        let first=page(1,"Atlas uses tags.")
        let check=EvidenceCheck(question:q,candidates:1,rank:1,margin:nil,scores:nil,agreement:true,accepted:true)
        let answer=Finding(question:q,scope:"Paper",answer:"tags",sources:[first],checks:[check])
        let extra=page(2,"Atlas employs tags.")
        let other=Evidence(book:UUID(),page:3,quote:"Tags are used by Atlas.",scanned:false)
        let quotes=[page(4,first.quote),extra,other,page(1,"Atlas used tags."),page(5,"Vega employs tags.")]
        let result=try await PolarEvidence.annotate(answer,candidates:[first],more:quotes)
        guard result.answer==answer.answer,result.sources==answer.sources,result.polarity==true,
              let sources=result.checks?.first?.corroboratingSources,sources.count==1,
              sources[0].page==2,sources[0].offset==40,sources[0].literalRange != nil,
              sources[0].answerSpan==extra.quote else { throw LocalError("Unverified alternative or changed primary citation.") }
        let restored=try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(result))
        guard restored==result else { throw LocalError("Lost supporting citation on reopen.") }
        let filler=(6...16).map { page($0,"The appendix has \($0) tables.") }
        let denial=page(17,"Atlas does not use tags.")
        let conflict=try await PolarEvidence.annotate(answer,candidates:[first],more:[extra]+filler+[denial])
        guard conflict.polarity==nil,conflict.checks?.first?.corroboratingSources==nil,
              conflict.passageTrace?.last?.outcome=="conflict" else { throw LocalError("Missed conflict after the first screening batch.") }
        let no=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
        let recovered=try await PolarEvidence.annotate(no,candidates:[],more:filler+[denial])
        guard recovered.polarity==false,recovered.sources.first?.page==denial.page,
              recovered.sources.first?.literalRange != nil else { throw LocalError("Lost late denial.") }
        let search=PolarEvidence.CounterSearch(q)
        let passages=(0..<18).map { n in
            Passage(page:n,text:"Atlas does not use tags. Appendix \(n).",vector:[],start:n*20,scanned:true)
        }
        let scoped=try await Research().supplements(q,facet:.polar,primary:[],rows:[(book,passages)],pages:2..<17)
        guard (10...13).contains(scoped.count),Set(scoped.map(\.page)).count==scoped.count,
              scoped.allSatisfy({ (2..<17).contains($0.page) && $0.offset==$0.page*20 && $0.scanned }) else {
            throw LocalError("Counterevidence search changed scope or exceeded its budget.")
        }
        let repeated=try await PolarEvidence.annotate(no,candidates:[],more:scoped)
        guard repeated.polarity==false,repeated.checks?.first?.corroboratingSources==nil,
              repeated.passageTrace?.count==scoped.count else { throw LocalError("Repeated denials are not independent citations.") }
        guard search.weight(denial.quote) != nil,search.weight("We did not use surveys.")==nil,
              PolarEvidence.CounterSearch("Did they outperform previous work?").weight("The results are lower than previously reported.") != nil,
              PolarEvidence.CounterSearch("Did they crowdsource annotation?").weight("The corpus was annotated by students.") != nil
        else { throw LocalError("Counterevidence retrieval failed.") }
        print("PASS late denial, conflict veto, alternate citation identity, persistence and deduplication")
        let question="Can Atlas process speech?"
        let pair="We tested Atlas. It cannot process speech."
        let prefix="Other tasks were reviewed. "
        var primary=page(7,prefix+pair+" See Appendix B.")
        primary.mark("speech",question:question)
        let initial=Finding(question:question,scope:"Paper",answer:"speech",sources:[primary],
            checks:[EvidenceCheck(question:question,candidates:1,rank:1,margin:nil,scores:nil,agreement:true,accepted:true)])
        let linked=try await PolarEvidence.annotate(initial,candidates:[primary],more:[])
        let saved=try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(linked))
        guard saved==linked,saved.id==initial.id,saved.answer==initial.answer,saved.polarity==false,
              saved.sources.first?.literalRange==NSRange(location:prefix.utf16.count,length:pair.utf16.count),
              saved.sources.first?.offset==140,saved.passageTrace?.first?.selectedLink == .identity else {
            throw LocalError("Cross-sentence citation lost its span or source identity.")
        }
        print("PASS linked citation, retained primary quote, exact offsets and reopen")
    }

    private static func comparisonControls() async throws {
        typealias Direction=TrialComparison.Direction
        let q="Did Atlas affect recall compared with Vega?"
        guard let frame=TrialComparison(q) else { throw LocalError("Missing trial frame.") }
        let cases:[(String,Direction?)]=[
            ("Recall was significantly higher in Atlas than in Vega.",.higher),
            ("Recall was significantly higher in Vega than in Atlas.",.lower),
            ("Recall was significantly lower in the Vega group than in the Atlas group.",.higher),
            ("Atlas significantly reduced recall compared with Vega.",.lower),
            ("The Atlas group had significantly greater recall than the Vega group.",.higher),
            ("There was no statistically significant difference in recall between Atlas and Vega.",.notSignificant),
            ("Recall did not differ significantly between Vega and Atlas.",.notSignificant),
            ("We compared Atlas with Vega. Recall was significantly higher in the former group than in the latter group.",.higher),
            ("We compared Vega with Atlas. Recall was significantly higher in the former group than in the latter group.",.lower),
            ("We compared Atlas with Vega. There was no significant difference in recall between the two groups.",.notSignificant),
            ("There was no significant difference in recall between the two groups.",nil),
            ("We compared Atlas with Orion. Recall did not differ significantly between groups.",nil),
            ("We compared Atlas with Vega.\nRecall did not differ significantly between groups.",nil),
            ("Atlas significantly increased recall compared with baseline.",nil),
            ("Recall was significantly higher in Atlas than in Vega after six weeks.",nil),
            ("Accuracy was significantly higher in Atlas than in Vega.",nil),
            ("Recall was significantly higher in Atlas plus Vega than in Vega.",nil),
            ("Recall was significantly higher in Atlas than in Orion. Vega was excluded.",nil),
            ("Recall was higher in Atlas than in Vega.",nil),
            ("Atlas was compared with Vega. Recall was 5 and 7 respectively.",nil),
            ("Recall was significantly higher in Atlas 20 mg than in Vega.",nil),
            ("Recall was significantly higher in Atlas than in Vega and Orion.",nil),
            ("We aimed to check whether Atlas significantly increased recall compared with Vega.",nil),
            ("Recall increased significantly in both groups compared with baseline.",nil),
            ("There was no evidence that Atlas significantly reduced recall compared with Vega.",nil),
            ("Recall was significantly lower in Atlas (10.5%) than in Vega (20%).",.lower),
            ("Recall was significantly lower in Vega (10.5%) than in Atlas (20%).",.higher),
            ("Recall was significantly higher in Atlas (10.5%) than in Vega (20%).",nil),
            ("Recall was significantly higher in Atlas (20%) than in Vega (20%).",nil),
            ("Recall was significantly higher in Atlas (120%) than in Vega (20%).",nil),
            ("Compared with Vega, Atlas significantly reduced recall.",.lower),
            ("Compared with Atlas, Vega significantly reduced recall.",.higher),
            ("Recall measured by Atlas was not significantly different (P = 0.267, McNemar's Test) from that measured by Vega.",.notSignificant),
            ("No significant differences were observed in recall between Vega and Atlas.",.notSignificant),
            ("Significantly lower recall was observed in Vega than in Atlas.",.higher),
            ("Recall measured by Atlas was not significantly different (P = 0.01) from that measured by Vega.",nil),
            ("No significant differences were observed in accuracy between Vega and Atlas.",nil),
            ("Significantly lower recall was observed in Orion than in Atlas.",nil),
            ("Significantly lower recall was observed in Vega than in Atlas among women.",nil),
            ("Recall was 20% in Atlas and 15% in Vega.",nil),
            ("Recall was significantly lower in the former than in the latter.",nil),
            ("Participants were randomized to Vega or Atlas. Recall was significantly higher in the latter than in the former.",.higher),
            ("Group A received Atlas and group B received Vega. Recall was significantly higher in group B than in group A.",.lower),
            ("Group 1 received Vega, while group 2 received Atlas. Recall was significantly lower in group 1 than in group 2.",.higher),
            ("Group 1 received Vega and group 1 received Atlas. Recall was significantly lower in group 1 than in group 2.",nil),
            ("Group 1 received Vega and group 2 received Atlas. Recall was significantly lower in group 1 than in group 3.",nil),
            ("Group 1 received Vega and group 2 received Atlas. We added a third group. Recall was significantly lower in group 1 than in group 2.",nil)
        ]
        for (s,want) in cases {
            let got=frame.observations(s).compactMap(\.direction)
            guard got==(want.map { [$0] } ?? []) else { throw LocalError("Bad arm or endpoint: "+s) }
        }
        func resolve(_ texts:[String]) async throws -> Finding {
            let first=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
            return try await PolarEvidence.annotate(first,candidates:texts.map(evidence),more:[])
        }
        for (i,example) in cases.prefix(10).enumerated() {
            let (s,want)=example
            let result=try await resolve([s])
            let report=result.checks?.first?.comparison
            let trace=result.passageTrace?.first
            print("Comparison",trace?.outcome ?? "missing",s,trace?.scores.map { $0.entailment } ?? [])
            if [0,2,3,4,5,6,7,9].contains(i) && report==nil {
                throw LocalError("Lost verified comparison: "+s)
            }
            guard result.polarity==(i==3 ? true : nil) else { throw LocalError("Unexpected causal verdict: "+s) }
            if let report {
                guard report.direction==want,result.sources.first?.answerSpan==s,
                      result.sources.first?.literalRange != nil,
                      result.displayedAnswer.contains(report.summary),
                      report.direction != .notSignificant || result.polarity==nil,
                      try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(result))==result
                else { throw LocalError("Unverified comparison or missing anchor.") }
            }
        }
        let prior=evidence("The study compared Atlas and Vega on recall.")
        let empty=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,
                                  agreement:false,accepted:false,reviewSources:[prior])])
        let reported=try await PolarEvidence.annotate(empty,candidates:[evidence(cases[5].0)],more:[])
        guard reported.polarity==nil,reported.sources.count==1,
              reported.sources.first?.answerSpan==cases[5].0,
              reported.checks?.first?.comparison?.direction == .notSignificant,
              reported.checks?.first?.reviewSources?.contains(prior)==true else {
            throw LocalError("Reporting a comparison displaced prior review evidence.")
        }
        let numbers=try await resolve(["Recall was 20% in Atlas and 15% in Vega."])
        guard numbers.sources.isEmpty,numbers.polarity==nil,numbers.checks?.first?.comparison==nil,
              numbers.checks?.first?.reviewSources?.first?.literalRange != nil else {
            throw LocalError("Unverified numeric comparison must stay review-only.")
        }
        let conflict=try await resolve([cases[0].0,cases[1].0])
        guard conflict.sources.isEmpty,conflict.polarity==nil,conflict.checks?.first?.comparison==nil else {
            throw LocalError("Contradictory outcomes accepted.")
        }
        print("PASS",cases.count,"intervention, comparator and endpoint bindings plus conflict handling")
    }

    private static func statisticControls() async throws {
        let book=UUID(),question="Did Atlas affect recall compared with Vega?"
        func source(_ s:String,_ page:Int=0) -> Evidence {
            Evidence(book:book,page:page,quote:s,scanned:false,offset:0,
                origin:CitationOrigin(digest:"test",label:"Body",section:"Results",method:"Text",boxes:[]))
        }
        func record(_ s:String,_ q:String,_ glossary:TrialGlossary?=nil) throws -> TrialReconstruction? {
            guard let frame=TrialComparison(q),let trial=try TrialStatistics(frame,glossary:glossary) else {
                throw LocalError("Missing statistics frame.")
            }
            return trial.attribute(s,source:source(s),question:q)
        }
        let paired="Recall was 17% in Vega and 28% in Atlas (p = 0.03)."
        let sharedSeries="Recall was 17% in Vega and 28% in Atlas (p = 0.03), while accuracy was 88% and 93%, respectively (p = 0.41)."
        let accuracy=question.replacing("recall",with:"accuracy")
        guard let shared=try record(sharedSeries,accuracy),
              shared.fields==[.init("Atlas","93%"),.init("Vega","88%"),.init("Endpoint test","p = 0.41")],
              shared.anchors.first?.source.answerSpan==sharedSeries,
              try record(sharedSeries,question)?.fields.last == .init("Endpoint test","p = 0.03") else {
            throw LocalError("Shared arm order or local test lost.")
        }
        for invalid in [sharedSeries.replacing(", respectively",with:""),sharedSeries.replacing("93%",with:"103%"),
                        sharedSeries.replacing("88%",with:"88 kg"),sharedSeries.replacing("0.41",with:"1.41"),
                        sharedSeries.replacing("Recall",with:"Accuracy"),sharedSeries.replacing("Vega",with:"Orion"),
                        sharedSeries.replacing("while accuracy",with:"while adjusted accuracy"),
                        sharedSeries.replacing("93%",with:"93% in Orion")] {
            guard try record(invalid,accuracy)==nil else { throw LocalError("Unscoped shared measurement: "+invalid) }
        }
        let good=[
            (paired,"28%","17%"),
            ("Recall was 8.7 ± 1.1 points in Atlas versus 6.2 ± 0.7 points in Vega.","8.7 ± 1.1 points","6.2 ± 0.7 points"),
            ("Recall was 9 (30%) for Atlas and 8 (25%) for Vega.","9 (30%)","8 (25%)"),
            ("Recall in the Vega group (4.5) vs. the Atlas group (6.1).","6.1","4.5"),
            ("Recall was 20% and 41% for Vega and Atlas, respectively.","41%","20%"),
            ("Recall was 3.2 (95% CI 2.7 to 3.4) with Vega and 3.9 (95% CI 3.5 to 4.0) with Atlas.",
             "3.9 (95% CI 3.5 to 4.0)","3.2 (95% CI 2.7 to 3.4)")]
        for (s,first,second) in good {
            guard let result=try record(s,question),
                  result.fields[0] == .init("Atlas",first),result.fields[1] == .init("Vega",second),
                  result.anchors.first?.source.answerSpan==s,result.anchors.first?.source.literalRange != nil else {
                throw LocalError("Incorrect statistic attribution: "+s)
            }
        }
        let bad=[
            "Recall was 20% and 41% for Vega and Atlas.",
            "Recall was 17% in Vega and precision was 28% in Atlas.",
            "Recall and precision were 17% in Vega and 28% in Atlas.",
            "Change in recall was 17% in Vega and 28% in Atlas.",
            "Recall was 17% in Vega at week 2 and 28% in Atlas at week 4.",
            "Recall was 17 mg/dL in Vega and 28 mmol/L in Atlas.",
            "Recall was 17% in Vega and 120% in Atlas.",
            "Recall was 17% in Vega and 18% in non-Atlas.",
            "Recall was 17% in Vega and 18% in AtlasPlus.",
            "Recall was 17% in Vega and 18% in Atlas-free controls.",
            "Recall was 17% in Vega and 18% in Vega.",
            "Recall was 17% in Vega and 18% in Atlas 10 mg.",
            "Recall was 17% in Vega and 18% in Atlas (P = 0.2, interaction P = 0.1).",
            "If recall was 17% in Vega and 18% in Atlas.",
            "Recall was not 17% in Vega and 18% in Atlas."
        ]
        for s in bad where try record(s,question) != nil { throw LocalError("Unsafe attribution: "+s) }
        let week=question.replacing("recall",with:"recall at week 6")
        let mixed:[(String,String,String,String)]=[
            (question,"Atlas had a recall of 17% versus 24% for Vega.","17%","24%"),
            (question,"Recall was 9% in Vega compared with Atlas (13%).","13%","9%"),
            (question,"Recall was 27 and 32 % in Vega and Atlas, respectively.","32 %","27"),
            (question,"Recall was 11.5 and 8.0 points for Atlas and Vega, respectively.","11.5","8.0 points"),
            (question,"Recall improved in Vega by 4 +/- 1 versus 6 +/- 2 % in Atlas.","6 +/- 2 %","4 +/- 1"),
            (question,"Recall in Atlas (0.0 points) versus Vega (2.8 +/- 0.2 points).","0.0 points","2.8 +/- 0.2 points"),
            (question,"Recall was 11% (95% CI, 8 to 13) for Atlas versus 18% [95% CI: 15–21] for Vega.",
             "11% (95% CI, 8 to 13)","18% [95% CI: 15–21]"),
            (question,"Recall was 11% (95% confidence interval [CI], 8 to 13) for Atlas versus 18% (95% CI, 15 to 21) for Vega (risk difference -7%; p = 0.02).",
             "11% (95% confidence interval [CI], 8 to 13)","18% (95% CI, 15 to 21)"),
            (week,"At week 6, recall was 10% in Vega and 30% in Atlas.","30%","10%"),
            (week,"Recall at 6 weeks was 10% in Vega and 30% in Atlas.","30%","10%"),
            (question.replacing("recall",with:"4-year recall"),"Atlas experienced a 4-year recall of 50% versus 44% for Vega (P = .56).","50%","44%"),
            (question,"Recall was 21 of 75, 28% in Vega and 23 of 75, 31% in Atlas.","23 of 75, 31%","21 of 75, 28%")]
        for (q,s,x,y) in mixed {
            let reverse=q.replacing("Atlas",with:"TEMP").replacing("Vega",with:"Atlas").replacing("TEMP",with:"Vega")
            guard let forward=try record(s,q),let backward=try record(s,reverse),
                  forward.fields[0] == .init("Atlas",x),forward.fields[1] == .init("Vega",y),
                  Array(backward.fields.prefix(2).reversed())==Array(forward.fields.prefix(2)),
                  forward.anchors[0].source.answerSpan==s else { throw LocalError("Mixed pair changed: "+s) }
        }
        guard try record(mixed[2].1,question)?.fields.last == .init("Shared unit","%"),
              try record(mixed[7].1,question)?.fields.count==2,
              try record(mixed[8].1,week)?.fields.last == .init("Visit","At week 6") else {
            throw LocalError("Lost unit, visit or test scope.")
        }
        let invalidPairs:[(String,String)]=[
            (question,"Recall was 28 in Atlas and 35% in Vega."),
            (question,"Recall was 28% and 35 for Atlas and Vega, respectively."),
            (question,"Recall was 2 months and 5 weeks in Atlas and Vega, respectively."),
            (question,"Recall was 105 and 35% for Atlas and Vega, respectively."),
            (question,"Recall was 2 in Atlas versus 3 ± 1 in Vega."),
            (question,"Recall was 4 (90% CI 3 to 5) for Atlas and 9 (95% CI 7 to 12) for Vega."),
            (question,"Recall was 4 (95% CI 3 to 5) for Atlas and 9 (95% CI 12 to 7) for Vega."),
            (question,"Recall was 4 (95% CI 3 to 5) for Atlas and 9 for Vega."),
            (question,"Recall was 4 (95% CI 3 to 5) for Atlas and 9 (95% CI 7 to 12] for Vega."),
            (question,"Recall was less than 5% for Atlas and 10% for Vega."),
            (question,"Recall was < 5% for Atlas and 10% for Vega."),
            (question,"Recall was 4 (95% CI 3 to 5) for Atlas and 9 (95% CI 2 to 3) for Vega."),
            (question,"Recall was 28 of 12 for Atlas and 2 of 12 for Vega."),
            (week,"At week 6, recall was 22% in Atlas and 17% in Vega at week 8."),
            (week,"By week 6, recall was 22% in Atlas and 17% in Vega."),
            (week,"Recall was 22% in Atlas at week 6 and 17% in Vega."),
            (question,"Atlas had a recall of 17% versus a precision of 24% for Vega.")]
        for (q,s) in invalidPairs where try record(s,q) != nil { throw LocalError("Unsafe mixed measurement: "+s) }
        print("PASS",mixed.count,"mixed estimates in both orders,",invalidPairs.count,"unsafe mixed sentences")
        let detailed=[
            ("Recall was 1.7% (7/424) in Atlas and 5.3% (22/418) in Vega.","1.7% (7/424)","5.3% (22/418)"),
            ("Recall was 20% (two of ten) in Atlas versus 50%, 4/8 in Vega.","20% (two of ten)","50%, 4/8"),
            ("Recall was eight of 25 patients (32%; 95% CI, 14% to 50%) in Atlas and 11 of 23 (48%; 95% CI, 27% to 68%) in Vega.",
             "eight of 25 patients (32%; 95% CI, 14% to 50%)","11 of 23 (48%; 95% CI, 27% to 68%)"),
            ("Recall was twenty-one of seventy-five, 28% with Atlas versus 23/75 (31%) with Vega.",
             "twenty-one of seventy-five, 28%","23/75 (31%)"),
            ("Three (6%) recall in Atlas versus 14 (28%) in Vega.","Three (6%)","14 (28%)"),
            ("Recall was 1.4 mg/kg/min in Atlas versus 2.9 mg/kg/min in Vega.","1.4 mg/kg/min","2.9 mg/kg/min"),
            ("Recall was 10 and 20 J/cm ( 2 ) for Vega and Atlas, respectively.","20 J/cm ( 2 )","10"),
            ("Recall was 4 and 6 mg kg-1 LBM min ( -1 ) in Atlas and Vega, respectively.","4","6 mg kg-1 LBM min ( -1 )"),
            ("Recall was 6 g in Vega versus 4 g in Atlas (mean difference, -2; 95% CI -3 to -1).","4 g","6 g"),
            ("Recall was 20% in Atlas and 40% in Vega (odds ratio, 0.4; 95% CI 0.2-0.9; p=0.01).","20%","40%"),
            ("Recall was 9% in Atlas versus 11% in Vega; HR=0.94; 95% CI 0.74-1.19.","9%","11%"),
            ("Recall was 10% (1/10) for Atlas versus 20% (2/10) for Vega (relative risk reduction 50%; 95 percent confidence interval 20-60).",
             "10% (1/10)","20% (2/10)")]
        for (s,x,y) in detailed {
            guard let forward=try record(s,question),let reverse=try record(s,"Did Vega affect recall compared with Atlas?"),
                  forward.fields[0] == .init("Atlas",x),forward.fields[1] == .init("Vega",y),
                  Array(reverse.fields.prefix(2).reversed())==Array(forward.fields.prefix(2)),
                  reverse.fields.dropFirst(2)==forward.fields.dropFirst(2),
                  forward.fields.allSatisfy({ s.contains($0.value) }),
                  forward.anchors[0].source.answerSpan==s else { throw LocalError("Nested attribution: "+s) }
        }
        guard try record(detailed[7].0,question)?.fields.last == .init("Shared unit","mg kg-1 LBM min ( -1 )"),
              try record(detailed[8].0,question)?.fields.last == .init("Reported contrast","mean difference, -2; 95% CI -3 to -1"),
              try record(detailed[9].0,question)?.fields.last == .init("Reported contrast","odds ratio, 0.4; 95% CI 0.2-0.9; p=0.01"),
              try record(detailed[10].0,question)?.fields.last == .init("Reported contrast","HR=0.94; 95% CI 0.74-1.19"),
              try record(detailed[11].0,question)?.fields.count==3 else { throw LocalError("Lost secondary effect scope.") }
        let invalidDetails=[
            "Recall was 1.8% (7/424) in Atlas versus 5.3% (22/418) in Vega.",
            "Recall was 50% (1/0) in Atlas versus 10% (1/10) in Vega.",
            "Recall was 40% (8/5) in Atlas versus 50% (5/10) in Vega.",
            "Recall was 1/0 in Atlas versus 1/4 in Vega.",
            "Recall was 2/4 in Atlas versus 1 in Vega.",
            "Recall was seven of six in Atlas versus one of six in Vega.",
            "Recall was 20% (1/5] in Atlas versus 20% (2/10) in Vega.",
            "Recall was 20% (1/5) in Atlas versus 20% (2/10 in Vega.",
            "Recall was three of ten (20%) in Atlas versus 2 of 10 (20%) in Vega.",
            "Recall was zero (10%) in Atlas versus 2 (20%) in Vega.",
            "Recall was eight of 25 (32%; 95% CI 1 to 12) in Atlas and 5 of 25 (20%; 95% CI 10 to 40) in Vega.",
            "Recall was 1 mg/kg/min in Atlas and 2 mg/kg/h in Vega.",
            "Recall was 1 mg/kg in Atlas and 2 mg/kg/s in Vega.",
            "Recall was 1 Mg/kg in Atlas and 2 mg/kg in Vega.",
            "Recall was 1 mg/kg in Atlas and 2 mg/kg/min in Vega.",
            "Recall was 13% in Atlas versus 10% in Vega (HR=1.3; 95% CI 1.5-2.0).",
            "Recall was 13% in Atlas versus 10% in Vega (OR=-1; 95% CI -2 to 1).",
            "Recall was 13% in Atlas versus 10% in Vega (OR=1; 95% CI 0.5-1.2; p=1.1).",
            "Recall was 13% in Atlas versus 10% in Vega (RR=1; 95% CI 0.5-1.2; HR=0.9).",
            "Recall was 13% in Atlas versus 10% in Vega (risk difference 3%; 95% CI 5 to 10).",
            "Recall was 13% in Atlas versus 10% in Vega (interaction HR=1.3; 95% CI 1.1-1.6)."]
        for s in invalidDetails where try record(s,question) != nil { throw LocalError("Unsafe nested measurement: "+s) }
        print("PASS",detailed.count,"nested estimates in both orders,",invalidDetails.count,"unsafe measurement and effect cases")
        let multipleTests="Recall was 74% (95% CI 65-78) with Atlas versus 79% (95% CI 70-85) with Vega (log-rank test for noninferiority, P < 0.01; for superiority, P = 0.5): the difference in recall was -5% (95% CI -13 to +3; P = 0.3)."
        let qualified=multipleTests.replacing("Recall was",with:"One-year recall was")
        guard try record(multipleTests,question)==nil,
              try record(qualified,question.replacing("recall",with:"one-year recall"))?.fields ==
                [.init("Atlas","74% (95% CI 65-78)"),.init("Vega","79% (95% CI 70-85)")] else {
            throw LocalError("Separate log-rank analysis displaced the arm intervals.")
        }
        let timeline="Baseline recall was 78% in Atlas and 81% in Vega; at week 6, mean change from baseline in recall was -3% for Vega and +2% for Atlas; final recall at week 12 was 83% for Atlas versus 79% for Vega."
        let visits="At week 4, recall was 80% for Vega and 82% for Atlas; at week 8, recall was 86% for Atlas versus 85% for Vega."
        let series="Recall was 77% at baseline and 82% at week 8 for Vega versus 76% at baseline and 85% at week 8 for Atlas."
        let endpoints="Recall in Atlas was 71% at baseline and 76% at endpoint, versus 72% at baseline and 74% at endpoint in Vega."
        let signed="After 8 weeks, adjusted mean change from baseline in recall was −0.30 % for Atlas versus -0.48 % for Vega, with a between - group difference ( 95 % CI ) of 0.18 % ( 0.06 , 0.30 ) ."
        let phased:[(String,String,String,String,String?,String?)]=[
            (series,"baseline recall","76%","77%","at baseline",nil),
            (series,"recall at week 8","85%","82%",nil,"at week 8"),
            (endpoints,"recall at endpoint","76%","74%","at endpoint",nil),
            (endpoints,"recall at baseline","71%","72%","at baseline",nil),
            (timeline,"baseline recall","78%","81%","Baseline",nil),
            (timeline,"recall at baseline","78%","81%","Baseline",nil),
            (timeline,"change from baseline in recall at week 6","+2%","-3%","mean change from baseline","at week 6"),
            (timeline,"final recall at 12 weeks","83%","79%","final","at week 12"),
            (visits,"recall at 4 weeks","82%","80%",nil,"At week 4"),
            (visits,"recall at week 8","86%","85%",nil,"at week 8"),
            (signed,"change in recall after 8 weeks","−0.30 %","-0.48 %","adjusted mean change from baseline","After 8 weeks"),
            (signed,"recall","−0.30 %","-0.48 %","adjusted mean change from baseline","After 8 weeks"),
            (signed.dropLast(2)+", which met the stated criterion.","recall","−0.30 %","-0.48 %","adjusted mean change from baseline","After 8 weeks"),
            ("Recall change was - 1.4% in Vega and + 0.6% in Atlas.","recall change","+ 0.6%","- 1.4%","change",nil),
            ("Mean percent change in recall was -10% with Atlas and 4% with Vega.","percent change in recall","-10%","4%","Mean percent change",nil),
            ("Change in recall was -5% (95% CI -7 to -2) in Atlas and +2% (95% CI -1 to 4) in Vega.",
             "change in recall","-5% (95% CI -7 to -2)","+2% (95% CI -1 to 4)","Change",nil),
            ("At baseline, recall was 22% in Atlas and 26% in Vega.","baseline recall","22%","26%","At baseline",nil),
            ("Recall at endpoint was 15% for Vega versus 17% for Atlas.","final recall","17%","15%","at endpoint",nil),
            ("Change in recall was 1.2 kg for Atlas and -1.5 kg for Vega.","change in recall (kg)","1.2 kg","-1.5 kg","Change",nil)]
        func phaseQuestion(_ label:String) -> String { question.replacing("recall",with:label) }
        for (s,label,x,y,phase,visit) in phased {
            let q=phaseQuestion(label)
            let reverse=q.replacing("Atlas",with:"TEMP").replacing("Vega",with:"Atlas").replacing("TEMP",with:"Vega")
            guard let forward=try record(s,q),let backward=try record(s,reverse),
                  forward.fields[0] == .init("Atlas",x),forward.fields[1] == .init("Vega",y),
                  forward.fields.first(where:{ $0.label=="Outcome phase" })?.value==phase,
                  forward.fields.first(where:{ $0.label=="Visit" })?.value==visit,
                  forward.fields.allSatisfy({ s.contains($0.value) }),
                  Array(backward.fields.prefix(2).reversed())==Array(forward.fields.prefix(2)),
                  backward.fields.dropFirst(2)==forward.fields.dropFirst(2),
                  forward.anchors[0].source.answerSpan==s else { throw LocalError("Phase mismatch: "+label+" / "+s) }
        }
        guard try record(signed,question)?.fields.last == .init("Reported contrast","between - group difference ( 95 % CI ) of 0.18 % ( 0.06 , 0.30 )") else {
            throw LocalError("Change contrast assigned to an arm.")
        }
        let rejectedPhases=[
            (series,"recall"),(series,"final recall"),(series,"change in recall"),(series,"recall by week 8"),
            (series.replacing("85% at week 8",with:"85% at week 6"),"baseline recall"),
            (series.replacing("76% at baseline",with:"76% at endpoint"),"recall at week 8"),
            (series.replacing("82%",with:"82 kg"),"recall at week 8"),
            (series.replacing("77%",with:"-7%"),"baseline recall"),
            (endpoints,"change from baseline in recall"),(endpoints,"recall at week 4"),
            (timeline,"recall"),(timeline,"final recall at week 6"),(timeline,"change in recall at week 12"),
            (timeline,"change in recall by week 6"),(timeline,"baseline recall at week 12"),
            (visits,"recall"),(visits,"recall after week 4"),(visits,"recall at week 2"),
            (visits.replacing("week 8",with:"week 4"),"recall at week 4"),
            (signed,"baseline recall"),(signed,"final recall"),(signed,"percent change in recall"),
            (signed.replacing("0.30 )",with:"0.10 )"),"change in recall"),
            (signed.replacing("−0.30",with:"−130"),"change in recall"),
            ("Baseline recall was 75% in Atlas and 85% in Vega.","recall"),
            ("Final recall was -4% in Atlas and 8% in Vega.","final recall"),
            ("Recall was -0.3% with Atlas and -0.5% with Vega.","recall"),
            ("Change in recall was -0.3% with Atlas and -0.5% with Vega.","change from baseline in recall"),
            ("Change in recall was -0.3% with Atlas and -0.5% with Vega.","final recall"),
            ("Change in recall was -0.3% with Atlas and -0.5% with Vega.","change in recall at week 6"),
            ("Change in recall was -0.3% with Atlas and 2 kg with Vega.","change in recall"),
            ("Change in recall was 2/5 with Atlas and 1/5 with Vega.","change in recall"),
            ("Change in recall was -0.3% with Atlas and -0.5% with Vega at week 4.","recall"),
            ("Change in recall was -0.3% (95% CI -0.2 to 1) in Vega and 0.2% (95% CI 0.1 to 1) in Atlas.","recall"),
            ("Change in recall was -0.3% with Atlas and -0.5% with Vega; at week 4, recall was 30% with Atlas.","change in recall")]
        for (s,label) in rejectedPhases where try record(s,phaseQuestion(label)) != nil {
            throw LocalError("Unsafe phase attribution: "+label+" / "+s)
        }
        print("PASS",phased.count,"phase and visit cases in both orders,",rejectedPhases.count,"unsafe time and change cases")
        let outcomes="Recall was 41% for Atlas versus 32% for Vega; precision was 62% for Vega and 73% for Atlas."
        let followup="At week 4, recall was 9% for Vega and 7% for Atlas, whereas at week 8, precision was 14% for Atlas and 11% for Vega."
        let methods="At week 8 (LOCF), recall was 31% with Atlas versus 23% with Vega; at week 8 (observed cases), recall was 25% with Vega versus 35% with Atlas."
        let glucose="Fasting plasma glucose was 100 mg/dL (5.55 mmol/L) in Atlas and 80 mg/dL (4.44 mmol/L) in Vega."
        let weight="Body weight was 70 kg [70000 g] in Vega versus 75 kg [75000 g] in Atlas."
        let glycation="Final HbA1c was 7.0% (53 mmol/mol) in Atlas versus 6.5% (48 mmol/mol) in Vega."
        let deltas="Change in HbA1c was -0.6% (-6.6 mmol/mol) in Atlas and +0.1% (+1.1 mmol/mol) in Vega."
        let endpointChange="Recall change from baseline to endpoint was -1.1% for Atlas versus -1.2% for Vega."
        let contrast="After 16 weeks, mean change in recall from baseline was -0.8% with Atlas and -0.5% with Vega, with a between-group difference of -0.3% (95% CI -0.5, -0.1)."
        let scoped=[
            (outcomes,"recall","41%","32%"),(outcomes,"precision","73%","62%"),
            (followup,"recall at week 4","7%","9%"),(followup,"precision at week 8","14%","11%"),
            (methods,"recall at week 8 (LOCF)","31%","23%"),
            (methods,"recall at week 8 (last observation carried forward)","31%","23%"),
            (methods,"recall at 8 weeks (observed cases)","35%","25%"),
            (methods.replacing("LOCF",with:"ITT"),"recall at week 8 (intention-to-treat)","31%","23%"),
            (glucose,"fasting plasma glucose (mmol/L)","5.55 mmol/L","4.44 mmol/L"),
            (glucose,"fasting plasma glucose (mg/dL)","100 mg/dL","80 mg/dL"),
            (weight,"body weight (kg)","75 kg","70 kg"),(weight,"body weight (g)","75000 g","70000 g"),
            (glycation,"final HbA1c (mmol/mol)","53 mmol/mol","48 mmol/mol"),
            (glycation,"final HbA1c (%)","7.0%","6.5%"),
            (deltas,"change in HbA1c (mmol/mol)","-6.6 mmol/mol","+1.1 mmol/mol"),
            (deltas,"change in HbA1c","-0.6%","+0.1%"),
            (endpointChange,"change from baseline in recall","-1.1%","-1.2%"),
            (contrast,"change in recall after 16 weeks","-0.8%","-0.5%"),
            ("Recall was ( Atlas : 19% ; Vega : 17% ).","recall","19%","17%")]
        for (s,label,x,y) in scoped {
            let q=phaseQuestion(label)
            let reverse="Did Vega affect \(label) compared with Atlas?"
            guard let pair=try record(s,q),let swapped=try record(s,reverse),
                  pair.fields[0] == .init("Atlas",x),pair.fields[1] == .init("Vega",y),
                  Array(swapped.fields.prefix(2).reversed())==Array(pair.fields.prefix(2)),
                  swapped.fields.dropFirst(2)==pair.fields.dropFirst(2),
                  pair.anchors[0].source.answerSpan==s,pair.anchors[0].source.literalRange != nil,
                  pair.fields.allSatisfy({ s.contains($0.value) }) else { throw LocalError("Scoped attribution: "+label+" / "+s) }
        }
        guard try record(methods,phaseQuestion("recall at week 8 (LOCF)"))?.fields.last == .init("Analysis","LOCF"),
              try record(contrast,question)?.fields.last == .init("Reported contrast","between-group difference of -0.3% (95% CI -0.5, -0.1)") else {
            throw LocalError("Analysis or contrast lost.")
        }
        let invalidScopes=[
            (outcomes.replacing("precision",with:"recall"),"recall"),
            (outcomes.replacing("73% for Atlas",with:"73% for Lyra"),"precision"),
            (outcomes.replacing("62% for Vega",with:"62%"),"recall"),
            (outcomes.replacing("precision",with:"subgroup precision"),"recall"),
            (followup,"precision at week 4"),(followup,"recall at week 8"),
            (methods,"recall at week 8"),(methods,"recall at week 4 (LOCF)"),
            (methods,"recall at week 8 (per protocol)"),(methods,"recall by week 8 (LOCF)"),
            (methods.replacing("observed cases",with:"LOCF"),"recall at week 8 (LOCF)"),
            (methods.replacing("observed cases",with:"LOCF").replacing("25%",with:"25 kg"),"recall at week 8 (LOCF)"),
            (methods.replacing(" (LOCF)",with:""),"recall at week 8 (LOCF)"),
            (glucose.replacing("5.55",with:"7.55"),"fasting plasma glucose"),
            (glucose.replacing("4.44",with:"-4.44"),"fasting plasma glucose"),
            (glucose.replacing("Fasting plasma glucose",with:"Cholesterol"),"cholesterol"),
            (glucose.replacing(" (5.55 mmol/L)",with:""),"fasting plasma glucose"),
            (glucose.replacing("5.55 mmol/L)",with:"5.55 mmol/L]"),"fasting plasma glucose"),
            (weight.replacing("75000",with:"7500"),"body weight"),
            (weight.replacing("70000 g",with:"70000 mg"),"body weight"),
            (weight,"body weight (mg)"),
            (glycation.replacing("53 mmol/mol",with:"77 mmol/mol"),"final HbA1c"),
            (deltas.replacing("-6.6",with:"6.6"),"change in HbA1c"),
            (deltas.replacing("Change",with:"Relative change"),"relative change in HbA1c"),
            (contrast.replacing("-0.5, -0.1",with:"-0.2, -0.1"),"recall"),
            (endpointChange,"final recall"),("Recall was ( Atlas : 19% ; Vega : 17% ; Lyra : 20% ).","recall")]
        for (s,label) in invalidScopes where try record(s,phaseQuestion(label)) != nil {
            throw LocalError("Unsafe scoped measurement: "+label+" / "+s)
        }
        print("PASS",scoped.count,"scoped outcomes in both orders,",invalidScopes.count,"unsafe outcomes, visits or unit conversions")
        let course="Recall was 78% at baseline, 82% at week 4 and 86% at week 8 in Atlas versus 71% at baseline, 76% at week 4 and 81% at week 8 in Vega."
        let groups="Among women, recall at week 4 was 33% in Vega and 45% in Atlas; among men, recall at week 4 was 56% in Vega and 57% in Atlas."
        let changes="Absolute change in recall was -5 percentage points in Atlas and -7 percentage points in Vega; relative change in recall was -20% in Atlas and -30% in Vega."
        let decrease="The overall mean decrease in pressure was 5.3 mm Hg ( 22 % ) in the Atlas group and 5.4 mm Hg ( 23 % ) in the Vega group."
        let sameDose=decrease.replacing("in the ",with:"in the 0.25 % ")
        let rate="The mean decrease in heart rate in the Atlas group was greater ( -8.4 beats / min ) than in the Vega group ( -3.1 beats / min ) ."
        let repeated="Intraocular pressure (IOP) decreased from 18.5 ±1.4 mmHg to 16.2 ±1.7 mmHg and from 19.0 ±1.2 mmHg to 17.1 ±1.4 mmHg, respectively, 6 weeks after Vega and Atlas."
        let longitudinal=[
            (repeated,"intraocular pressure","17.1 ±1.4 mmHg","16.2 ±1.7 mmHg",nil as String?),
            (sameDose,"pressure","5.3 mm Hg ( 22 % )","5.4 mm Hg ( 23 % )",nil as String?),
            (rate,"heart rate","-8.4 beats / min","-3.1 beats / min",nil),
            (course,"recall at week 4","82%","76%",nil as String?),
            (course,"recall at 8 weeks","86%","81%",nil),
            (course,"baseline recall","78%","71%",nil),
            (course.replacing("week 8",with:"endpoint"),"final recall","86%","81%",nil),
            ("Among women, "+course,"recall among women at week 4","82%","76%","women"),
            (groups,"recall among women at week 4","45%","33%","women"),
            (groups,"recall at week 4 among men","57%","56%","men"),
            ("In the patients with diabetes subgroup, recall was 42% in Atlas and 36% in Vega.","recall in patients with diabetes","42%","36%","patients with diabetes"),
            (changes,"absolute change in recall","-5 percentage points","-7 percentage points",nil),
            (changes,"percentage change in recall","-20%","-30%",nil),
            (decrease,"decrease in pressure","5.3 mm Hg ( 22 % )","5.4 mm Hg ( 23 % )",nil)]
        for (s,label,x,y,group) in longitudinal {
            let q=phaseQuestion(label)
            guard let pair=try record(s,q),let reverse=try record(s,"Did Vega affect \(label) compared with Atlas?"),
                  pair.fields[0] == .init("Atlas",x),pair.fields[1] == .init("Vega",y),
                  pair.fields.first(where:{ $0.label=="Population" })?.value==group,
                  Array(reverse.fields.prefix(2).reversed())==Array(pair.fields.prefix(2)),
                  reverse.fields.dropFirst(2)==pair.fields.dropFirst(2),
                  pair.fields.allSatisfy({ s.contains($0.value) }),
                  pair.anchors[0].source.answerSpan==s else { throw LocalError("Follow-up attribution: "+label+" / "+s) }
        }
        let disputed=[
            (repeated,"baseline intraocular pressure"),(repeated,"final intraocular pressure"),
            (repeated,"change in intraocular pressure"),(repeated,"intraocular pressure at 6 weeks"),
            (repeated.replacing("respectively, ",with:""),"intraocular pressure"),
            (repeated.replacing("17.1",with:"20.1"),"intraocular pressure"),
            (repeated.replacing("±1.2 mmHg",with:"±1.2 kg"),"intraocular pressure"),
            (repeated.replacing("IOP",with:"SBP"),"intraocular pressure"),
            (rate.replacing("greater",with:"smaller"),"heart rate"),
            (rate.replacing("-3.1",with:"3.1"),"heart rate"),
            (sameDose.replacing("0.25 % Vega",with:"0.5 % Vega"),"pressure"),
            (sameDose.replacing("0.25 % Vega",with:"Vega"),"pressure"),
            (course,"recall after week 4"),(course,"recall at week 2"),(course,"final recall"),
            (course,"change in recall"),(course,"recall among women at week 4"),
            (course.replacing("76% at week 4",with:"76% at week 6"),"recall at week 8"),
            (course.replacing("week 8",with:"week 4"),"recall at week 4"),
            (course.replacing("76%",with:"76 mg"),"recall at week 4"),
            (groups,"recall at week 4"),(groups,"recall among children at week 4"),
            (groups.replacing("among men",with:"among women"),"recall among women at week 4"),
            ("Among women, recall was 80% in Atlas and 72% in Vega.","recall"),
            ("Among women, recall was 80% in Atlas and 72% in Vega among men.","recall among women"),
            (changes,"change in recall"),(changes,"recall"),(changes,"final recall"),
            (changes.replacing("percentage points",with:"%"),"absolute change in recall"),
            (changes.replacing("%",with:" percentage points"),"relative change in recall"),
            (changes.replacing("-5 ",with:"-105 "),"absolute change in recall"),
            (decrease,"relative change in pressure"),(decrease,"final pressure"),
            (decrease.replacing("22 %",with:"-22 %"),"decrease in pressure"),
            (decrease.replacing(" ( 22 % )",with:""),"decrease in pressure")]
        for (s,label) in disputed where try record(s,phaseQuestion(label)) != nil {
            throw LocalError("Unsafe follow-up: "+label+" / "+s)
        }
        print("PASS",longitudinal.count,"follow-ups in both orders,",disputed.count,"ambiguous strata, visits or change scales")
        let use=question.replacing("recall",with:"antiemetics use")
        let text=paired.replacing("Recall",with:"Use of antiemetics")
        guard try record(text,use)?.endpoint=="Use of antiemetics",
              try record(text,use.replacing("use",with:"dose"))==nil,
              try record(paired,question.replacing("recall",with:"recall at week 3"))==nil,
              TrialComparison(use)?.bind("Use of antiemetics was significantly higher in Atlas than in Vega.") == .higher,
              TrialComparison(use)?.bind("Dose of antiemetics was significantly higher in Atlas than in Vega.")==nil else {
            throw LocalError("Endpoint scope changed.")
        }
        let q=question.replacing("Atlas",with:"Alpha Therapy")
        let definition=source("Alpha Therapy (AT) was allocated at random.",1)
        let measured=phaseQuestion("recovery time")
        let repeatedArms="Recovery time was shorter in the Vega group than in the Atlas group (P = 0.01), with 9.4 ± 6.4 days for Atlas group and 3.5 ± 1.6 days for Vega group."
        let mixedArms="Duration was 7 days in Atlas and 6 days in Vega; however, the "+repeatedArms
        let windowed="After 1-2 h, recall was 18% in Vega and 27% in Atlas."
        guard let estimates=try record(mixedArms,measured),
              estimates.fields.prefix(2).map(\.value)==["9.4 ± 6.4 days","3.5 ± 1.6 days"],
              estimates.anchors[0].source.answerSpan==mixedArms,
              try record(repeatedArms,"Did Vega affect recovery time compared with Atlas?")?.fields[0].value=="3.5 ± 1.6 days",
              try record(windowed,phaseQuestion("recall after 1-2 hours"))?.fields.last == .init("Visit","After 1-2 h")
        else { throw LocalError("Lost repeated treatment or interval estimates.") }
        for (s,label) in [(repeatedArms.replacing("shorter",with:"longer"),"recovery time"),
                          (repeatedArms.replacing("for Atlas",with:"for Vega"),"recovery time"),
                          (repeatedArms.replacing("3.5",with:"13.5"),"recovery time"),
                          (repeatedArms.replacing("1.6 days",with:"1.6 hours"),"recovery time"),
                          (repeatedArms,"time"),(windowed,"recall after 2 hours"),(windowed,"recall at 1-2 hours"),
                          ("Recall area under the curve was 8 points in Atlas and 2 points in Vega.","recall"),
                          ("AUC of recall was 8 points in Atlas and 2 points in Vega.","recall")] {
            guard try record(s,phaseQuestion(label))==nil else { throw LocalError("Unsafe scoped estimate: "+s) }
        }
        print("PASS repeated arm contrasts, window estimates and nine scope exclusions")
        let separate="The groups did not differ in terms of admission time with 4 days for Atlas group and 3 days for Vega group (P = 0.42); however, the "+repeatedArms
        guard let distinct=try record(separate,measured),distinct.fields==estimates.fields,
              distinct.anchors[0].source.answerSpan==separate else { throw LocalError("Independent time endpoints lost.") }
        for changed in [separate.replacing("admission",with:"recovery"),separate.replacing("0.42",with:"0.002"),
                        separate.replacing("however, ",with:""),separate.replacing("was shorter",with:"was not shorter")] {
            guard try record(changed,measured)==nil else { throw LocalError("Unscoped negation.") }
        }
        let windowChange="The percent change in recall area under the curve from baseline to week 24 showed a 39% increase in the Vega group and a 20% decrease in the Atlas group (P < 0.05)."
        let windowLabel="percent change in recall area under the curve from baseline to week 24"
        let normalizedWindow=windowLabel.replacing("week 24",with:"24 weeks")
        guard let changesAtVisit=try record(windowChange,phaseQuestion(normalizedWindow)),
              changesAtVisit.fields.prefix(2).map(\.value)==["20% decrease","39% increase"],
              changesAtVisit.fields.contains(.init("Visit","from baseline to week 24")),
              changesAtVisit.anchors.first?.source.answerSpan==windowChange,
              try record(windowChange,"Did Vega affect \(windowLabel) compared with Atlas?")?.fields.first?.value=="39% increase"
        else { throw LocalError("Missed explicitly qualified relative changes.") }
        for label in ["recall","recall area under the curve","percent change in recall area under the curve",
                      windowLabel.replacing("week 24",with:"week 12"),windowLabel.replacing("from baseline to",with:"at"),
                      windowLabel.replacing("percent",with:"absolute"),windowLabel.replacing(" area under the curve",with:"")] {
            guard try record(windowChange,phaseQuestion(label))==nil else {
                throw LocalError("Changed measurement identity: "+label)
            }
        }
        print("PASS explicit change interval in both orders and seven measurement exclusions")
        let abbreviated=paired.replacing("Atlas",with:"AT")
        guard let frame=TrialComparison(q),
              let glossary=try TrialGlossary(frame:frame,rows:[definition]),
              try record(abbreviated,q,glossary)?.anchors.last?.source.answerSpan==definition.quote,
              try record(abbreviated,q)==nil else { throw LocalError("Unanchored alias.") }
        let initial=Finding(question:question,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:question,candidates:1,rank:nil,margin:nil,scores:nil,
                                  agreement:false,accepted:false,category:"Insufficient evidence")])
        let answer=try await PolarEvidence.annotate(initial,candidates:[source(paired)],more:[])
        let delta=try await PolarEvidence.annotate(initial,candidates:[source(signed)],more:[])
        guard let deltaRecord=delta.checks?.first?.statistics,
              deltaRecord.fields[0] == .init("Atlas","−0.30 %"),
              deltaRecord.fields[1] == .init("Vega","-0.48 %"),
              deltaRecord.anchors.first?.source.literalRange != nil,delta.polarity==nil,delta.sources.isEmpty else {
            throw LocalError("Lost or promoted signed change review.")
        }
        let saved=try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(answer))
        let other=source(paired.replacing("28%",with:"35%"),1)
        let conflict=try await PolarEvidence.annotate(initial,candidates:[source(paired),other],more:[])
        guard saved.checks?.first?.statistics?.fields.last?.value=="p = 0.03",saved.sources.isEmpty,
              saved.polarity==nil,saved.references(book),conflict.checks?.first?.statistics==nil else {
            throw LocalError("Statistic leakage or conflict.")
        }
        print("PASS",good.count,"paired estimates,",bad.count,"unsafe statistics, endpoint semantics, aliases and conflict")
    }

    private static func cohortControls() async throws {
        let id=UUID(),q="Did Atlas affect recall compared with Vega?"
        let methods="120 adults were randomized to receive either Atlas or Vega."
        let finding="Recall was 17% in Vega and 28% in Atlas (p = 0.03)."
        let collective="Recall was similar between the two groups (P = 0.68)."
        let seed=Evidence(book:id,page:0,quote:methods,scanned:false)
        func study(_ lines:[String],_ question:String,_ pages:Range<Int>?=nil) async throws -> TrialContext {
            let engine=Research()
            try await engine.indexText(lines,id:id,embed:false)
            return try await engine.trialContext(question,pool:[seed],within:[id],pages:pages)
        }
        let context=try await study([methods,"Intervening text.",finding],q)
        guard let path=context.cohorts.first,path.direct==nil,path.result.page==2,
              path.assignment.page==0,path.record.fields.contains(.init("Atlas","28%")),
              path.record.fields.contains(.init("Vega","17%")),
              path.record.fields.contains(.init("Study population","120 adults")) else {
            throw LocalError("Reversed estimates lost their group or population.")
        }
        let first=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:q,candidates:1,rank:nil,margin:nil,scores:nil,
                                  agreement:false,accepted:false,category:"Insufficient evidence")])
        let answer=try await PolarEvidence.annotate(first,candidates:[seed],more:[],trials:context)
        let saved=try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(answer))
        guard saved.checks?.first?.cohort==path.record,saved.sources.isEmpty,saved.references(id),
              saved.polarity==nil,saved.checks?.first?.comparison==nil else {
            throw LocalError("A cohort estimate became a verdict or lost its sources.")
        }
        let negative=[
            [methods,finding.replacing("Vega",with:"Orion")],
            [methods,finding.replacing("Vega",with:"non-Vega")],
            [methods,finding.replacing("Recall",with:"Recognition")],
            [methods,"In children, "+finding],
            [methods,"In a subgroup, "+finding],
            [methods,methods.replacing("120",with:"220"),finding],
            [methods,methods.replacing("adults",with:"children"),finding],
            [methods.replacing("Atlas",with:"Atlas 10 mg"),finding],
            [methods,"We hypothesized that "+finding],
            [methods.replacing("either Atlas or Vega",with:"three groups: Atlas, Vega and Orion"),collective],
            [methods.replacing("either Atlas or Vega",with:"Atlas plus Vega"),finding]
        ]
        for items in negative {
            guard try await study(items,q).cohorts.isEmpty else { throw LocalError("Unsafe cohort join: "+items.joined()) }
        }
        guard try await study([methods,finding],q,0..<1).cohorts.isEmpty,
              try await study([methods,finding],q,1..<2).cohorts.isEmpty,
              try await study([methods,finding],q.replacing("recall",with:"recall at week 8")).cohorts.isEmpty,
              try await study([methods,collective],q).cohorts.first?.record.kind == .collective,
              try await study([methods,"Recall was significantly higher in Atlas than in Vega."],q)
                    .cohorts.first?.direct==nil else { throw LocalError("Scope or specificity failure.") }
        let generic="Patients were randomized to Atlas or Vega."
        let shared="At 1 year, there was a 3.4% recall reduction in both groups."
        let sharedStudy=try await study([methods,"Intervening text.",shared],q)
        guard let sharedRecord=sharedStudy.cohorts.first,sharedRecord.direct==nil,
              sharedStudy.results.isEmpty,sharedRecord.record.kind == .collective,
              sharedRecord.record.fields.contains(.init("Shared observation","3.4% recall reduction")),
              sharedRecord.record.fields.filter({ $0.value.contains("3.4%") }).count==2,
              sharedRecord.record.anchors.map(\.source.answerSpan)==[methods,shared] else {
            throw LocalError("Shared measurement was lost or distributed to individual arms.")
        }
        let groups="The groups were studied separately."
        let identical="Recall at week 8 was identical in both groups (Vega, 23% and Atlas, 23%)."
        let timedQuestion=q.replacing("recall",with:"recall at week 8")
        let equal=try await study([generic,groups,identical],timedQuestion)
        guard let fields=equal.cohorts.first?.record.fields,fields.contains(.init("Atlas","23%")),
              fields.contains(.init("Vega","23%")),equal.results.isEmpty else { throw LocalError("Equal named rates lost.") }
        let regimenA="Alpha regimen",regimenB="Beta Therapy (BT) regimen"
        let trial="This trial randomized (1:1) 48 patients to either an Alpha regimen (1 mg + standard care) or a Beta Therapy (BT) regimen (2 mg + standard care)."
        let regimenQ="Did \(regimenA) affect recall at week 8 compared with \(regimenB)?"
        let atVisit=identical.replacing("Vega",with:"BT").replacing("Atlas",with:"Alpha")
        guard try await study([trial,atVisit],regimenQ).cohorts.first?.record.fields.contains(.init("BT","23%"))==true else {
            throw LocalError("Lost complete regimen.")
        }
        let exclusions=[
            ([methods,shared.replacing("3.4",with:"103.4")],q),
            ([methods,shared],timedQuestion),([methods,shared],"Did Atlas affect recall duration compared with Vega?"),
            ([methods,"Participants were randomized to Orion or Atlas.",shared],q),
            ([methods,"The study used a crossover design.",shared],q),
            ([methods,"A third arm received Orion.",shared],q),
            ([methods,"The trial used a factorial design.",shared],q),
            ([methods.replacing("or",with:"and"),shared],q),
            ([generic,identical.replacing("Atlas, 23%",with:"Atlas, 29%")],timedQuestion),
            ([generic,identical.replacing("Atlas",with:"Orion")],timedQuestion),
            ([generic,identical.replacing("week 8",with:"week 12")],timedQuestion),
            ([trial,atVisit],regimenQ.replacing("Alpha regimen",with:"Alpha"))]
        for (lines,request) in exclusions where try await !study(lines,request).cohorts.isEmpty {
            throw LocalError("Unsupported shared outcome: "+lines.joined(separator:" "))
        }
        let early="at week 4 (OR 2.3; 95% CI 1.4–3.4; P = 0.02)"
        let late="at week 8 (OR 1.2; 95% CI 0.8–1.7; P = 0.26)"
        let series="Recall was compared between the two groups "+early+" and "+late+"."
        let window=try await study([generic,groups,series],timedQuestion)
        guard let route=window.cohorts.first,route.direct==nil,window.results.isEmpty,
              route.record.fields.contains(.init("Visit","at week 8")),
              route.record.fields.contains(.init("Reported test","P = 0.26")),
              route.record.fields.contains(.init("Confidence interval","95% CI 0.8–1.7")),
              route.record.fields.contains(.init("Reported contrast","OR 1.2")),
              !route.record.fields.contains(.init("Reported test","P = 0.02")),
              route.record.anchors.map(\.source.answerSpan)==[generic,series],
              try await study([generic,series],timedQuestion.replacing("week 8",with:"4 weeks")).cohorts.first?
                .record.fields.contains(.init("Reported test","P = 0.02"))==true else {
            throw LocalError("Test, effect or confidence interval escaped its visit.")
        }
        let attempts=[series.replacing("week 4",with:"week 8"),series.replacing("week 8",with:"week 9"),
                      series.replacing("OR 1.2",with:"RR 1.2"),series.replacing("OR 1.2",with:"OR 2.7"),
                      series.replacing("0.26",with:"1.26"),series.replacing("0.8–1.7",with:"1.7–0.8"),
                      series.replacing("Recall",with:"Recall change"),series.replacing("at week 8",with:"by week 8"),
                      series.replacing(" and at",with:" and recognition at")]
        for value in attempts where try await !study([generic,value],timedQuestion).cohorts.isEmpty {
            throw LocalError("Unsafe timed comparison: "+value)
        }
        guard try await study([generic,series,series.replacing("0.26",with:"0.34")],timedQuestion).cohorts.isEmpty,
              try await study([generic,series],timedQuestion,1..<2).cohorts.isEmpty else {
            throw LocalError("Conflicting or out-of-scope allocation.")
        }
        print("PASS shared observations, equal rates and two visits;",exclusions.count+attempts.count+2,"collective and statistical exclusions")
        let request=Finding(question:timedQuestion,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:timedQuestion,candidates:1,rank:nil,margin:nil,scores:nil,
                                  agreement:false,accepted:false,category:"Insufficient evidence")])
        let reviewed=try await PolarEvidence.annotate(request,candidates:[route.assignment],more:[],trials:window)
        let reopened=try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(reviewed))
        guard reopened.checks?.first?.cohort==route.record,reopened.polarity==nil,reopened.sources.isEmpty,
              reopened.checks?.first?.comparison==nil,reopened.references(id),
              reopened.checks?.first?.cohort?.anchors.allSatisfy({ $0.source.literalRange != nil })==true else {
            throw LocalError("Lost timed citation or inferred a verdict from a test.")
        }
        var veto=request
        veto.checks?[0].category="Provider declined"
        let blocked=try await PolarEvidence.annotate(veto,candidates:[route.assignment],more:[],trials:window)
        guard blocked.checks?.first?.cohort==nil,blocked.sources.isEmpty,blocked.polarity==nil else {
            throw LocalError("Timed review bypassed a provider veto.")
        }
        let timedFrame=TrialComparison(timedQuestion)!
        let report="At week 8, there was no significant difference in recall between Atlas and Vega (P = 0.26)."
        guard timedFrame.bind(report) == .notSignificant,
              timedFrame.bind(report.replacing("week 8",with:"week 4"))==nil,
              timedFrame.bind(report.replacing("0.26",with:"0.01"))==nil,
              timedFrame.bind(report.replacing("Atlas and Vega",with:"the two groups"))==nil,
              timedFrame.bind(report.replacing("no significant difference",with:"a difference"))==nil else {
            throw LocalError("Timed null comparison escaped its scope.")
        }
        for wording in ["did not differ significantly","did not significantly differ"] {
            let test="At week 8, Atlas and Vega \(wording) in recall (P = 0.21)."
            guard timedFrame.bind(test) == .notSignificant,
                  timedFrame.bind(test.replacing("0.21",with:"0.02"))==nil,
                  timedFrame.bind(test.replacing("= 0.21",with:"< 0.05"))==nil else {
                throw LocalError("A contradictory test was attached to a negative statement.")
            }
        }
        print("PASS timed persistence, exact anchors, provider veto and named null comparisons")
        let claim="Recall was significantly higher in Atlas than in Vega."
        let named=try await study([generic,claim],q)
        guard named.cohorts.first?.direct == .higher,named.results.last?.quote==claim else {
            throw LocalError("Independently explicit result was not offered to the verifier.")
        }
        let assigned=Evidence(book:id,page:0,quote:generic,scanned:false)
        let scoped=try await PolarEvidence.annotate(first,candidates:[assigned],more:[],trials:named)
        if let comparison=scoped.checks?.first?.comparison {
            guard comparison.direction == .higher,scoped.sources.first?.answerSpan==claim,
                  scoped.checks?.first?.comparisonLinks?.first?.definitions.first?.answerSpan==generic,
                  scoped.polarity==nil else { throw LocalError("Lost literal cohort support.") }
        }
        let prefix=String(repeating:"Prior observation. ",count:17)
        let clipped=try await study([prefix+methods,finding],q)
        guard clipped.cohorts.first?.assignment.offset==prefix.utf16.count,
              let frame=TrialComparison(q) else {
            throw LocalError("Lost chunk boundary: \(clipped.cohorts.first?.assignment.offset ?? -1) expected \(prefix.utf16.count)")
        }
        let foreign=Evidence(book:UUID(),page:2,quote:finding,scanned:false,offset:0,
                             origin:path.result.origin,answerSpan:finding)
        guard try TrialCohort.paths(frame,sentences:[path.assignment,foreign],glossary:nil).isEmpty else {
            throw LocalError("Cross-document cohort.")
        }
        let expanded="Did Alpha Therapy affect recall compared with Vega?"
        let alias="Alpha Therapy (AT) was the study treatment."
        let shortMethods=methods.replacing("Atlas",with:"AT")
        let linked=try await study([alias,shortMethods,finding.replacing("Atlas",with:"AT")],expanded)
        guard let trace=linked.cohorts.first,trace.direct==nil,
              trace.definitions.map(\.answerSpan)==[alias],
              trace.record.anchors.map(\.source.page)==[1,0,2],
              try await study([alias,"Alternate Treatment (AT) was also used.",shortMethods,
                               finding.replacing("Atlas",with:"AT")],expanded).cohorts.isEmpty else {
            throw LocalError("Missing or ambiguous abbreviation proof.")
        }
        print("PASS population and estimate links, scope, offsets, disclosure, persistence and",negative.count,"unsafe joins")
        try await scopeControls()
        try await studyScopeControls()
        try await treatmentControls()
    }

    private static func treatmentControls() async throws {
        let id=UUID()
        func study(_ q:String,_ rows:[String],pages:Range<Int>?=nil) async throws -> TrialContext {
            let engine=Research()
            try await engine.indexText(rows,id:id,embed:false)
            let seed=Evidence(book:id,page:0,quote:rows[0],scanned:false)
            return try await engine.trialContext(q,pool:[seed],within:[id],pages:pages)
        }
        let q="Did topical Atlas affect rash compared with intravenous Atlas?"
        let reverse="Did IV Atlas affect rash compared with topical Atlas?"
        let reported="Rash (primary outcome) was significantly more frequent among those with topical compared with intravenous Atlas (45% vs. 30%; P = 0.02)."
        let source=Evidence(book:id,page:0,quote:reported,scanned:false,offset:0,
                            origin:CitationOrigin(digest:"text",label:"1",section:"Results",method:"Text",boxes:[]))
        guard let frame=TrialComparison(q),let swapped=TrialComparison(reverse),
              frame.bind(reported) == .higher,swapped.bind(reported) == .lower,
              frame.bind(reported.replacing("topical compared",with:"topical Atlas compared")) == .higher,
              frame.bind(reported.replacing("more",with:"less").replacing("45%",with:"24%")) == .lower,
              let matcher=try TrialStatistics(swapped,glossary:nil),
              let record=matcher.attribute(reported,source:source,question:reverse),
              record.fields==[.init("intravenous","30%"),.init("topical","45%"),.init("Endpoint test","P = 0.02")]
        else { throw LocalError("Route, dose or treatment order was lost.") }
        let changes=[("45%","20%"),("45%","110%"),("45%","30%"),("0.02","0.05"),
                     ("0.02","0.0"),("Rash","Fever"),("topical","oral"),("intravenous","topical"),
                     ("Atlas","Vega"),("topical","topical Vega"),("topical","topical 5 mg"),
                     ("more","less"),("significantly ",""),("primary outcome","men only")]
        for (term,replacement) in changes {
            guard frame.bind(reported.replacing(term,with:replacement))==nil else {
                throw LocalError("Accepted a route mismatch: "+replacement)
            }
        }
        let combo="Did Atlas affect time for recovery after surgery compared with Atlas + Vega?"
        let allocation="The first group of 12 patients received 20 mg of Atlas, and the second group, 20 mg of Atlas with 2 mg of Vega."
        let event="In the Vega group, the onset of recovery after surgery was significantly shorter than Atlas group (p<0.01)."
        let saline="Did Atlas affect comfort score compared with normal saline?"
        let random="Participants were randomized to receive either Atlas (2 mg/kg) or 0.9% normal saline."
        let setup="Staff prepared syringes containing either Atlas 2 mg/kg (Atlas group) or 0.9% saline (placebo group)."
        let periods="The median comfort score was highest for placebo group at admission (5 [4-6]) and after therapy (4 [3-5]) which was significantly reduced by addition of Atlas (3 [2-4] and 2 [1-3]) (P = 0.04 and 0.002 respectively)."
        let tests="Did Memory training affect performance in delayed recall compared with control?"
        let arms="We used two groups (memory training group: MT and waiting list control group: WL)."
        let results="Performance improved on two tests (recall: MT (Mean = 3.8) vs. WL (Mean = 1.2), adjusted p = 0.01 and delayed recall MT (Mean = 3.2) vs. WL (Mean = 1.5), adjusted p = 0.03)."
        let crossover="Did short-term Atlas (A2) affect storage of dietary trace minerals (TM) compared with placebo?"
        let terms="Atlas (A2) was studied. We measured dietary trace minerals (TM)."
        let design="Participants were studied following 3 days of A2 (5 mg) and matching placebo in a random, cross-over design."
        let outcome="Short-term A2 increased appetite, but had no effect on uptake or storage of dietary TM."
        for (request,rows,detail) in [(combo,[allocation,event],"p<0.01"),
            (saline,[random,setup,periods],"0.002"),(tests,[arms,results],"adjusted p = 0.03"),
            (crossover,[terms,design,outcome],"TM")] {
            let context=try await study(request,rows)
            guard let path=context.cohorts.first,path.direct==nil,path.record.kind == .treatmentContext,
                  path.record.fields.contains(where:{ $0.value==detail }),
                  path.record.anchors.allSatisfy({ $0.source.literalRange != nil }),
                  try await study(request,rows,pages:1..<rows.count).cohorts.isEmpty else {
                throw LocalError("Treatment provenance: "+request)
            }
            let original=Finding(question:request,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:request,candidates:1,rank:nil,margin:nil,scores:nil,
                                      agreement:false,accepted:false,category:"Insufficient evidence")])
            let answer=try await PolarEvidence.annotate(original,candidates:[path.result],more:[],trials:context)
            guard answer.checks?.first?.cohort==path.record,answer.sources.isEmpty,answer.polarity==nil,
                  answer.checks?.first?.comparison==nil,answer.checks?.first?.accepted==false else {
                throw LocalError("Context escaped review: "+request)
            }
        }
        for (question,rows) in [(combo,[allocation.replacing("20 mg of Atlas with",with:"10 mg of Atlas with"),event]),
                                (combo,[allocation,"A third group received Vega alone.",event]),
                                (combo,[allocation,"A third group received a placebo.",event]),
                                (combo,[allocation,event.replacing("p<0.01",with:"p=0.20")]),
                                (saline,[random,setup.replacing("0.9%",with:"9%"),periods]),
                                (saline,[random,setup.replacing("2 mg",with:"3 mg"),periods]),
                                (saline,[random,setup,periods.replacing(" respectively",with:"")]),
                                (saline,[random,setup,periods.replacing("[4-6]",with:"[1-2]")]),
                                (saline,[random,setup,periods.replacing("[4-6]",with:"[4-6.0.0]")]),
                                (tests,[arms,"Other participants (music therapy group: MT) were included.",results]),
                                (tests,[arms,results.replacing("delayed recall",with:"immediate recall")]),
                                (tests,[arms,results.replacing("recall:",with:"delayed recall:")]),
                                (tests,[arms,results.replacing("MT (Mean = 3.2)",with:"WL (Mean = 3.2)")]),
                                (crossover,[terms,design,outcome.replacing("storage",with:"absorption")]),
                                (crossover,[terms,"Total mass (TM) was measured.",design,outcome])] {
            guard try await study(question,rows).cohorts.isEmpty else { throw LocalError("Unproven review: "+question) }
        }
        print("PASS route identity and reversal,",changes.count,"route vetoes, four contextual reviews and 15 unsafe associations")
        let literature="In the study by Li comparing Vega with other agents, there were three groups (18)."
        let onset="The onset time of pain after closing the incision was higher in the Atlas group than the Vega group."
        let reverseOnset="In the Vega group, the onset of pain after closing the incision was significantly longer than Atlas group (p<0.01)."
        let question=combo.replacing("recovery after surgery",with:"pain after closing the incision")
        let opposing=try await study(question,[allocation,onset,reverseOnset])
        guard opposing.opposingOnsets.count==2,
              try await study(question,[allocation,onset.replacing("higher",with:"lower"),reverseOnset]).opposingOnsets.isEmpty,
              try await study(question,[allocation,onset.replacing("closing",with:"opening"),reverseOnset]).opposingOnsets.isEmpty else {
            throw LocalError("Failed to distinguish conflicting from consistent time comparisons.")
        }
        let hypothesis="We hypothesized that Atlas (A2) would affect dietary trace minerals (TM)."
        guard let scoped=try await study(combo,[allocation,event,literature]).cohorts.first,
              scoped.direct==nil,scoped.record.kind == .treatmentContext,
              try await study(combo,[allocation,event,"In the study by Li we assigned our patients to three groups (18)."]).cohorts.isEmpty,
              try await study(crossover,[hypothesis,terms,design,outcome]).cohorts.first?.record.kind == .treatmentContext,
              try await study(crossover,[hypothesis,design,outcome]).cohorts.isEmpty else {
            throw LocalError("A hypothesis or another study determined current study assignment.")
        }
        try await componentControls()
    }

    private static func componentControls() async throws {
        let id=UUID()
        typealias Field=TrialReconstruction.Field
        func lookup(_ q:String,_ rows:[String],from:Int=0) async throws -> TrialContext {
            let engine=Research()
            try await engine.indexText(rows,id:id,embed:false)
            let seed=Evidence(book:id,page:from,quote:rows[from],scanned:false)
            return try await engine.trialContext(q,pool:[seed],within:[id],pages:from..<rows.count)
        }
        let q="Did Atlas group affect width and depth of lesions compared with Vega group?"
        let groups="Patients were randomized into two groups: (1) Atlas group; and (2) Vega group."
        let row="The depth (P = 0.13) and width (P = 0.42) of lesions were numerically lower in the Vega group, whereas no difference in location (P = 0.31) between the two groups was found."
        let active="Did Atlas and Vega affect mean volume (MV1) compared with placebo?"
        let metric="We measured mean volume in 1 second (MV1)."
        let methods="Participants received one of three treatments: one inhalation of Atlas 10 mg, two inhalations of Vega 5 mg or placebo."
        let mixed="Significant decreases in discomfort were observed for Atlas and Vega (p = 0.02 and p = 0.03, respectively, versus placebo), with increases in MV1 (both active treatments p < 0.01 versus placebo)."
        let valid:[(String,[String],[Field])]=[
            (q,[groups,row],[Field("Endpoint 1","depth"),Field("Test 1","P = 0.13"),
                Field("Endpoint 2","width"),Field("Test 2","P = 0.42"),Field("Reported group","Vega group")]),
            (active,[methods,metric,mixed],[Field("First active arm","Atlas"),Field("Second active arm","Vega"),
                Field("Endpoint","MV1"),Field("Both active treatments","p < 0.01")])]
        for (question,rows,fields) in valid {
            let context=try await lookup(question,rows)
            guard context.cohorts.count==1,let path=context.cohorts.first,path.direct==nil,
                  path.record.kind == .componentTests,Array(path.record.fields.dropLast())==fields,
                  path.sources.allSatisfy({ $0.literalRange != nil }),
                  try await lookup(question,rows,from:1).cohorts.isEmpty else {
                throw LocalError("Mispaired component fields: "+question)
            }
            let first=Finding(question:question,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:question,candidates:1,rank:nil,margin:nil,scores:nil,
                                      agreement:false,accepted:false,category:"Insufficient evidence")])
            let result=try await PolarEvidence.annotate(first,candidates:[path.result],more:[],trials:context)
            guard result.answer==first.answer,result.polarity==nil,result.sources.isEmpty,
                  result.checks?.first?.cohort==path.record,result.checks?.first?.accepted==false,
                  result.checks?.first?.comparison==nil else { throw LocalError("Component review voted or disappeared: "+question) }
        }
        let invalid:[(String,[String])]=[
            (q,[groups,row.replacing("depth",with:"width")]),(q,[groups,row.replacing("width",with:"length")]),
            (q,[groups,row.replacing("0.13",with:"1.3")]),(q,[groups,row.replacing("location",with:"depth")]),
            (q,[groups,row.replacing(" (P = 0.42)",with:"")]),(q,[groups,row.replacing("Vega",with:"Orion")]),
            (q,[groups,row,row.replacing("0.13",with:"0.02")]),(q,[groups,row.replacing("lesions",with:"scars")]),
            (active,[methods,metric,mixed.replacing("both active",with:"one of the active")]),
            (active,[methods,metric,mixed.replacing("MV1",with:"MV2")]),
            (active,[methods,metric,mixed.replacing("and Vega",with:"and Atlas")]),
            (active,[methods,metric,"We recorded minimum velocity in 1 second (MV1).",mixed]),
            (active,[methods,metric,mixed.replacing("versus placebo",with:"versus Orion")]),
            (active,[methods,mixed])]
        for (index,fixture) in invalid.enumerated() {
            guard try await lookup(fixture.0,fixture.1).cohorts.isEmpty else { throw LocalError("Unbound component \(index): "+fixture.0) }
        }
        let ranked="Did active bilateral stimulation affect muscle displacement compared with sham stimulation?"
        let design="Participants attended two separate test sessions to compare sham and active bilateral stimulation on balance."
        let label="Measurements were taken from the muscle (MS)."
        let key="For 4 of the 8 movement parameters, there was a significant main effect of stimulation (sham 0 vs active 1)."
        let list="For these 4 movement parameters, the effect of stimulation, determined by effect size, was largest for velocity, followed by power, MS displacement and acceleration."
        guard let path=try await lookup(ranked,[design,label,key+" "+list]).cohorts.first,
              path.direct==nil,path.record.kind == .rankedOutcome,path.record.endpoint=="MS displacement",
              path.record.anchors.count==4,
              try await lookup(ranked,[design,key+" "+list]).cohorts.isEmpty,
              try await lookup(ranked,[design,label,key,list]).cohorts.isEmpty,
              try await lookup(ranked,[design,label,key+" "+list.replacing("4 movement",with:"3 movement")]).cohorts.isEmpty,
              try await lookup(ranked,[design,label,key+" "+list.replacing("MS displacement",with:"MS velocity")]).cohorts.isEmpty
        else { throw LocalError("Detached effect ranking or incorrect group coding.") }
        print("PASS current study scope, alias qualification, ranking boundaries, component reviews and",invalid.count,"component vetoes")
    }

    private static func studyScopeControls() async throws {
        let question="Did Atlas affect recall among women during the randomized phase compared with Vega?"
        let sentence="Among women during the randomized phase, recall was significantly higher in Atlas than in Vega (P = 0.02)."
        let change="Did Atlas affect mean change in pain from baseline compared with Vega?"
        let deltas="Mean change in pain from baseline was -4 in Atlas (within-group P = 0.001) and -2 in Vega (within-group P = 0.12)"
        let explicit=deltas+"; the between-group difference in change was significantly lower in Atlas than in Vega (P = 0.03)."
        let null=deltas+"; the between-group difference in change was not significant (P = 0.3)."
        let reverse="Did Vega affect mean change in pain from baseline compared with Atlas?"
        guard let scope=TrialComparison(question),let frame=TrialComparison(change),
              scope.bind(sentence) == .higher,frame.bind(explicit) == .lower,
              TrialComparison(reverse)?.bind(explicit) == .higher,
              frame.bind(null) == .notSignificant,TrialComparison(reverse)?.bind(null) == .notSignificant,
              frame.bind(deltas+".")==nil,frame.bind(null.replacing("0.3",with:"0.02"))==nil,
              TrialComparison("Did Atlas affect recall compared with Vega?")?.bind(sentence)==nil,
              frame.observations("Results were restricted to older adults. "+explicit).allSatisfy({ $0.direction==nil })
        else { throw LocalError("Lost scope or confused within-arm and between-arm tests.") }
        for edit in [("women","men"),("women","older women"),("women","adults"),
                     ("randomized phase","open-label extension"),("randomized phase","washout period"),
                     (" during the randomized phase",""),("Among women ",""),("recall","delayed recall"),
                     ("P = 0.02","P = 0.5"),("randomized phase","randomized phase only")] {
            guard scope.bind(sentence.replacing(edit.0,with:edit.1))==nil else { throw LocalError("Transferred scope: "+edit.1) }
        }
        for edit in [("lower","higher"),("0.03","0.3"),("-4","-1"),("-2","-4"),
                     ("0.001","1.02"),("lower in Atlas","lower in Vega"),("than in Vega","than in Orion"),
                     ("between-group","within-group"),("in pain","in pain severity"),("from baseline","at baseline")] {
            guard frame.bind(explicit.replacing(edit.0,with:edit.1))==nil else { throw LocalError("Transferred change: "+edit.1) }
        }
        let id=UUID()
        func context(_ q:String,_ rows:[String],from:Int=0) async throws -> TrialContext {
            let engine=Research()
            try await engine.indexText(rows,id:id,embed:false)
            let seed=Evidence(book:id,page:from,quote:rows[from],scanned:false)
            return try await engine.trialContext(q,pool:[seed],within:[id],pages:from..<rows.count)
        }
        let groups="Did Atlas affect absolute event reduction compared with Vega?"
        let strata="In older adults the absolute event reduction between Atlas and Vega was 16% (P = 0.01), whereas in younger adults this was 8% (P = 0.04)."
        let plain="Did Atlas affect pain compared with Vega?"
        let within="Pain decreased from baseline in Atlas (p < 0.01) and in Vega (p = 0.3)."
        let phases="Did activity training (AT) affect recall compared with usual care (UC)?"
        let definitions="The trial compared activity training (AT) with usual care (UC)."
        let setup="Participants were randomized to AT or UC."
        let main="Compared with those randomized to UC, AT participants reported a 12% improvement in speed (MD 4; P = 0.01), and a 21% improvement in recall (MD 6; P = 0.02)."
        let later="UC participants who elected to try AT for 30 days after the main study reported improvements in cognition for speed and recall (32% and 41%, respectively)."
        let time="Did Atlas (A) affect time to relapse within 24&nbsp;h compared with Vega (V)?"
        let keys="The treatments were Atlas (A) or Vega (V)."
        let dose="Participants were randomized to A 5 mg or V 5 mg."
        let window="Time to relapse within 24 h was better for A especially between 2 and 6 h (p < 0.05)."
        typealias Kind=TrialReconstruction.Kind
        let cases:[(String,[String],Kind,[String])]=[
            (groups,[strata],.strata,["older adults","16%","P = 0.01","younger adults","8%","P = 0.04"]),
            (plain,[within],.withinArms,["Atlas","p < 0.01","Vega","p = 0.3"]),
            (phases,[definitions,setup,main+" "+later],.studyPhases,["21%","P = 0.02","30 days","41%"]),
            (time,[keys,dose,window],.timeWindows,["within 24 h","A","between 2 and 6 h","p < 0.05"])]
        for (q,rows,kind,fields) in cases {
            let trial=try await context(q,rows)
            guard let record=trial.studyReviews.first,record.kind==kind,record.fields.map(\.value)==fields,
                  record.anchors.allSatisfy({ $0.source.literalRange != nil }) else {
                throw LocalError("Missing or mismatched study scope: "+q)
            }
            if rows.count>1,try await !context(q,rows,from:1).studyReviews.isEmpty { throw LocalError("Retained clipped definition.") }
            let original=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:q,candidates:1,rank:nil,margin:nil,scores:nil,
                                      agreement:false,accepted:false,category:"Insufficient evidence")])
            let result=try await PolarEvidence.annotate(original,candidates:[record.anchors.last!.source],more:[],trials:trial)
            let saved=try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(result))
            guard saved.sources.isEmpty,saved.polarity==nil,saved.checks?.first?.accepted==false,
                  saved.checks?.first?.comparison==nil,saved.checks?.first?.studyScope==record,saved.references(id) else {
                throw LocalError("Lost or promoted study review: "+q)
            }
        }
        let bad:[(String,[String])]=[
            (groups,[strata.replacing("younger",with:"older")]),(groups,[strata.replacing("16%",with:"160%")]),
            (groups,[strata.replacing("absolute",with:"relative")]),(groups,[strata,strata.replacing("16%",with:"15%")]),
            (plain,[within.replacing("Vega",with:"Orion")]),(plain,[within.replacing("p = 0.3",with:"p = 1.3")]),
            (phases,[definitions,setup,main,later]),(phases,[definitions,setup,main+" "+later.replacing("UC",with:"AT")]),
            (phases,[definitions,setup,main+" "+later.replacing("speed and recall",with:"recall and speed")]),
            (phases,[definitions,setup,main+" "+later.replacing(", respectively",with:"")]),
            (phases,[definitions,setup,main.replacing("; P = 0.01",with:"")+" "+later]),
            (phases,[definitions,setup,main.replacing("; P = 0.02",with:"")+" "+later]),
            (groups,[strata.replacing("younger adults",with:"elderly")]),
            (time,[keys,dose,window.replacing("6 h",with:"26 h")]),(time,[keys,dose,window.replacing("2 and 6",with:"6 and 2")]),
            (time,[keys,dose.replacing("V 5",with:"V 10"),window]),(time,[keys,dose,window.replacing("24 h",with:"48 h")])]
        for (index,row) in bad.enumerated() {
            guard try await context(row.0,row.1).studyReviews.isEmpty else { throw LocalError("Unsafe scope review \(index)") }
        }
        print("PASS population and phase binding, signed change in both orders, 20 scope exclusions, four saved reviews and",bad.count,"unsafe links")
        try await scopeInferenceControls()
    }

    private static func scopeInferenceControls() async throws {
        let scoped="Among younger adults, response was significantly higher in Atlas than in Vega (P = 0.02)."
        let timed="During the randomized phase, response was significantly higher in Atlas than in Vega (P = 0.02)."
        let two="Among men during the randomized phase, response was significantly lower in Vega than in Atlas (P = 0.01)."
        let delta="Mean change in pain from baseline was -4 in Atlas (within-group P = 0.001) and -2 in Vega (within-group P = 0.12)"
        let signed=delta+"; the between-group difference in change was significantly lower in Atlas than in Vega (P = 0.03)."
        let null=delta+"; the between-group difference in change was not significant (P = 0.3)."
        let metric="mean change in pain from baseline"
        let checks:[(String,String,String)]=[
            ("response among younger adults",scoped,"higher"),("response during the randomized phase",timed,"higher"),
            ("response among men during the randomized phase",two,"higher"),(metric,signed,"lower"),(metric,null,"notSignificant"),
            ("response",scoped,"-"),("response among older adults",scoped,"-"),("response during the open-label phase",timed,"-"),
            ("response among women during the randomized phase",two,"-"),("response among men during follow-up",two,"-"),
            (metric,delta+".","-"),(metric,signed.replacing("lower",with:"higher"),"-"),(metric,null.replacing("0.3",with:"0.03"),"-"),
            (metric,"These results were restricted to men. "+signed,"-")]
        var verified=0,withheld=0
        for (ix,test) in checks.enumerated() {
            let (outcome,text,want)=test,id=UUID()
            let q="Did Atlas affect "+outcome+" compared with Vega?"
            let engine=Research()
            try await engine.indexText([text],id:id,embed:false)
            let source=Evidence(book:id,page:0,quote:text,scanned:false,offset:0,
                origin:CitationOrigin(digest:id.uuidString,label:"1",section:"Body",method:"Text",boxes:[]))
            let t=try await engine.trialContext(q,pool:[source],within:[id],pages:nil)
            let original=Finding(question:q,scope:"Study",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:q,candidates:1,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false,category:"Insufficient evidence")])
            let result=try await PolarEvidence.annotate(original,candidates:[source],more:[],trials:t)
            let actual=result.checks?.first?.comparison?.direction.rawValue ?? "-"
            if want=="-" {
                guard actual=="-",result.sources.isEmpty,result.polarity==nil else {
                    throw LocalError("Scope mismatch reached an answer: \(ix)")
                }
                withheld+=1
            } else if actual=="-" {
                // A null report must still clear raw contradiction and
                // negation gates. Never label an abstention as correct.
                guard want=="notSignificant",result.sources.isEmpty,result.polarity==nil,
                      result.passageTrace?.first?.outcome=="threshold" else {
                    throw LocalError("Lost scoped comparison: \(ix)")
                }
            } else {
                guard actual==want,result.sources.count==1,result.sources.first?.answerSpan==text else {
                    throw LocalError("Wrong scoped result or source: \(ix)")
                }
                verified+=1
            }
        }
        print("Scope inference:",verified,"/ 5 comparisons with exact source,",withheld,"/ 9 required abstentions")
    }

    private static func scopeControls() async throws {
        let id=UUID()
        func study(_ question:String,_ lines:[String],pages:Range<Int>?=nil) async throws -> TrialContext {
            let engine=Research()
            try await engine.indexText(lines,id:id,embed:false)
            let seed=Evidence(book:id,page:0,quote:lines[0],scanned:false)
            return try await engine.trialContext(question,pool:[seed],within:[id],pages:pages)
        }
        let q="Did Atlas affect mean change from baseline in recall at week 8 in the ITT population compared with Vega?"
        let statement="In the intention-to-treat population, mean change in recall from baseline at 8 weeks was significantly higher in Atlas than in Vega."
        guard let frame=TrialComparison(q),frame.bind(statement) == .higher,
              frame.bind("Mean change in recall from baseline at 8 weeks (ITT) was significantly lower in Atlas than in Vega.") == .lower,
              TrialComparison(q.replacing("ITT",with:"mITT"))?.bind(statement.replacing("intention",with:"modified intent")) == .higher,
              TrialComparison(q.replacing("ITT",with:"PP"))?.bind(statement.replacing("intention-to-treat",with:"per protocol")) == .higher,
              TrialComparison("Did Atlas affect median time to first relapse compared with Vega?")?.bind(
                "Median time until first relapse was significantly lower in Vega than in Atlas.") == .higher
        else { throw LocalError("Lost endpoint, analysis population or visit.") }
        let mutations=[
            ("intention-to-treat","modified intention-to-treat"),("intention-to-treat","per protocol"),
            ("intention-to-treat","safety"),("intention-to-treat","ITT and PP"),
            ("In the intention-to-treat population, ",""),("8 weeks","4 weeks"),("at 8 weeks","by 8 weeks"),
            ("mean change","median change"),("mean change","relative change"),(" from baseline",""),
            ("recall","delayed recall"),("recall","recall or memory"),("significantly higher","higher"),
            ("Atlas","Atlas and Orion"),("Vega","Orion"),("Vega","Vega in PP")
        ]
        for (token,replacement) in mutations {
            guard frame.bind(statement.replacing(token,with:replacement))==nil else {
                throw LocalError("Transferred analysis or endpoint: "+replacement)
            }
        }
        let pair="Did Atlas affect recall compared with Vega?"
        let allocation="Participants were randomized to Vega (group 1), Orion (group 2), or Atlas (group 3)."
        let finding="Recall was significantly lower in group 1 than in group 3."
        func observations(_ lines:[String]) async throws -> [TrialComparison.Observation] {
            let context=try await study(pair,lines)
            guard let request=TrialComparison(pair) else { throw LocalError("Invalid trial.") }
            return context.results.flatMap { row in
                request.observations(row.quote,source:row,glossary:context.glossaries[id])
            }.filter { $0.direction != nil }
        }
        let votes=try await observations([allocation,finding])
        guard votes.map(\.direction)==[.higher],votes.first?.definitions.compactMap(\.answerSpan)==[allocation],
              try await observations([allocation,finding.replacing("lower",with:"higher")]).map(\.direction)==[.lower]
        else { throw LocalError("Multi-arm comparison lost explicit pair or direction.") }
        for lines in [[allocation,finding.replacing("group 1",with:"group 2")],
                      [allocation,finding.replacing("group 3",with:"groups 2 and 3")],
                      [allocation.replacing("group 2",with:"group 1"),finding],
                      [allocation.replacing("Orion",with:"Atlas"),finding],
                      [allocation,"Group 3 received Orion.",finding],
                      [allocation,"Recall differed significantly among the three groups."]] {
            guard try await observations(lines).isEmpty else { throw LocalError("Ambiguous arm: "+lines.joined()) }
        }
        let joint="Did Alpha group and Beta group affect changes in recall at 1 hour compared with Control group?"
        let setup="Participants were allocated into three groups: control group (CG), alpha group (AG) and beta group (BG)."
        let pooled="The change in recall in the BG and AG at 1 hour was not significantly different from the CG."
        let scoped="Did Atlas (AT) affect recall at week 8 in ITT (patients with asthma) compared with Vega (VG)?"
        let names="We report a comparison of Atlas (AT) and Vega (VG) in patients with asthma."
        let mixed="AT was noninferior in the PP population and superior in the intention-to-treat population to VG for recall at week 8."
        let groups="Patients with dyslexia (Atlas group) were compared with controls (Vega group)."
        let list="Attention, recall, and memory showed no differences between the two groups."
        for (question,context,result,kind) in [(joint,setup,pooled,TrialReconstruction.Kind.grouped),
                (scoped,names,mixed,.qualified),(pair.replacing("Atlas",with:"Atlas group").replacing("Vega",with:"Vega group"),groups,list,.listed)] {
            let studyContext=try await study(question,[context,result])
            guard let path=studyContext.cohorts.first,path.direct==nil,path.record.kind==kind,
                  path.record.anchors.map(\.source.answerSpan)==[context,result],
                  path.record.anchors.allSatisfy({ $0.source.literalRange != nil }),
                  try await study(question,[context,result],pages:1..<2).cohorts.isEmpty,
                  try await study(question,[context,result,result]).cohorts.isEmpty else {
                throw LocalError("Lost review scope: "+question)
            }
            if kind == .qualified,!path.record.fields.contains(.init("Analysis statement","superior in the intention-to-treat population")) {
                throw LocalError("Assigned noninferiority across populations.")
            }
        }
        guard try await study(joint,[setup,pooled.replacing("BG",with:"CG")]).cohorts.isEmpty,
              try await study(joint,[setup,pooled.replacing("1 hour",with:"2 hours")]).cohorts.isEmpty,
              try await study(joint,[setup,"Alternate group (AG) was included.",pooled]).cohorts.isEmpty,
              try await study(scoped,[names,mixed.replacing("PP",with:"ITT")]).cohorts.isEmpty,
              try await study(scoped,[names,mixed.replacing("week 8",with:"week 6")]).cohorts.isEmpty,
              try await study(scoped,[names.replacing("asthma",with:"diabetes"),mixed]).cohorts.isEmpty
        else { throw LocalError("Crossed population, treatment or visit.") }
        print("PASS endpoint decomposition, population isolation, multi-arm order and anchored grouped reviews")
        let armQuery="Did Amber Therapy affect mean recall compared with placebo?"
        let term="Amber Therapy (AT) was evaluated."
        let assignment="Patients with asthma were randomized to receive either placebo (control group, n = 72) or AT (trial group, n = 70) for 6 weeks."
        let report="The average recall, attention, and memory in the control group were all significantly lower than those in the trial group."
        let armRows=[term,assignment,report]
        let criterion="Did clinical response (≤5 mg/l) after treatment affect improvement in the Cognitive Response Scale (CRS) score compared with no clinical response (>5 mg/l) after treatment?"
        let scale="The questionnaire was the Cognitive Response Scale (CRS)."
        let definition="Patients were classified as responders (≤5 mg/l) or non-responders (>5 mg/l) based on their clinical response after treatment."
        let comparison="Participants with a clinical response (≤5 mg/l) showed greater improvement in CRS scores from baseline than those who did not have a clinical response (>5 mg/l)."
        let populations=[scale,definition,comparison]
        let regimenA="Group A received 10 mg of Atlas, followed by 5 mg of Orion for 3 days."
        let regimenB="Group B received 5 mg of Orion, followed by 10 mg of Atlas for 3 days."
        let long="Did \(regimenA) affect recall compared with \(regimenB)?"
        let arms="The recall of group B was slightly higher than group A (P < 0.05) and both were higher than group C."
        let schedules=[regimenA+" "+regimenB,arms]
        for (question,rows) in [(armQuery,armRows),(criterion,populations),(long,schedules)] {
            let ctx=try await study(question,rows)
            guard let path=ctx.cohorts.first,path.direct==nil,path.record.kind == .entityContext,
                  path.record.anchors.count==3,path.record.anchors.last?.source.answerSpan==rows.last,
                  path.record.anchors.allSatisfy({ $0.source.literalRange != nil }),
                  try await study(question,rows,pages:1..<rows.count).cohorts.isEmpty else {
                throw LocalError("Incomplete entity provenance: "+question)
            }
            let candidate=path.result
            let first=Finding(question:question,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:question,candidates:1,rank:nil,margin:nil,scores:nil,
                                      agreement:false,accepted:false,category:"Insufficient evidence")])
            let answer=try await PolarEvidence.annotate(first,candidates:[candidate],more:[],trials:ctx)
            guard answer.checks?.first?.cohort==path.record,answer.sources.isEmpty,answer.polarity==nil,
                  answer.checks?.first?.comparison==nil,answer.checks?.first?.accepted==false else {
                throw LocalError("Context preflight or review isolation failed: "+question)
            }
        }
        let perturbations=[
            (armQuery,armRows,"trial group","control group"),(armQuery,armRows,"asthma","asthma subgroup"),
            (armQuery,armRows,"all significantly","possibly"),(armQuery,armRows,"average recall","delayed recall"),
            (criterion,populations,"Cognitive Response Scale","Cardiac Response Scale"),
            (criterion,populations,"(>5 mg/l)","(≥5 mg/l)"),(criterion,populations,"(≤5 mg/l)","(≤5 mg/dl)"),
            (criterion,populations,"from baseline","at baseline"),(criterion,populations,"clinical response","other response"),
            (long,schedules,"10 mg","11 mg"),(long,schedules,"3 days","4 days"),(long,schedules,"than group A","than group C")
        ]
        for (question,rows,token,other) in perturbations {
            let mutated=rows.map { $0.replacing(token,with:other) }
            guard mutated != rows,try await study(question,mutated).cohorts.isEmpty else {
                throw LocalError("Entity context crossed "+token)
            }
        }
        guard try await study(criterion,populations+["Cardiac Response Scale (CRS) was assessed."]).cohorts.isEmpty,
              try await study(armQuery,armRows+["The trial group received placebo."]).cohorts.isEmpty,
              try await study(long,schedules+["Group A received another treatment."]).cohorts.isEmpty,
              let direct=TrialComparison(pair),
              direct.bind("Recall in Vega was significantly lower than that in Atlas.") == .higher,
              direct.bind("Recall in Vega was lower than that in Atlas.")==nil,
              direct.bind("Recall in Vega was significantly lower than that in Orion.")==nil,
              direct.bind("Recall in Vega was significantly lower than that in Atlas (P = 0.38).")==nil
        else { throw LocalError("Conflicting entities or unconfirmed treatment effect.") }
        print("PASS entity preflight, allocation and subgroup definitions, ordered regimens and",perturbations.count,"unsafe substitutions")
        let coordinated="Atlas had significantly higher recall and significantly lower accuracy than Vega."
        guard direct.bind(coordinated) == .higher,
              TrialComparison(pair.replacing("recall",with:"accuracy"))?.bind(coordinated) == .lower,
              direct.bind(coordinated.replacing("significantly lower",with:"lower"))==nil,
              direct.bind(coordinated.replacing("accuracy",with:"recall"))==nil,
              direct.bind(coordinated.replacing("accuracy",with:"accuracy among women"))==nil,
              direct.bind(coordinated.replacing("Atlas",with:"Orion"))==nil else {
            throw LocalError("Crossed measurement predicate.")
        }
        let abbreviated="Did Alpha Beta Therapy affect recall compared with Gamma Delta Therapy?"
        let definitions="Alpha Beta Therapy (AB-T) and Gamma Delta Therapy (GD-T) were evaluated."
        let comparisonText="Recall was significantly higher in GD-T than in AB-T."
        let aliasStudy=try await study(abbreviated,[definitions,comparisonText])
        let ambiguous=try await study(abbreviated,[definitions,"Alternate Beta Therapy (AB-T) was also used.",comparisonText])
        guard let aliasFrame=TrialComparison(abbreviated),let observation=aliasStudy.results.first,
              let expanded=aliasStudy.glossaries[id]?.expand(comparisonText,in:observation),
              aliasFrame.bind(expanded.0) == .lower,expanded.1.compactMap(\.answerSpan)==[definitions],
              ambiguous.results.allSatisfy({ row in
                  aliasFrame.observations(row.quote,source:row,glossary:ambiguous.glossaries[id]).allSatisfy { $0.direction==nil }
              }),aliasStudy.glossaries[id]?.expand("ABT versus GDT.",in:observation)==nil else {
            throw LocalError("Hyphenated treatment key lost or ambiguous.")
        }
        let endpointQ="Did Atlas affect ABC score compared with Vega?"
        let corroboration="In the Atlas arm, recall was lower, ABC score higher, and accuracy lower compared with Vega."
        let mixedTest="Recall was lower on Atlas than on Vega by 3 mmHg (P < 0.001) as was accuracy (4 mg/dL; P = 0.63), while ABC was higher (2 mg/dL; P = 0.02)."
        let abbreviatedQ="Did Intensive rehabilitation affect cases of delayed recovery compared with Routine physical therapy?"
        let allocationText="Patients were randomized to receive intensive rehabilitation or routine physical therapy."
        let keyText="Delayed recovery (DR) was monitored."
        let nullText="There was no significant difference in the number of cases of DR diagnosed between the intensive and routine treatment groups (10% [1/10] vs. 20% [2/10]; p = 0.48)"
        for (request,lines,expected) in [(endpointQ,[corroboration,mixedTest],"P = 0.02"),
                  (abbreviatedQ,[keyText,allocationText,nullText+" (","Figure 2","). Patient follow-up continued."],"p = 0.48")] {
            let match=try await study(request,lines)
            guard let path=match.cohorts.first,path.direct==nil,path.record.kind == .scopedContrast,
                  path.record.fields.contains(.init("Endpoint test",expected)),
                  path.record.anchors.allSatisfy({ $0.source.literalRange != nil }),
                  path.result.quote==(request==endpointQ ? mixedTest : nullText) else {
                throw LocalError("Failed local test: "+request)
            }
        }
        for changed in [corroboration.replacing("score higher",with:"score lower"),
                        corroboration.replacing("Atlas",with:"Orion"),corroboration.replacing("ABC score",with:"ABC index")] {
            guard try await study(endpointQ,[changed,mixedTest]).cohorts.isEmpty else { throw LocalError("Wrong endpoint context.") }
        }
        for changed in [nullText.replacing("1/10",with:"2/10"),nullText.replacing("0.48",with:"0.04"),
                        nullText.replacing("routine",with:"another"),nullText.replacing("DR",with:"XR")] {
            guard try await study(abbreviatedQ,[keyText,allocationText,changed+"."]).cohorts.isEmpty else {
                throw LocalError("Mismatched test, denominator or name.")
            }
        }
        guard try await study(abbreviatedQ,[keyText,allocationText,nullText+" (","unrelated","). Other."]).cohorts.isEmpty,
              try await study(abbreviatedQ,[keyText,allocationText,nullText+" (","Figure 2","). Other."],pages:0..<4).cohorts.isEmpty
        else { throw LocalError("Unproven figure citation boundary.") }
        print("PASS hyphenated arms, shared pairs, distinct predicates, endpoint tests and figure boundaries")
    }

    private static func reconstructionControls() async throws {
        let id=UUID()
        func source(_ text:String,_ start:Int=0,_ digest:String="v1",_ page:Int=0,_ scanned:Bool=false) -> Evidence {
            Evidence(book:id,page:page,quote:text,scanned:scanned,offset:start,
                origin:CitationOrigin(digest:digest,label:"I",section:"Body",method:"Text",boxes:[]))
        }
        var count=0
        func expect(_ q:String,_ sources:[Evidence],_ expected:TrialReconstruction.Kind?) throws {
            guard let frame=TrialComparison(q) else { throw LocalError("Invalid trial question.") }
            let result=try TrialReconstruction.build(frame,question:q,from:sources)
            guard result?.kind==expected else { throw LocalError("Reconstruction mismatch: "+q+" "+String(describing:expected)) }
            if let record=result {
                let data=try JSONEncoder().encode(record)
                guard try JSONDecoder().decode(TrialReconstruction.self,from:data)==record,
                      record.anchors.allSatisfy({ $0.source.literalRange != nil }) else {
                    throw LocalError("Lost reconstruction anchors.")
                }
            }
            count+=1
        }
        let q="Did Atlas affect recall compared with Vega?"
        let h="Study \u{1f4d6} Variable Atlas Vega Recall 24 (22, 26) b,2 "
        let t="15 (12, 18) a All values are mean (95% CI); b Significant difference from Vega group (paired test): (1 p < 0.001, 2 p < 0.05)."
        let off=h.utf16.count
        try expect(q,[source(h),source(t,off)],.table)
        try expect(q,[source(h),source(t,off+1)],nil)
        try expect(q,[source(h),source(t,off,"v2")],nil)
        try expect(q,[source(h),source(t,off,"v1",1)],nil)
        try expect(q,[source(h),source(t,off,"v1",0,true)],nil)
        try expect(q,[source(h+t.replacing("2 p",with:"3 p"))],nil)
        try expect(q,[source(h+t.replacing("2 p",with:"1 p"))],nil)
        try expect(q,[source(h.replacing("Atlas Vega",with:"Vega Atlas")+t)],nil)
        let dose="Did Atlas 10 mg affect response index (RI) at Week 8 compared with Vega?"
        let assignment="Subjects were randomized to receive either Atlas 10 mg or Vega. "
        let pair="Mean RI at Week 8 was 30 ± 3 kg for Atlas and 22 ± 2 kg for Vega, a difference of 8 kg (P < 0.05)."
        try expect(dose,[source(assignment+pair)],.pairedMeasurements)
        try expect(dose,[source(assignment+pair.replacing("22 ± 2 kg",with:"22 ± 2 g"))],nil)
        try expect(dose,[source(assignment+pair.replacing("Week 8",with:"Week 3"))],nil)
        try expect(dose,[source(assignment.replacing("10 mg",with:"110 mg")+pair)],nil)
        try expect(dose,[source(assignment+"Other doses were also tested. "+pair)],nil)
        let labelled="Recall was 17% in Vega and 28% in Atlas (p = 0.03)."
        try expect(q,[source(labelled)],.pairedMeasurements)
        try expect(q,[source(labelled.replacing("Atlas",with:"Vega"))],nil)
        try expect(q,[source(labelled.replacing("28%",with:"28 kg"))],nil)
        try expect(q,[source(labelled.replacing("Recall",with:"Recall at week 8"))],nil)
        try expect(q,[source("We hypothesized that "+labelled)],nil)
        try expect(q,[source("Recall increased in both groups, with significantly greater increases in delayed values in the Atlas versus Vega group.")],.subset)
        try expect(q,[source("Between the Vega and Atlas eras we observed a shift. Recall increased in the Atlas group (8% vs. 12%, p = 0.01).")],.unordered)
        let proxy="Participants in the Vega needed more time to reach the recall criterion than in the Atlas."
        try expect(q,[source(proxy)],.proxy)
        try expect(q,[source(proxy.replacing("Vega",with:"Orion"))],nil)
        let exposure="Did Atlas exposure affect concentration of Z compared with Vega exposure?"
        let interaction="The mean concentration of Z was comparable at baseline (Vega and Atlas at time = 0 min, P = 0.51) but decreased sharply during Atlas conditions compared with Vega (ANOVA interaction P < 0.02)."
        try expect(exposure,[source(interaction)],.interaction)
        try expect(exposure,[source(interaction.replacing("interaction",with:"baseline"))],nil)
        let listed="A significant improvement in Atlas over Vega included several skills, including recall, speed and accuracy."
        let null="In this study recall was not significantly different between Vega and Atlas (p = 0.42)."
        let strata="Recall was higher in Atlas than in Vega (P = 0.03 in adults, P = 0.21 in adolescents)."
        try expect(q,[source(listed)],.listed)
        try expect(q,[source(null)],.reportedContrast)
        try expect(q,[source(strata)],.qualified)
        try expect(q,[source(strata.replacing("Vega",with:"VegaPlus"))],nil)
        try expect(q,[source(strata.replacing("Vega",with:"non-Vega"))],nil)
        try expect(q,[source(strata.replacing("Recall",with:"Balance"))],nil)
        try expect(q,[source(null.replacing("Vega",with:"Atlas"))],nil)
        try expect(q,[source("We hypothesized that recall was higher in Atlas than in Vega.")],nil)
        try expect(q,[source(null,0,"v1",0,true)],nil)
        try expect("Did Atlas affect recall at week 6 compared with Vega?",[source(null)],nil)
        try expect("Did Atlas affect recall compared with Atlas Plus?",
                   [source("Recall was higher with Atlas Plus than with placebo.")],nil)
        guard let negative=TrialComparison(q),
              let unaltered=try TrialReconstruction.build(negative,question:q,from:[source(null)]),
              unaltered.fields.last?.value==null,unaltered.anchors.first?.source.answerSpan==null else {
            throw LocalError("Lost negation or test context.")
        }
        let direction="Recall was 35% in Atlas and 21% in Vega, significantly higher in Atlas than in Vega."
        guard let frame=TrialComparison(q),frame.bind(direction) == .higher,
              frame.bind(direction.replacing("higher",with:"lower"))==nil,
              frame.bind(direction.replacing("Atlas than in Vega",with:"Vega than in Atlas"))==nil,
              frame.bind(direction.replacing("35%",with:"135%"))==nil,
              frame.bind(direction.replacing("significantly",with:"not significantly"))==nil else {
            throw LocalError("Unsubstantiated numeric direction.")
        }
        let initial=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:q,candidates:1,rank:nil,margin:nil,scores:nil,
                                  agreement:false,accepted:false,category:"Insufficient evidence")])
        let result=try await PolarEvidence.annotate(initial,candidates:[source(proxy)],more:[])
        guard result.sources.isEmpty,result.polarity==nil,result.checks?.first?.comparison==nil,
              result.checks?.first?.reconstruction?.kind == .proxy,result.references(id) else {
            throw LocalError("Proxy was lost or became an answer.")
        }
        print("PASS",count,"structured evidence checks, 5 direction checks and end-to-end proxy abstention")
    }

    private static func screeningControls() async throws {
        let q="Did Atlas affect recall compared with Vega?"
        guard let frame=TrialComparison(q) else { throw LocalError("No trial frame.") }
        let cases:[(String,TrialComparison.Direction?)]=[
            ("There was no statistically significant difference between Vega and Atlas in recall.",.notSignificant),
            ("The difference in recall between Atlas and Vega was not statistically significant.",.notSignificant),
            ("Atlas and Vega did not significantly differ in recall.",.notSignificant),
            ("In Vega, recall was significantly higher than in Atlas.",.lower),
            ("Vega exhibited a significantly lower recall than Atlas.",.higher),
            ("Recall was lower in Vega than in Atlas. The difference was statistically significant.",.higher),
            ("Recall was higher in Vega than in Atlas. This difference was not significant.",.notSignificant),
            ("Recall was 35% in Vega and 21% in Atlas. The difference was not statistically significant.",.notSignificant),
            ("Recall was 35% in Vega and 21% in Atlas. The difference was significant.",nil),
            ("Recall was higher in Vega than in Atlas. The difference in weight was significant.",nil),
            ("Recall was higher in Vega than in Atlas.\nThe difference was significant.",nil),
            ("Recall was higher in Vega than in Atlas. This difference may be significant.",nil),
            ("Recall was higher in Vega than in Atlas. The difference was significant only in men.",nil),
            ("Recall was higher in Vega than in Atlas. Accuracy also improved. The difference was significant.",nil),
            ("Recall was higher in Vega than in Orion. This difference was significant.",nil),
            ("There was no significant difference between Vega and Atlas in accuracy.",nil),
            ("The difference in recall between Atlas and Vega after 4 weeks was not significant.",nil)
        ]
        for (text,want) in cases {
            guard frame.observations(text).compactMap(\.direction)==(want.map { [$0] } ?? []) else {
                throw LocalError("Attribution mismatch: "+text)
            }
        }
        func evaluate(_ question:String,_ text:String) async throws -> Finding {
            let first=Finding(question:question,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:question,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
            return try await PolarEvidence.annotate(first,candidates:[evidence(text)],more:[])
        }
        var accepted=0
        for (s,direction) in cases.prefix(8) {
            let result=try await evaluate(q,s)
            guard result.polarity==nil else { throw LocalError("A group contrast became causal.") }
            if let comparison=result.checks?.first?.comparison {
                guard comparison.direction==direction,result.sources.first?.answerSpan==s,
                      result.sources.first?.literalRange != nil else { throw LocalError("Lost contrast or citation.") }
                accepted+=1
            }
        }
        guard accepted>=4 else { throw LocalError("Lost supported comparisons.") }
        let dosage="Did Atlas 10 mg affect recall compared with Vega 5 mg?"
        let study=Research(),id=UUID()
        let assignment="Group A received Atlas 10 mg and group B received Vega 5 mg."
        let observation="Recall was significantly higher in group A than in group B."
        try await study.indexText([assignment,observation],id:id,embed:false)
        let seed=Evidence(book:id,page:0,quote:assignment,scanned:false)
        let context=try await study.trialContext(dosage,pool:[seed],within:[id],pages:nil)
        let initial=Finding(question:dosage,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:dosage,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
        let linked=try await PolarEvidence.annotate(initial,candidates:[seed],more:[],trials:context)
        let path=linked.checks?.first?.comparisonLinks?.first
        guard linked.sources.isEmpty,linked.polarity==nil,linked.checks?.first?.comparison==nil,
              path?.definitions.first?.answerSpan==assignment,path?.result.answerSpan==observation,
              linked.passageTrace?.last?.preflightReason=="Date, quantity or unit not confirmed" else {
            throw LocalError("Missing or overclaimed cross-page dose.")
        }
        let mismatched=try await study.trialContext(dosage.replacing("10 mg",with:"20 mg"),pool:[seed],within:[id],pages:nil)
        guard mismatched.results.isEmpty else { throw LocalError("Wrong dose in linked comparison.") }
        let timed="Did Atlas affect recall at 6 hours compared with Vega?"
        let raw="At six-hours, recall was significantly higher in Atlas than in Vega."
        let recovered=try await evaluate(timed,raw)
        guard recovered.polarity==nil,recovered.sources.isEmpty,
              recovered.checks?.first?.reviewSources?.first?.answerSpan==raw,
              recovered.passageTrace?.first?.preflightReason=="Date, quantity or unit not confirmed",
              recovered.passageTrace?.first?.reviewScreen=="",
              recovered.passageTrace?.first?.outcome=="spellingReview" else {
            throw LocalError("A spelling replay must be anchored and review only.")
        }
        for changed in [raw.replacing("six",with:"seven"),raw.replacing("Vega",with:"Orion"),
                        raw.replacing("recall",with:"accuracy"),raw.replacing("hours",with:"weeks")] {
            let result=try await evaluate(timed,changed)
            guard result.sources.isEmpty,result.checks?.first?.reviewSources==nil else { throw LocalError("Wrong screen recovery.") }
        }
        print("PASS",cases.count,"attribution checks;",accepted,"of 8 end-to-end; spelling and wrong-role checks")
    }

    private static func measurementControls() async throws {
        let q="Did Atlas affect systolic pressure (mmHg) at week 6 compared with Vega?"
        guard let frame=TrialComparison(q) else { throw LocalError("No measurement frame.") }
        let examples:[(String,TrialComparison.Direction?)]=[
            ("At 6 weeks, systolic pressure was significantly lower in Atlas (112 mm Hg) than in Vega (120 mmHg).",.lower),
            ("Systolic pressure was significantly higher in Vega (120 mmHg) than in Atlas (112 mmHg) at week 6.",.lower),
            ("Systolic pressure in mm Hg at 6 wks was significantly lower in Atlas than in Vega.",.lower),
            ("At week 6, there was no significant difference in systolic pressure (mmHg) between Atlas and Vega.",.notSignificant),
            ("Systolic pressure (mmHg) at week 6 was significantly lower in Atlas than in Vega.",.lower),
            ("Systolic pressure at 6 weeks was significantly lower in Atlas than in Vega.",nil),
            ("Systolic pressure (mmHg) was significantly lower in Atlas than in Vega.",nil),
            ("Systolic pressure (mmHg) after 6 weeks was significantly lower in Atlas than in Vega.",nil),
            ("Systolic pressure (mmHg) by week 6 was significantly lower in Atlas than in Vega.",nil),
            ("Systolic pressure (mmHg) at 6 days was significantly lower in Atlas than in Vega.",nil),
            ("Systolic pressure (mmHg) at 16 weeks was significantly lower in Atlas than in Vega.",nil),
            ("Systolic pressure (mmHg) at 6 and 12 weeks was significantly lower in Atlas than in Vega.",nil),
            ("Central systolic pressure (mmHg) at 6 weeks was significantly lower in Atlas than in Vega.",nil),
            ("Change in systolic pressure (mmHg) at 6 weeks was significantly lower in Atlas than in Vega.",nil),
            ("At week 6, systolic pressure was significantly lower in Atlas (110 mmHg) than in Vega (120 bpm).",nil),
            ("At week 6, systolic pressure was significantly lower in Atlas (130 mmHg) than in Vega (120 mmHg).",nil)
        ]
        for (s,direction) in examples {
            guard frame.bind(s)==direction else { throw LocalError("Measurement mismatch: "+s) }
        }
        let concentration=TrialComparison("Did Atlas affect plasma concentration (ug/mL) at 24 hours compared with Vega?")
        for (u,expected) in [("ug/mL",true),("\u{03bc}g / mL",true),("\u{00b5}g/mL",true),("mg/mL",false),
                             ("ng/mL",false),("ug/dL",false),("ug/ML",false),("mmol/L",false)] {
            let source="Plasma concentration (\(u)) at 24 h was significantly higher in Atlas than in Vega."
            guard (concentration?.bind(source) == .higher)==expected else { throw LocalError("Concentration scale: "+u) }
        }
        let peak=TrialMeasurement("compound alpha Cmax")
        guard peak.reviewable("The peak (Cmax) for compound alpha was 32."),
              peak.reviewable("Compound alpha Cmax was 32."),
              !peak.reviewable("Compound alpha was given. Metabolite Cmax was 32."),
              !peak.reviewable("As with compound alpha, Cmax for compound beta was lower."),
              !frame.measurement.reviewable("At 6 weeks, systolic pressure was 120 mmHg and at 12 weeks it was 112 mmHg.") else {
            throw LocalError("Wrong analyte or overlapping visits.")
        }
        let first=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
        let result=try await PolarEvidence.annotate(first,candidates:[evidence(examples[4].0)],more:[])
        print("Measurement verification",result.passageTrace?.first?.outcome ?? "missing")
        guard result.polarity==nil,result.checks?.first?.comparison?.direction == .lower,
              result.sources.first?.answerSpan==examples[4].0,result.sources.first?.literalRange != nil else {
            throw LocalError("Invalid measurement report.")
        }
        let inconsistent=try await PolarEvidence.annotate(first,candidates:[evidence(examples[10].0)],more:[])
        guard inconsistent.polarity==nil,inconsistent.sources.isEmpty,
              inconsistent.checks?.first?.comparison==nil,
              inconsistent.checks?.first?.reviewSources?.isEmpty != false else {
            throw LocalError("Requested visit replaced by another visit.")
        }
        let mixed="Systolic pressure (mmHg) was higher in Atlas than in Vega at week 6 and week 12."
        let mixedResult=try await PolarEvidence.annotate(first,candidates:[evidence(mixed)],more:[])
        guard !frame.measurement.reviewable(mixed),frame.measurement.reviewable(mixed,ordinaryReview:true),
              !frame.measurement.reviewable("At 16 weeks, systolic pressure was 130 mmHg.",ordinaryReview:true),
              mixedResult.sources.isEmpty,mixedResult.polarity==nil,mixedResult.checks?.first?.comparison==nil,
              mixedResult.checks?.first?.reviewSources?.first?.answerSpan==mixed else {
            throw LocalError("Mixed visits must stay available for review, never as a verified result.")
        }
        print("PASS",examples.count+8+5,"measurement identity, units, timepoints and analyte checks")
    }

    private static func sectionControls() async throws {
        let book=UUID(),q="Did Alpha Therapy affect Response Rate compared with Standard Care?"
        guard let frame=TrialComparison(q) else { throw LocalError("Missing trial frame.") }
        func row(_ s:String,_ page:Int,_ section:String="Methods",id:UUID?=nil,digest:String="paper",scan:Bool=false) -> Evidence {
            let origin=CitationOrigin(digest:digest,label:String(page),section:section,method:"Text",boxes:[])
            return Evidence(book:id ?? book,page:page,quote:s,scanned:scan,offset:0,origin:origin)
        }
        let names=row("We compared Alpha Therapy (AT) with Standard Care (SC).",1)
        let groups=row("Group A received AT and group B received SC.",3)
        let measure=row("The primary endpoint was Response Rate (RR).",7)
        let outcome=row("RR was significantly higher in group A than in group B.",16,"Results")
        let defs=[names,groups,measure]
        func observations(_ inputs:[Evidence],_ entry:Evidence) throws -> [TrialComparison.Observation] {
            let glossary=try TrialGlossary(frame:frame,rows:inputs)
            return frame.observations(entry.quote,source:entry,glossary:glossary).filter { !$0.definitions.isEmpty }
        }
        let finding=try observations(defs,outcome)
        let terms=row("AT: Alpha Therapy; SC: Standard Care.",1)
        let columnA=row("Group A (AT): Participants followed the study protocol.",2)
        let columnB=row("Group B (SC): Participants followed the study protocol.",3)
        let primary=row("The primary endpoint was defined as response rate.",4)
        let named=row("The primary endpoint was significantly higher in group B than in group A.",9,"Results")
        let mapping=[terms,columnA,columnB,primary]
        let linked=try observations(mapping,named)
        guard linked.compactMap(\.direction)==[.lower],linked.first?.definitions.map(\.page)==[1,2,3,4],
              linked.first?.literal==named.quote else { throw LocalError("Lost multi-passage named endpoint.") }
        for bad in [
            mapping+[row("Our primary endpoint was response duration.",8)],
            mapping+[row("AT: Alternative Therapy; SC: Standard Care.",8)],
            mapping+[row("Group A (SC): The same schedule was followed.",8)],
            [terms,columnA,columnB,row("The primary endpoint was response rate at 6 weeks.",5)],
            [terms,columnA,columnB,row("The primary endpoint was response rate and survival.",5)],
            [terms,columnA,columnB,row(primary.quote,5,"References")],
            [terms,columnA,columnB,row(primary.quote,5,id:UUID())],
            [terms,columnA,columnB,row(primary.quote,5,digest:"other")],
            [terms,columnA,columnB,row(primary.quote,5,scan:true)],
            [terms,columnA,primary]
        ] where try !observations(bad,named).compactMap(\.direction).isEmpty {
            throw LocalError("A missing or conflicting definition was accepted.")
        }
        let interval=TrialComparison(q.replacing("Response Rate",with:"Response Rate after 1-2 hours"))!
        let timed=row("After 1–2 h, the primary endpoint was significantly higher in group B than in group A.",10,"Results")
        let timedGlossary=try TrialGlossary(frame:interval,rows:mapping)
        guard interval.observations(timed.quote,source:timed,glossary:timedGlossary).compactMap(\.direction)==[.lower] else {
            throw LocalError("Lost explicit follow-up window.")
        }
        for prefix in ["After 2 h","At 1-2 h","After 1-3 h","Within 1-2 h","After 2-1 h","After 1-2 h and 4-6 h"] {
            let wrong=row(timed.quote.replacing("After 1–2 h",with:prefix),10)
            guard interval.observations(wrong.quote,source:wrong,glossary:timedGlossary).compactMap(\.direction).isEmpty else {
                throw LocalError("A partial or displaced window was accepted.")
            }
        }
        let procedure=TrialComparison("Did Atlas affect reported symptoms compared with Vega?")!
        let list=row("Participants were treated with Atlas, Vega, and Orion Plus.",1)
        let opposite=row("Group A (Atlas): The original schedule was maintained.",3)
        let heading=row("Group B (Vega treatment): Participants attended the study clinic.",2)
        let observed=row("Atlas group reported significantly fewer symptoms than Vega treatment group (P < 0.05).",7)
        let procedureTerms=try TrialGlossary(frame:procedure,rows:[list,heading,opposite])
        guard procedure.observations(observed.quote,source:observed,glossary:procedureTerms).compactMap(\.direction)==[.lower],
              procedure.bind(observed.quote)==nil else { throw LocalError("Missing independent treatment identity.") }
        for change in ["reported significantly fewer severe symptoms","reported fewer symptoms",
                       "reported significantly fewer events","reported significantly fewer symptoms at week 2"] {
            let wrong=row(observed.quote.replacing("reported significantly fewer symptoms",with:change),7)
            guard procedure.observations(wrong.quote,source:wrong,glossary:procedureTerms).compactMap(\.direction).isEmpty
            else { throw LocalError("Substituted event or timepoint.") }
        }
        for invalid in [[list,heading],[list,opposite],[heading,opposite],
                        [row("Participants were treated with Atlas plus Vega and Orion.",1),heading,opposite],
                        [row("Participants were treated with Atlas, Vega, and Atlas plus Orion.",1),heading,opposite],
                        [list,heading,opposite,row("Group A received Orion.",4)]] {
            let glossary=try TrialGlossary(frame:procedure,rows:invalid)
            guard procedure.observations(observed.quote,source:observed,glossary:glossary).compactMap(\.direction).isEmpty
            else { throw LocalError("Conflicting treatment identity.") }
        }
        print("PASS anchored endpoint, treatment list and time window; 26 attribution exclusions")
        let reverse=row("RR was significantly higher in group B than in group A.",17,"Results")
        let null=row("There was no significant difference in RR between group A and group B.",18,"Results")
        guard finding.count==1,finding.first?.direction == .higher,
              finding.first?.definitions.map(\.page)==[1,3,7],
              finding.first?.definitions.allSatisfy({ $0.literalRange != nil })==true,
              try observations(defs,reverse).first?.direction == .lower,
              try observations(defs,null).first?.direction == .notSignificant,
              try observations(defs,row("RR was significantly higher in AT than in SC.",12)).first?.direction == .higher
        else { throw LocalError("Lost cross-section assignment or direction.") }
        let altered=[
            [names,groups], [names,measure], [groups,measure],
            defs+[row("Group A received placebo.",5)],
            defs+[row("Patients were randomized to SC (group A) or AT (group B).",5)],
            defs+[row("We measured Relative Risk (RR).",8)],
            defs+[row("We used Alternative Therapy (AT).",8)],
            [names,measure,row("Group A received AT 10 mg and group B received SC.",3)],
            [names,groups,row(measure.quote,7,"References")],
            [names,groups,row(measure.quote,7,scan:true)],
            [names,groups,row(measure.quote,7,id:UUID())],
            [names,groups,row(measure.quote,7,digest:"revised")]
        ]
        for variant in altered {
            guard try observations(variant,outcome).compactMap(\.direction).isEmpty else {
                throw LocalError("Unsafe treatment or abbreviation binding.")
            }
        }
        for invalid in [row(outcome.quote,16,id:UUID()),row(outcome.quote,16,digest:"other"),
                        row(outcome.quote,16,scan:true),row(outcome.quote,16,"References"),
                        row("RR was significantly higher in group A than in group C.",16),
                        row("RR was significantly higher in group A than in group B at baseline.",16)] {
            guard try observations(defs,invalid).compactMap(\.direction).isEmpty else { throw LocalError("Unsafe endpoint.") }
        }
        let engine=Research()
        let randomized=row("Participants were randomized to AT (group A) or SC (group B).",5)
        let assigned=row("Participants in the intervention group received AT, while those in the control group received SC.",4)
        let byRole=row("RR was significantly lower in the control group than in the intervention group.",16,"Results")
        guard try observations([names,measure,assigned],byRole).first?.direction == .higher,
              try observations([names,measure],byRole).isEmpty,
              try observations([names,measure,assigned,row("The intervention group received SC.",8)],byRole)
                   .compactMap(\.direction).isEmpty else { throw LocalError("Generic group reassignment.") }
        let reverseName=row("The endpoint was RR (response rate).",6)
        let explicit=row("We measured response rate (abbreviated as RR).",7)
        let competing=row("We measured RR (relative risk).",9)
        guard try observations([names,groups,reverseName],outcome).first?.direction == .higher,
              try observations([names,groups,explicit],outcome).first?.direction == .higher,
              try observations(defs+[competing],outcome).compactMap(\.direction).isEmpty else {
            throw LocalError("Missing or ambiguous reverse endpoint definition.")
        }
        guard try observations([names,measure,randomized],outcome).first?.direction == .higher,
              let qualified=TrialComparison("Did Alpha Therapy affect Response Rate at 6 weeks compared with Standard Care?") else {
            throw LocalError("Expected a complete assignment.")
        }
        let glossary=try TrialGlossary(frame:qualified,rows:defs)
        let correct=row("RR at 6 weeks was significantly higher in group A than in group B.",11,"Results")
        let wrong=row("RR at 8 weeks was significantly higher in group A than in group B.",11,"Results")
        guard qualified.observations(correct.quote,source:correct,glossary:glossary).compactMap(\.direction)==[.higher],
              qualified.observations(wrong.quote,source:wrong,glossary:glossary).compactMap(\.direction).isEmpty else {
            throw LocalError("Lost the endpoint timepoint.")
        }
        try await engine.indexText((defs+[outcome]).map(\.quote),id:book,embed:false)
        let scoped=try await engine.trialContext(q,pool:[names],within:[book],pages:1..<4)
        let all=try await engine.trialContext(q,pool:[names],within:[book],pages:nil)
        guard scoped.results.isEmpty,all.results.first?.page==3 else { throw LocalError("Lost scope or linked result.") }
        let first=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
        let result=try await PolarEvidence.annotate(first,candidates:[names],more:[],trials:all)
        guard let event=TrialComparison("Did Alpha Therapy affect readmission rates compared with Standard Care?") else {
            throw LocalError("Missing rate frame.")
        }
        let alias=try TrialGlossary(frame:event,rows:[names])
        let mixed=row("The response rate in AT and SC was 45% and 35%, respectively.",8)
        let match=row("In the AT-arm, 12% were readmitted compared with 8% in SC. The difference was not significant.",8)
        let suggested=event.observations(match.quote,source:match,glossary:alias).filter { !$0.definitions.isEmpty }
        guard event.observations(mixed.quote,source:mixed,glossary:alias).allSatisfy({ $0.definitions.isEmpty }),
              suggested.count==1,suggested.first?.literal==match.quote,suggested.first?.direction==nil else {
            throw LocalError("Generic rate or numeric order substituted for endpoint evidence.")
        }
        print("Document paths",result.checks?.first?.comparisonLinks?.count ?? 0,
              result.passageTrace?.map { $0.windows } ?? [],result.passageTrace?.map { $0.outcome } ?? [])
        guard result.polarity==nil,result.sources.isEmpty,
              result.checks?.first?.comparisonLinks?.first?.definitions.map(\.page)==[0,1,2],
              result.checks?.first?.comparisonLinks?.first?.result.answerSpan==outcome.quote,
              try JSONDecoder().decode(Finding.self,from:JSONEncoder().encode(result))==result else {
            throw LocalError("Unexpected causal verdict or unarchivable links.")
        }
        print("PASS cross-section role assignment, reverse and null, timepoint, scope and 18 unsafe links")
    }

    private static func contextControls() async throws {
        let book=UUID(),q="Can Atlas process speech?"
        let a="We tested Atlas. It can", b="not process speech."
        let start=9
        func row(_ text:String,_ offset:Int?,page:Int=7,digest:String="edition",column:Int=1,
                 section:String="Results",scan:Bool=true,quality:Float=0.98) -> Passage {
            let origin=CitationOrigin(digest:digest,label:String(page),section:section,method:scan ? "OCR" : "Text",
                confidence:quality,boxes:[],column:column)
            return Passage(page:page,text:text,vector:[],start:offset,origin:origin,scanned:scan)
        }
        let cut=start+a.utf16.count
        let left=row(a,start),right=row(b,cut,quality:0.91)
        let pair=try await ContextSearch.candidates(q,rows:[(book,[left,right])],pages:7..<8)
        guard pair.count==1,let item=pair.first,item.quote==a+b,item.offset==start,item.origin?.confidence==0.91,
              item.scanned,item.book==book,item.page==7,item.locate(in:"123456789"+a+b)?.location==start else {
            throw LocalError("Lost anchored cross-chunk context.")
        }
        for invalid in [row(b,cut+1),row(b,cut-1),row(b,nil),row(b,cut,page:8),
                        row(b,cut,column:2),row(b,cut,digest:"other"),row(b,cut,section:"Discussion"),
                        row(b,cut,section:"References"),row(b,cut,scan:false)] {
            let mixed=try await ContextSearch.candidates(q,rows:[(book,[left,invalid])],pages:nil)
            guard mixed.isEmpty else { throw LocalError("Context crossed incompatible source boundaries.") }
        }
        let books=try await ContextSearch.candidates(q,rows:[(book,[left]),(UUID(),[right])],pages:nil)
        let pages=try await ContextSearch.candidates(q,rows:[(book,[left,right])],pages:0..<7)
        let partial=try await ContextSearch.candidates(q,rows:[(book,[row("las. It cannot process speech.",cut)])],pages:nil)
        guard pages.isEmpty,books.isEmpty,partial.isEmpty else { throw LocalError("Context left selected book or pages.") }
        let seed=Evidence(book:book,page:7,quote:a,scanned:true,offset:start,origin:left.origin)
        let unrelated="Does missing terminology require review?"
        let repaired=try await ContextSearch.candidates(unrelated,rows:[(book,[left,right])],pages:nil,supplements:[seed])
        let gap=try await ContextSearch.candidates(unrelated,rows:[(book,[left,row(b,cut+1)])],pages:nil,supplements:[seed])
        guard repaired.first?.quote==a+b,repaired.first?.offset==start,gap.isEmpty else {
            throw LocalError("Clipped supplement missing or expanded across an offset gap.")
        }
        let check=EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)
        let blank=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],checks:[check])
        let verified=try await PolarEvidence.annotate(blank,candidates:[],more:[],context:pair)
        guard verified.polarity==false,verified.sources.first?.answerSpan==a+b,
              verified.passageTrace?.first?.links?.first?.agreed==true else {
            throw LocalError("Linked context failed the original dual verification.")
        }
        let unclear=row("We tested Atlas. Speech recognition remains uncertain.",0)
        let suggestions=try await ContextSearch.candidates(q,rows:[(book,[unclear])],pages:nil)
        let review=try await PolarEvidence.annotate(blank,candidates:[],more:[],context:suggestions)
        guard review.polarity==nil,review.sources.isEmpty,review.checks?.first?.corroboratingSources==nil,
              review.checks?.first?.reviewSources?.first?.quote==unclear.text else {
            throw LocalError("Review evidence wrongly suppressed or promoted.")
        }
        let opposed=try await PolarEvidence.annotate(blank,candidates:[evidence("Atlas can process speech.")],more:[],context:pair)
        guard opposed.polarity==nil,opposed.sources.isEmpty else { throw LocalError("Context conflict accepted.") }
        print("PASS multi-sentence retrieval, source boundaries, linked proof, review-only and conflict veto")
    }

    private static func attributionControls() async throws {
        let availability="Is the Atlas application publicly available?"
        let links:[(String,String,Bool)]=[
            ("Does Atlas require labels?","We evaluated Atlas. It does not require labels.",false),
            ("Does the Atlas model require labels?","We tested the Atlas model. This model does not require labels.",false),
            ("Is Adaptive Data Selection supervised?","We evaluated Adaptive Data Selection (ADS). ADS is not supervised.",false),
            ("Does Atlas require labels?","We tested whether Atlas requires labels. This was not the case.",false),
            ("Does Atlas require labels?","We tested whether Atlas requires labels. This was the case.",true),
            ("Is noise associated with error?","We examined the association between noise and error. No association was found.",false),
            ("Can Atlas process speech?","We tested Atlas. It cannot process speech.",false),
            ("Does Atlas include labels?","We tested Atlas. It does not include labels.",false),
            ("Is the Atlas dataset multilingual?","We analyzed the Atlas dataset. This dataset is not multilingual.",false),
            ("Is the Atlas dataset multilingual?","We analyzed the Atlas dataset. This dataset is multilingual.",true),
            ("Can Atlas process speech?","We tested whether Atlas can process speech. This was the case.",true),
            ("Is noise correlated with error?","We evaluated the correlation between noise and error. We found no correlation.",false)
        ]
        let required:Set<String>=["We tested Atlas. It cannot process speech.",
            "We analyzed the Atlas dataset. This dataset is multilingual.",
            "We tested whether Atlas can process speech. This was the case."]
        var recovered=0
        for (q,pair,expected) in links {
            let first=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
            let result=try await PolarEvidence.resolve(first,candidates:[evidence(pair)])
            guard let trace=result.passageTrace?.first,let link=trace.links?.first else {
                throw LocalError("Missing discourse check for "+pair)
            }
            if result.polarity==nil {
                guard !required.contains(pair),!link.agreed,trace.outcome=="threshold",result.sources.isEmpty else {
                    throw LocalError("Unexplained abstention for "+pair)
                }
                print("Withheld",link.kind.rawValue,pair,link.passageScore.contradiction,link.passageScore.entailment)
                continue
            }
            guard link.agreed,result.polarity==expected,result.answer==pair,
                  trace.selectedLink==link.kind,result.sources.first?.literalRange != nil,
                  result.sources.first?.answerSpan==pair else { throw LocalError("Bad cross-sentence verdict for "+pair) }
            recovered+=1
            print("Verified",link.kind.rawValue,pair)
        }
        print("Cross-sentence development answers:",recovered,"of",links.count)
        let controls:[(String,[String],Bool?)]=[
            ("Is there a correlation between practice and fluency?",["The correlation between practice and fluency is inconclusive."],nil),
            ("Is there a correlation between practice and fluency?",["There is conflicting evidence for a correlation between practice and fluency."],nil),
            ("Is there a correlation between practice and fluency?",["A correlation between practice and fluency cannot be excluded."],nil),
            ("Is there a correlation between practice and fluency?",["The correlation between practice and fluency remains uncertain."],nil),
            ("Is there a correlation between practice and fluency?",["There is a correlation between practice and fluency."],true),
            ("Is there a role for feedback in learning?",["The present study aimed at clarifying the role of feedback in learning."],nil),
            ("Is there a role for feedback in learning?",["Our primary objective was to test the role of feedback in learning."],nil),
            ("Is there a role for feedback in learning?",["We hypothesized that there is a role for feedback in learning."],nil),
            ("Is there a role for feedback in learning?",["Is there a role for feedback in learning?"],nil),
            ("Is there a role for feedback in learning?",["The experiment was designed to determine the role of feedback in learning."],nil),
            ("Is there a role for feedback in learning?",["We aimed to establish the role of feedback in learning."],nil),
            ("Is there a role for feedback in learning?",["There is a role for feedback in learning."],true),
            ("Is the library suitable for study?",["The library is suitable for study."],true),
            ("Is the library suitable for study?",["We evaluated the library. It is suitable for study."],true),
            ("Is the library suitable for study?",["The library is not suitable for study."],false),
            ("Is the library suitable for study?",["We evaluated the library. It is suitable for storage."],nil),
            ("Is the library suitable for study?",["We evaluated the building. It is suitable for study."],nil),
            ("Is the library suitable for study?",["We evaluated the library and the building. It is suitable for study."],nil),
            ("Is the library suitable for study?",["The library is not necessarily suitable for study."],nil),
            ("Does rapid warming accelerate melting?",["Rapid warming accelerates melting."],true),
            ("Does rapid warming accelerate melting?",["Rapid warming does not accelerate melting."],false),
            ("Does rapid warming accelerate melting?",["Melting accelerates rapid warming."],nil),
            ("Does rapid warming accelerate melting?",["Gradual warming accelerates melting."],nil),
            ("Does rapid warming accelerate melting?",["Rapid warming may accelerate melting."],nil),
            ("Does rapid warming accelerate melting?",["Rapid warming accelerates melting in summer."],nil),
            ("Does rapid warming always accelerate melting?",["Rapid warming accelerates melting."],nil),
            ("Does rapid warming accelerate melting and erosion?",["Rapid warming accelerates melting."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas. It requires labels."],true),
            ("Does Atlas require labels?",["Atlas was evaluated. It requires labels."],true),
            ("Does Atlas require labels?",["Atlas was evaluated with Vega. It requires labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas. It requires labels. We evaluated Atlas. It requires labels."],nil),
            ("Does Atlas require labels?",["We evaluated Vega. It does not require labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas and Vega. It does not require labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas. It does not require instructions."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas.\nIt does not require labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas.","It does not require labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas. The training set changed. It does not require labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas. It might not require labels."],nil),
            ("Does Atlas require labels?",["We evaluated Atlas. It does not require labels.","Atlas requires labels."],nil),
            ("Does Atlas require labels?",["Atlas requires labels.","We evaluated Atlas. It does not require labels."],nil),
            ("Does the Atlas model require labels?",["We tested the Atlas model. This dataset does not require labels."],nil),
            ("Is Adaptive Data Selection supervised?",["We evaluated Adaptive Data Selection (AXS). AXS is not supervised."],nil),
            ("Does Atlas require labels?",["We tested whether Vega requires labels. This was not the case."],nil),
            ("Does Atlas require labels?",["We tested whether Atlas requires labels. This was not always the case."],nil),
            ("Does Atlas require labels?",["We tested whether Atlas requires labels. No significant difference was found."],nil),
            ("Is noise associated with error?",["We examined the association between noise and error. This association was confirmed."],true),
            ("Is noise associated with error?",["We examined the association between noise and speed. No association was found."],nil),
            ("Is noise associated with error?",["We examined the association between noise and error. No significant association was found."],nil),
            ("Is noise associated with error?",["We examined the correlation between noise and error. No correlation was found."],nil),
            ("Does noise cause error?",["We examined the association between noise and error. This association was confirmed."],nil),
            ("Is the dataset multilingual?",["The dataset is not multilingual."],false),
            ("Is the dataset multilingual?",["The dataset isn't multilingual."],false),
            ("Is the dataset multilingual?",["The dataset is multilingual."],true),
            ("Is the dataset multilingual?",["The tokenizer is not multilingual."],nil),
            ("Is the dataset multilingual?",["The dataset is not necessarily multilingual."],nil),
            ("Is the dataset multilingual?",["It is not known whether the dataset is multilingual."],nil),
            ("Is the dataset multilingual?",["The dataset is multilingual.","The dataset isn't multilingual."],nil),
            ("Is the dataset multilingual?",["The dataset contains English reviews."],nil),
            ("Are the protocols manually annotated?",["The protocols are not manually annotated."],false),
            ("Are the protocols manually annotated?",["The protocols are manually annotated."],true),
            ("Are the protocols manually annotated?",["The protocols are not automatically annotated."],nil),
            ("Was the corpus tested on English?",["The corpus was not tested on French."],nil),
            ("Was the model trained on reviews?",["The model wasn't trained on reviews."],false),
            ("Can Atlas process speech?",["Atlas cannot process speech."],false),
            ("Can Atlas process speech?",["Atlas can't process speech."],false),
            ("Can Atlas process speech?",["Atlas can process speech."],true),
            ("Can Atlas process speech?",["Atlas did not process speech."],nil),
            ("Can Atlas process speech?",["Atlas cannot process images."],nil),
            ("Can the model process speech?",["The model cannot process speech."],false),
            ("Can Atlas be used for translation?",["Atlas cannot be used for translation."],false),
            ("Can Atlas be used for translation?",["Atlas was not used for translation."],nil),
            ("Does Atlas include labels?",["Atlas does not include labels."],false),
            ("Does Atlas include labels?",["Atlas doesn't include labels."],false),
            ("Does Atlas include labels?",["Atlas does not always include labels."],nil),
            ("Does Atlas include labels?",["The paper did not show that Atlas includes labels."],nil),
            ("Does Atlas require supervision?",["Atlas requires no supervision."],false),
            ("Does Atlas require supervision?",["Atlas requires no additional supervision."],nil),
            ("Did they crowdsource the annotations?",["We did not crowdsource the annotations."],false),
            ("Did they crowdsource the annotations?",["They did not crowdsource the annotations."],nil),
            ("Did they annotate the corpus?",["We didn't annotate the corpus."],false),
            ("Did they annotate the corpus?",["We did not annotate the metadata."],nil),
            ("Does dropout hurt accuracy?",["Dropout does not hurt accuracy."],false),
            ("Does dropout hurt accuracy?",["Dropout improves recall without harming accuracy."],false),
            ("Does dropout hurt accuracy?",["Dropout improves recall without harming precision."],nil),
            ("Does dropout hurt accuracy?",["Masking improves recall without harming accuracy."],nil),
            ("Does dropout hurt accuracy?",["Dropout may improve recall without harming accuracy."],nil),
            ("Does dropout hurt accuracy?",["Dropout allows masking to improve recall without harming accuracy."],nil),
            ("Does dropout hurt accuracy?",["Dropout does not harm latency."],nil),
            ("Does dropout improve accuracy?",["There is no evidence that dropout improves accuracy."],nil),
            ("Does dropout improve accuracy?",["Dropout had no significant effect on accuracy."],nil),
            ("Does Atlas use tags?",["Atlas doesn't use tags."],false),
            ("Does Atlas use tags?",["We cannot determine whether Atlas uses tags."],nil),
            ("Do they compare against state-of-the-art?",["We compare our model to existing state-of-the-art models."],true),
            ("Do they compare against state-of-the-art?",["We compare our model to a baseline and discuss state-of-the-art models."],nil),
            ("Do they compare against state-of-the-art?",["Other teams compare their model against state-of-the-art models."],nil),
            ("Do they compare against state-of-the-art?",["We plan to compare our model against state-of-the-art models."],nil),
            ("Did they use crowdsourcing for annotation?",["The corpus was annotated by six students."],nil),
            ("Did they compare to previous models?",["We report accuracy on the test set."],nil),
            ("Did they include the baseline?",["No test scores were provided for the baseline."],nil),
            ("Are their code and data public?",["Our data and code are publicly available."],true),
            ("Are both their software and corpus publicly available?",["Our project, including corpus and software, is publicly available."],true),
            ("Are their code and data public?",["Our software and data are publicly available."],nil),
            ("Are their code and data public?",["Their code and data are publicly available."],nil),
            ("Are their code and data public?",["Our code is publicly available. Other researchers provide data."],nil),
            ("Are their code and data public?",["Our code and data are publicly available only on request."],nil),
            ("Are their code and data public?",["Our code and data will be publicly available."],nil),
            ("Are their code and data public?",["Our code and data are not both publicly available."],nil),
            ("Are their code and data public?",["Our code and data are publicly available for registered users."],nil),
            ("Are their code and data public?",["Our code and data are both not publicly available."],false),
            ("Are their code and data public?",["Our code and data are publicly available.","Our data and code are both not publicly available."],nil),
            ("Are their code and data public?",["Our package, excluding code and data, is publicly available."],nil),
            ("Did Atlas achieve 92% accuracy?",["Our model is called Atlas. It achieved 92% precision."],nil),
            ("Did Atlas achieve 92% accuracy?",["Our model is called Atlas. It achieved 92% accuracy.","Atlas did not achieve 92% accuracy."],nil),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved 92% accuracy."],true),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved an accuracy of 92%."],true),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved 92% recall."],nil),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved 93% accuracy."],nil),
            ("Did Atlas achieve 92% accuracy?",["Vega achieved 92% accuracy."],nil),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved 88% accuracy and Vega achieved 92% accuracy."],nil),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved 92% recall and 81% accuracy."],nil),
            ("Did Atlas achieve 92% accuracy?",["Atlas did not achieve 92% accuracy."],false),
            ("Did Atlas achieve 92% accuracy?",["Atlas achieved 92% accuracy.","Atlas did not achieve 92% accuracy."],nil),
            ("Did Atlas achieve 92% accuracy on reviews?",["Atlas achieved 92% accuracy on tweets."],nil),
            ("Did Atlas achieve 92% accuracy on reviews?",["We call our model Atlas. It achieved 92% accuracy on reviews."],true),
            ("Did Atlas achieve 92% accuracy on reviews?",["We call our model Vega. It achieved 92% accuracy on reviews."],nil),
            ("Did they report macro F1?",["We report macro F1."],true),
            ("Did they report macro F1?",["We reported micro F1."],nil),
            ("Did they report macro F1?",["We reported weighted F1."],nil),
            ("Did they report macro F1?",["We did not report macro F1 of 0.83."],nil),
            ("Did they report macro F1?",["They report macro F1."],nil),
            ("Did they report macro F1?",["We report macro precision and micro F1."],nil),
            ("Did they report 0.81 macro F1?",["We reported 0.81 macro F1."],true),
            ("Did they report 0.81 macro F1?",["We reported 0.91 macro F1."],nil),
            ("Did they report 0.81 macro F1?",["We reported 0.81% macro F1."],nil),
            ("Did they measure training time?",["We measured training time."],true),
            ("Did they measure training time?",["We measured inference time."],nil),
            ("Did they report latency of 20 ms?",["We reported latency of 20 seconds."],nil),
            ("Did they report latency of 20 ms?",["We reported latency of 20 ms."],true),
            ("Do they measure performance on longer sequences?",["We measure performance on longer sequences."],true),
            ("Do they measure performance on longer sequences?",["We measure performance on shorter sequences."],nil),
            ("Do they measure how well they perform on longer sequences specifically?",["We measure performance with larger filters."],nil),
            ("Do they measure performance on longer sequences?",["We measure filter width on longer sequences."],nil),
            ("Did Atlas achieve 92% accuracy?",["Atlas may achieve 92% accuracy."],nil),
            ("Does Atlas use tags?",["We call our model Atlas. It uses tags."],true),
            ("Does their model use tags?",["Our model is called Atlas. This model uses tags."],true),
            ("Does Atlas use tags?",["Atlas is our proposed model. This model uses tags."],true),
            ("Does Vega use tags?",["Our model is called Atlas. This model uses tags."],nil),
            ("Does Atlas use tags?",["Our model is called Atlas. This dataset uses tags."],nil),
            ("Does their parser use tags?",["Our dataset is called Atlas. It uses tags."],nil),
            ("Does Atlas use tags?",["We tested Atlas against Vega. It uses tags."],nil),
            ("Does Atlas use tags?",["Our model is called Atlas.\nIt uses tags."],nil),
            ("Does Atlas use tags?",["We call our model Atlas.","It uses tags."],nil),
            ("Does Atlas use tags?",["We call our model Atlas. It does not use tags."],false),
            ("Does Atlas use tags?",["We call our model Atlas. It might use tags."],nil),
            ("Does Atlas use tags?",["We call our model Atlas. It uses tags.","Atlas does not use tags."],nil),
            ("Did they evaluate the corpus?",["We conducted an assessment of the corpus."],true),
            ("Did they evaluate the corpus?",["We performed an evaluation of the parser."],nil),
            ("Did they evaluate the corpus?",["We planned an assessment of the corpus."],nil),
            ("Did they evaluate the corpus?",["Other teams performed an assessment of the corpus."],nil),
            ("Did they conduct an evaluation of the parser?",["We assessed the parser."],true),
            ("Did they assess the parser?",["We did not conduct an evaluation of the parser."],false),
            ("Did they assess the parser?",["We conducted an evaluation of the parser.","We did not assess the parser."],nil),
            ("Did they evaluate the parser?",["Our evaluation of the parser showed an improvement."],true),
            ("Did they evaluate the parser?",["Our planned evaluation of the parser was cancelled."],nil),
            ("Did they evaluate the parser?",["Their assessment of the parser showed an improvement."],nil),
            ("Did they analyze the errors?",["We performed an analysis of the errors."],true),
            ("Did they evaluate the errors?",["We performed an analysis of the errors."],nil),
            ("Did they evaluate the translations for coherence?",["We assessed the coherence of the translations."],true),
            ("Did they evaluate the translations for coherence?",["We assessed the fluency of the translations."],nil),
            ("Did they evaluate the translations for coherence?",["We assessed the coherence of the summaries."],nil),
            ("Did they use surveys for data collection?",["We used surveys to collect data."],true),
            ("Did they use crowdsourcing for annotation?",["We used crowdsourcing to annotate reviews."],true),
            ("Did they use crowdsourcing for annotation?",["We did not use crowdsourcing to annotate reviews."],nil),
            ("Did they use crowdsourcing to annotate reviews?",["We used crowdsourcing for annotation."],nil),
            ("Did they use crowdsourcing for annotation?",["We used crowdsourcing to classify articles."],nil),
            ("Did they use crowdsourcing for annotation?",["We annotated no articles using crowdsourcing."],nil),
            ("Did they use tags for the annotation of reviews?",["We used tags to annotate reviews."],true),
            ("Did they use tags for the annotation of reviews?",["We used tags to classify reviews."],nil),
            ("Did they use tags for the annotation of reviews?",["We used tags to annotate articles."],nil),
            ("Did they use tags to annotate reviews?",["We used tags for the annotation of reviews."],true),
            ("Did they use tags for the annotation of reviews?",["We proposed tags for the annotation of reviews."],nil),
            ("Did they perform only an evaluation of Atlas?",["We assessed Atlas."],nil),
            ("Did they perform an evaluation of both systems?",["We assessed a system."],nil),
            ("Did they conduct an evaluation of Atlas against Vega?",["We evaluated Atlas."],nil),
            ("Does Atlas use tags?",["We found that Atlas uses tags."],true),
            ("Does Atlas use tags?",["Our results show that Atlas does not use tags."],false),
            ("Does Atlas use tags?",["We found that Vega uses tags."],nil),
            ("Does Atlas use tags?",["We did not find that Atlas uses tags."],nil),
            ("Does Atlas use tags?",["We hypothesize that Atlas uses tags."],nil),
            ("Does Atlas use tags?",["Our results show that Atlas may use tags."],nil),
            ("Does Atlas use tags?",["We found that Atlas uses tags if trained on labels."],nil),
            ("Does Atlas use tags?",["We found that Atlas uses tags.","Atlas does not use tags."],nil),
            ("Does Atlas use tags?",["We found that Atlas uses tags.","We found that Vega does not use tags."],true),
            ("Do they use tags to label reviews?",["To label reviews, we used tags."],true),
            ("Do they use tags to label reviews?",["We use tags to label reviews."],true),
            ("Do they use tags to label reviews?",["We use tags to label articles."],nil),
            ("Do they use tags to label reviews?",["We use tags. They label reviews."],nil),
            ("Do they use tags to label reviews?",["We use tags to label articles and reviewers label reviews."],nil),
            ("Do they use tags to label reviews?",["To label reviews, they used tags."],nil),
            ("Do they use tags to label reviews?",["We did not use tags to label reviews."],false),
            ("Do they use tags?",["We did not use tags to label reviews."],nil),
            ("Do they use tags to label reviews?",["We might use tags to label reviews."],nil),
            ("Do they use surveys to collect responses?",["We collected responses using surveys."],true),
            ("Do they use surveys to collect responses?",["We use surveys for collecting responses."],true),
            ("Do they use surveys to collect responses?",["We did not collect responses using surveys."],nil),
            ("Do they use surveys to collect responses?",["We collected surveys using responses."],nil),
            ("Do they use surveys to collect responses?",["We collected responses with two colleagues."],nil),
            ("Do they use crowdsourcing to collect human judgements?",["We collect human judgments on Amazon Mechanical Turk."],nil),
            ("Do they use crowdsourcing to collect human judgements?",["We collect human judgments using crowdsourcing."],true),
            ("Do they use crowdsourcing to collect human judgements?",["We discuss human judgments on Amazon Mechanical Turk."],nil),
            ("Does Atlas evaluate models?",["Atlas collects data and evaluates models."],true),
            ("Does Atlas evaluate models?",["Atlas collects data and Vega evaluates models."],nil),
            ("Does Atlas evaluate models?",["Atlas does not collect data and evaluate models."],nil),
            ("Does Atlas evaluate models?",["Atlas collects data and plans to evaluate models."],nil),
            ("Do they evaluate models?",["We used tags to collect labels and evaluate models."],nil),
            ("Do they evaluate models?",["We use systems that collect data and evaluate models."],nil),
            ("Do they evaluate models?",["We collect data and then evaluate models."],true),
            ("Does their system use surveys to collect responses?",["Our system collects responses using surveys."],true),
            ("Do they evaluate labels?",["We collected labels and evaluated models."],nil),
            ("Do they conduct a human evaluation?",["We also run a manual evaluation which shows a small improvement."],true),
            ("Do they conduct a human evaluation?",["We also run a manual evaluation which shows a reduction from 2.03 to 1.87."],true),
            ("Do they conduct a human evaluation?",["We describe a study which conducts a human evaluation."],nil),
            ("Did they use only tags to label reviews?",["To label reviews, we used tags."],nil),
            ("Did they use tags to label both datasets?",["We used tags to label one dataset."],nil),
            ("Does Atlas use tags?",["Tags are used by Atlas."],true),
            ("Are tags used by Atlas?",["Atlas uses tags."],true),
            ("Does Atlas use Vega?",["Atlas is used by Vega."],nil),
            ("Are tags used by Atlas?",["Tags are not used by Atlas."],false),
            ("Do they propose extensions to this work?",["This work can be extended to study faster methods."],true),
            ("Do they propose extensions to this work?",["Other work can be extended to study faster methods."],nil),
            ("Does Atlas use tags?",["Atlas employs tags."],true),
            ("Does Atlas use tags?",["Vega employs tags in Atlas."],nil),
            ("Does Atlas use tags?",["Atlas employs weights, but Vega uses tags."],nil),
            ("Does Atlas use tags?",["Atlas does not use tags."],false),
            ("Does Atlas use tags?",["Atlas uses vectors without tags."],nil),
            ("Does Atlas use tags?",["Atlas could use tags."],nil),
            ("Does Atlas use tags?",["Atlas employs tags.","Atlas does not use tags."],nil),
            ("Do they collect data?",["We gathered data."],true),
            ("Do they collect data?",["Earlier researchers collected data."],nil),
            ("Do they collect data?",["They collected data."],nil),
            ("Does their system use tags?",["Their system uses tags."],nil),
            ("Is human evaluation involved in evaluating this approach?",["We conducted a human evaluation."],true),
            ("Is human evaluation involved in evaluating this vaccine?",["We conducted a human evaluation."],nil),
            ("Do they use pretrained embeddings?",["We use randomly initialized embeddings."],nil),
            ("Do they conduct a manual assessment?",["We carried out two human evaluations."],true),
            ("Do they conduct a manual assessment?",["We conducted a study about human evaluations."],nil),
            ("Did they evaluate both systems?",["We evaluated a system."],nil),
            ("Did they test each language?",["We tested one language."],nil),
            ("Do they only use tags?",["We use tags and weights."],nil),
            ("Do they use exactly two datasets?",["We use two datasets."],nil),
            ("Did they not use labels?",["We use labels."],nil),
            ("Did Atlas models perform better than Vega models?",["Atlas produced better results than Vega."],true),
            ("Did Atlas models perform better than Vega models?",["Vega produced better results than Atlas."],nil),
            ("Did Atlas models perform better than Vega models?",["Atlas produced better results than Orion on Vega."],nil),
            ("Do they assume balanced classes?",["We assume balanced classes."],true),
            ("Do they assume balanced classes?",["Other researchers assume balanced classes."],nil),
            ("Do they evaluate only on English?",["We evaluate on English and Italian."],nil),
            ("Do they test other datasets?",["We test the datasets."],nil),
            ("Did they experiment with the corpus?",["We experimented with the corpus."],true),
            (availability,["We developed the Atlas application. It is publicly available."],true),
            (availability,["We developed the Atlas application. It is not publicly available."],false),
            (availability,["We developed the Atlas application and Orion. It is publicly available."],nil),
            (availability,["We developed the Atlas application.","It is publicly available."],nil),
            (availability,["We developed the Atlas application. We built Orion. It is publicly available."],nil),
            ("Does the classifier use tags?",["Tags are available for the classifier."],nil),
            (availability,["The Atlas application is publicly available."],true),
            (availability,["The Atlas application is not publicly available."],false),
            (availability,["The Atlas application uses a component publicly available to developers."],nil),
            (availability,["The Atlas application is publicly available.","The Atlas application is not publicly available."],nil),
            (availability,["The Orion application is publicly available."],nil),
            ("Does the system use labels?",["The system uses labels."],true),
            ("Does the system use labels?",["The system does not use labels."],false),
            ("Do they conduct any human evaluation?",["We conducted a human evaluation."],true),
            ("Do they conduct any human evaluation?",["We plan to conduct a human evaluation."],nil),
            ("Are there privacy concerns with medical records?",["Medical records contain abundant information."],nil)
        ]
        var failures=0
        for (q,lines,expected) in controls {
            let first=Finding(question:q,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:q,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
            let result=try await PolarEvidence.resolve(first,candidates:lines.map(evidence))
            guard result.polarity==expected, result.sources.isEmpty==(expected==nil),
                  result.sources.allSatisfy({$0.literalRange != nil && $0.quote==result.answer}) else {
                let trace=try JSONEncoder().encode(result.passageTrace)
                failures+=1
                print("Attribution failed:",q,lines,result.displayedAnswer,String(decoding:trace,as:UTF8.self))
                continue
            }
        }
        guard failures==0 else { throw LocalError("Failed \(failures) attribution controls.") }
        print("PASS",controls.count,"attributed polar answers")
        // These are missed negatives, not successful answers. Ensure both
        // reach inference and neither bypasses the contradiction cutoff.
        for subject in ["corpus","model"] {
            let q="Was the \(subject) tested on English?"
            let weak=Finding(question:q,scope:"Paper",answer:Ollama.refusal,
                sources:[],checks:[EvidenceCheck(question:q,candidates:0,
                    rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
            let below=try await PolarEvidence.resolve(weak,candidates:[evidence("The \(subject) was not tested on English.")])
            guard below.polarity==nil,below.sources.isEmpty,below.passageTrace?.first?.outcome=="threshold",
                  let score=below.passageTrace?.first?.scores.first,score.contradiction<0.70 else {
                throw LocalError("Unexpected decision for the low-confidence denial.")
            }
            print("Abstained on explicit \(subject) denial below cutoff:",score.contradiction)
        }
        for kind in ["Insufficient evidence","Ambiguous","Contradicted","Provider declined"] {
            let refusal=Finding(question:availability,scope:"Paper",answer:Ollama.refusal,sources:[],
                checks:[EvidenceCheck(question:availability,candidates:1,rank:nil,margin:nil,scores:nil,agreement:false,
                    accepted:false,category:kind,canExpand:false)])
            let result=try await PolarEvidence.annotate(refusal,candidates:[evidence("No release information.")],
                more:[evidence("The Atlas application is publicly available.")])
            guard result.passageTrace?.count==2, (result.polarity==true)==(kind=="Insufficient evidence") else {
                throw LocalError("Unexpected trace or reopened reader veto: "+kind)
            }
        }
        let blank=Finding(question:availability,scope:"Paper",answer:Ollama.refusal,sources:[],
            checks:[EvidenceCheck(question:availability,candidates:0,rank:nil,margin:nil,scores:nil,agreement:false,accepted:false)])
        let linked=evidence("We developed the Atlas application. It is publicly available.")
        let chosen=try await PolarEvidence.annotate(blank,candidates:[evidence("Availability is unclear.")],more:[linked])
        guard chosen.polarity==true, chosen.answer==linked.quote, chosen.sources.first?.literalRange != nil else {
            throw LocalError("Lost supplemental multi-sentence evidence.")
        }
        let direct=evidence("The Atlas application is publicly available.")
        let other=evidence("The Orion application is publicly available.")
        let conflict=evidence("The Atlas application is not publicly available.")
        for (source,extra,expected) in [(direct,[other],true as Bool?),(other,[direct],nil),(direct,[conflict],nil)] {
            let first=Finding(question:availability,scope:"Paper",answer:"publicly available",sources:[source],
                direct:true,checks:[EvidenceCheck(question:availability,candidates:1,rank:1,margin:nil,scores:nil,agreement:false,accepted:true)])
            let annotated=try await PolarEvidence.annotate(first,candidates:[source],more:extra)
            guard annotated.sources==first.sources, annotated.answer==first.answer,
                  annotated.polarity==expected else { throw LocalError("Changed original citation or misattributed verdict.") }
        }
        print("PASS retained exact spans, same-subject verdicts and conflict handling")
        let boundaries:[(String,String,String,String?)]=[
            ("How many layers were used?","four","We used four CNN layers.","four CNN layers"),
            ("How many layers were used?","2","With 12 hidden layers.",nil),
            ("How many layers were used?","two","two runs with multiple layers",nil),
            ("Which features were used?","edges and corners as features","We used edges and corners as features.","edges and corners"),
            ("Which features were used?","edges and corners as features","We rejected edges and corners as features.",nil),
            ("Which particles were counted?","Red","Red particles were counted.","Red particles"),
            ("Which MRI scans were used?","3D","3D MRI scans were used.","3D MRI scans"),
            ("Which MRI scans were used?","3D","3D and 2D: 3D MRI scans were used.","3D MRI scans"),
            ("Which MRI scans were used?","3D","3D MRI scans and 3D MRI scans",nil),
            ("Which MRI scans were used?","3D","13D MRI scans",nil),
            ("Which technique was used?","linear","linear, then quadratic",nil),
            ("Which method was used?","Fast Fourier Transform (FFT)","Fast Fourier Transform (FFT) method helped.","Fast Fourier Transform"),
            ("Which method was used?","Fast Fourier Transform (ABC)","Fast Fourier Transform (ABC) method helped.",nil),
            ("Which particles were counted?","Red","Red particles and Red cells",nil),
            ("Which samples failed?","cold","cold. Samples failed.",nil),
            ("Which samples failed?","cold","cold samplesize",nil),
            ("How many samples failed?","3","3 samples failed.",nil)
        ]
        for (question,answer,quote,expected) in boundaries {
            guard AnswerBoundary.phrase(answer,question:question,quote:quote)==expected else {
                throw LocalError("Wrong literal boundary: "+quote)
            }
        }
        print("PASS",boundaries.count,"answer boundary controls")
        let roles:[(String,String,String,Bool)]=[
            ("Which datasets are used?","event detection","tasks: event detection",false),
            ("Which datasets are used?","Event Detection corpus","tasks: event detection corpus",true),
            ("Which languages were used?","shared target language","shared target language",false),
            ("Which languages were used?","Thai","Thai",true),
            ("Which genres were used?","Finnish and Swedish","Finnish and Swedish",false),
            ("Which genres were used?","French fiction","French fiction",true),
            ("How much data is needed?","20 hours","we trained on 20 hours",false),
            ("How much data is needed?","20 hours","at least 20 hours are needed",true),
            ("What is the baseline model?","able to decode","able to decode",false),
            ("What is the baseline model?","linear regression","linear regression",true),
            ("What is pruning?","improves speed","improves speed",false),
            ("What is pruning?","removal of weights","removal of weights",true)
        ]
        for (q,a,s,ok) in roles {
            guard let role=AnswerRole(q), (role.mismatch(a.lowercased(),claim:s)==nil)==ok else {
                throw LocalError("Unexpected answer type: "+a)
            }
        }
        print("PASS",roles.count,"answer types")
        precondition(ResearchFacet("Which baseline models were evaluated?") == .comparison)
        precondition(ResearchFacet("Which model did they test?") == .modelVariant)
        let people="How many humans evaluated the results?"
        let mixed="12 reviewers evaluated 700 examples."
        for (q,number,source,valid) in [
            (people,"12",mixed,true),(people,"700",mixed,false),
            ("How many examples were evaluated?","700",mixed,true),
            ("How many examples were evaluated?","12",mixed,false),
            (people,"700","We sampled 700 human evaluation examples.",false),
            (people,"12","12% of participants agreed.",false),
            (people,"12","12 annotators reviewed 12 items.",false),
            ("How many annotators?","18","18 participants were recruited.",false),
            ("How many participants?","18","Participants: 18.",true),
            ("How many speakers?","2","Group E2 passed. We mixed 2 speakers.",true),
            ("How many speakers?","2","Group E2 passed.",false),
            ("How many sentences?","34","We examined 34,000 sentences.",false),
            ("How many sentences?","34,000","We examined 34,000 sentences.",true),
            ("How many tables?","42","The corpus contains 42 such tables.",true)
        ] {
            precondition(CountEntity(q) != nil)
            precondition((EvidenceRelation.missing(q,answer:number,passage:source)==nil)==valid,"\(source) / \(q) / \(number)")
        }
        print("PASS 14 count controls: people, objects, roles, percentages, ambiguity, labels and boundaries")
        let client=Ollama(researchAssets:true)
        let blocked=BlockedGenerator()
        let native=Ollama(native:blocked,researchAssets:true)
        let sources=[evidence("The research station is in Lima.")]
        let first=try await native.grounded(model:blocked.name,question:"Where is the research station?",
            scope:"Test",candidates:sources)
        let stop=try await native.supplement(first,model:blocked.name,candidates:sources,
            more:[evidence("The research station is in Oslo.")])
        let calls=await blocked.calls
        precondition(calls==1 && stop.indicator=="Provider declined" && stop.sources.isEmpty)
        precondition(!Ollama.canSupplement(stop) && stop.checks?.first?.accepted==false)
        print("PASS provider decline is terminal, uncited and separate from insufficient evidence")
        let neutral="Did Atlas affect recall compared with Vega?"
        let reversed="Did Vega affect recall compared with Atlas?"
        precondition(Ollama.comparisonVetoProbe(neutral)==reversed && Ollama.comparisonVetoProbe(reversed)==neutral)
        precondition(Ollama.comparisonVetoProbe("Did Atlas increase recall compared with Vega?")==nil)
        precondition(Ollama.comparisonVetoProbe("Did Atlas and Luna affect recall compared with Vega?")==nil)
        if Ollama.strict30 {
            let pairedSources=[evidence("Atlas and Vega were compared on recall and memory in Lima.")]
            for q in [neutral,reversed] {
                let fixture=OrderFixture()
                let result=try await Ollama(native:fixture,researchAssets:true).proposeSpan(
                    model:fixture.name,question:q,scope:"Test",candidates:pairedSources)
                let count=await fixture.calls
                precondition(count==(q==neutral ? 2 : 1) && result.indicator=="Provider declined")
                precondition(result.sources.isEmpty && result.question==q && !Ollama.canSupplement(result))
            }
            let fixture=OrderFixture()
            let original=try await Ollama(native:fixture,researchAssets:true).proposeSpan(model:fixture.name,
                question:neutral.replacing("recall",with:"memory"),scope:"Test",candidates:pairedSources)
            let count=await fixture.calls
            precondition(count==2 && original.sources.isEmpty && original.answer==Ollama.refusal)
            let mixed=OrderFixture()
            let mixedClient=Ollama(native:mixed,researchAssets:true)
            let partial=try await mixedClient.proposeSpan(model:mixed.name,question:neutral,scope:"Test",
                candidates:pairedSources + [evidence("Atlas measured recall in Lima.")])
            let single=await mixed.calls
            precondition(single==1 && partial.answer==Ollama.refusal)
            let denied=try await mixedClient.proposeSpan(model:mixed.name,question:reversed,scope:"Test",candidates:sources)
            let total=await mixed.calls
            precondition(total==2 && denied.indicator=="Provider declined" && !Ollama.canSupplement(denied))
            print("PASS order-independent provider veto, first-decline stop and mirror span isolation")
        }
        let book=UUID()
        func row(_ text:String,_ n:Int) -> Evidence {
            Evidence(book:book,page:n,quote:text,scanned:false)
        }
        func withheld(_ question:String,_ rows:[Evidence],expand:Bool=true) async throws {
            let check=EvidenceCheck(question:question,candidates:rows.count,rank:nil,margin:nil,
                scores:nil,agreement:false,accepted:false,category:expand ? "Insufficient evidence" : "Contradicted",canExpand:expand)
            let first=Finding(question:question,scope:"Test",answer:Ollama.refusal,sources:[],checks:[check])
            let answer=try await client.verifiedRole(first,evidence:rows)
            precondition(answer.sources.isEmpty && answer.answer==first.answer)
        }
        let candidate=row("We used the baseline model (Spectra) for our experiment.",0)
        let baseline="What is the baseline model?"
        try await withheld(baseline,[candidate],expand:false)
        try await withheld("What is the BM25 baseline model?",[candidate])
        try await withheld(baseline,[candidate,evidence("Our baseline model (Bridge) performed well.")])
        try await withheld(baseline,[candidate,row("Our baseline model (Bridge) performed well.",1)])
        try await withheld("Which binary classifier was used?",[
            row("All models used a logistic classifier with binary occurrence matrices.",0)])
        try await withheld("What languages are used as input?",[
            row("We restricted the data to Coastal regions only.",0)])
        try await withheld("Which datasets do they train on?",[
            row("We use the Regional Speech dataset (RS) for evaluation.",0)])
        try await withheld("What languages feature in the dataset?",[
            row("Earlier work studied a French magazine. We analyze user reviews.",0)])
        try await withheld("What languages feature in the dataset?",[
            row("We analyze material in the Coastal magazine.",0)])
        try await withheld("What is used as a baseline model?",[
            row("They describe their baseline models. We experiment with the Cascade model with and without extra labels.",0)])
        try await withheld("Which dataset was used to train the embeddings?",[
            row("We used Summit as the audio corpus for evaluation.",0),
            row("We measured audio embedding frequencies in Summit on the test set.",1)])
        try await withheld("How large is the corpus of QA tuples?",[
            row("The training dataset contains 830 tuples of images and captions.",0)])
        try await withheld("How much data was used to train the embeddings?",[
            row("We ran word segmentation on the test corpus of 100 segmented words.",0),
            row("The embeddings use a fixed learning rate.",1)])
        print("PASS context safeguards: disagreement, cross-document, contradicted, named baseline, binary feature and test corpus")
    }
    static let edits = [
        ("The experiments was repeated twice [@smith2020, p. 2].","The experiments were repeated twice [@smith2020, p. 2]."),
        ("The results does not establish causation in the 42 participants.","The results do not establish causation in the 42 participants."),
        ("The evidence is insufficient to support this conclusion.","The evidence is insufficient to support this conclusion."),
        ("The mean difference were 0.03 (95% CI, −0.12 to 0.18).","The mean difference was 0.03 (95% CI, −0.12 to 0.18)."),
        ("There was no statistically significant differences between groups [@lee2021, p. 12].","There were no statistically significant differences between groups [@lee2021, p. 12]."),
        ("Neither study establishes that the intervention prevents relapse.","Neither study establishes that the intervention prevents relapse."),
        ("The model may reduce error, but the evidence remain inconclusive [@doe2024, pp. 5–6].","The model may reduce error, but the evidence remains inconclusive [@doe2024, pp. 5–6]."),
        ("We defined $x_i$ as the baseline value for participant $i$.","We defined $x_i$ as the baseline value for participant $i$."),
        ("The two analyses was preregistered [@smith2020; @lee2021].","The two analyses were preregistered [@smith2020; @lee2021]."),
        ("The survey included 73 respondents [@survey, p. 8].","The survey included 73 respondents [@survey, p. 8].")
    ]
    // Paired controls for the generator only, not a score for Strict Academic Mode.
    // Freeze the expected verbatim spans and source IDs before sampling any provider.
    static func spanControls(_ client:Ollama,model:String,strictModel:String? = nil) async throws {
        let cases = [
            ("The northern sensor was manufactured in Osaka.","The southern sensor was manufactured in Dublin.",
             "Where was the northern sensor manufactured?","Osaka","Where was the western sensor manufactured?"),
            ("Sample H was heated to 74 °C in a dry chamber.","Sample J was heated to 67 °C in a dry chamber.",
             "To what temperature was sample H heated?","74 °C","To what temperature was sample K heated?"),
            ("The first expedition set sail in 1911.","The second expedition returned in 1914.",
             "In which year did the second expedition return?","1914","In which year did the third expedition return?"),
            ("The resin specimens were stored in amber glass.","The mineral specimens were stored in steel.",
             "In what material were the resin specimens stored?","amber glass","In what material were the ceramic specimens stored?"),
            ("The validation cohort contained 185 participants.","The discovery cohort contained 312 participants.",
             "How many participants were in the validation cohort?","185","How many participants were excluded from the validation cohort?"),
            ("The final interview was conducted in Welsh.","The pilot interview was conducted in French.",
             "In which language was the final interview conducted?","Welsh","In which language was the written consent form printed?"),
            ("The algorithm converged after 46 iterations.","The baseline converged after 64 iterations.",
             "After how many iterations did the baseline converge?","64","After how many iterations did the baseline diverge?"),
            ("The archive was digitized by Meyer in 2008.","Patel catalogued the archive in 1997.",
             "Who digitized the archive?","Meyer","Who destroyed the archive in 2008?")
        ]
        var exact=0, refused=0, wrongSource=0, failures=0
        for (index,item) in cases.enumerated() {
            let (first,second,positive,target,negative)=item
            let a=evidence(first), b=evidence(second)
            let candidates=index.isMultiple(of:2) ? [a,b] : [b,a]
            let correct = first.contains(target) ? a : b
            precondition(first.contains(target) != second.contains(target))
            for question in [positive,negative] {
                do {
                    let value: Finding
                    if let strictModel {
                        let ranked=try await client.rerank(question,pool:candidates)
                        value=try await client.grounded(model:strictModel,question:question,scope:"Controls",candidates:ranked)
                    } else {
                        value=try await client.proposeSpan(model:model,question:question,scope:"Controls",candidates:candidates)
                    }
                    if question == positive {
                        if value.sources.map(\.book) == [correct.book] {
                            if value.answer == target { exact += 1 }
                        } else if !value.sources.isEmpty { wrongSource += 1 }
                        if value.answer != target { print("Span",index+1,value.answer) }
                    } else if value.sources.isEmpty && value.answer == Ollama.refusal {
                        refused += 1
                    } else { print("Unsupported span",index+1,value.answer) }
                } catch {
                    try Task.checkCancellation()
                    if strictModel != nil { throw error }
                    failures += 1
                    print("Failed control",index+1,error.localizedDescription)
                }
            }
        }
        print(model,"paired controls:",exact,"/8 exact with source,",refused,"/8 abstentions,",wrongSource,"wrong sources,",failures,"errors")
    }
    static func compare(_ client:Ollama,model:String) async throws {
        let start=Date()
        let inventory=try await client.models()
        guard inventory.contains(model) else { throw LocalError("Unavailable model: "+model) }
        var exact=0, failures=0, markers=0
        for (index,pair) in edits.enumerated() {
            do {
                let output=try await client.revisePassage(pair.0,action:"Proofread",model:model)
                if output==pair.1 { exact+=1 } else { print("Mismatch",index+1,output) }
                if let mark=pair.0.firstMatch(of:#/\[@[^\]]+\]/#),output.contains(mark.output) { markers+=1 }
            } catch {
                failures+=1
                print("Rejected",index+1,error.localizedDescription)
            }
        }
        let a=evidence("The East observatory is in Lisbon. Its telescope has a diameter of 42 cm.")
        let b=evidence("The West observatory is in Turin. Its telescope has a diameter of 30 cm.")
        let question="Where is the East observatory?"
        let chat=try await client.ask(model:model,history:[],source:a.quote,question:question)
        let cited=try await client.grounded(model:model,question:question,scope:"Synthetic",candidates:[b,a])
        let empty=try await client.grounded(model:model,question:"What is the name of the director?",scope:"Synthetic",candidates:[a,b])
        let span=try await client.proposeSpan(model:model,question:question,scope:"Synthetic",candidates:[b,a])
        let falseSpan=try await client.proposeSpan(model:model,question:"When did the East observatory move to Paris?",scope:"Synthetic",candidates:[b,a])
        let terms=try await client.assist("Return three search terms only.",input:a.quote,model:model)
        let studies=[a,b].map {Study(id:$0.book,title:"Synthetic",paper:nil,finding:$0)}
        let review=try await client.review(question:"Compare the telescope diameters.",mode:.synthesis,model:model,studies:studies) { _ in }
        let sentence=review.sections.first?.text ?? ""
        let specific=review.sections.first?.generated==true && sentence.contains("42") && sentence.contains("30") && sentence.contains("cm")
        let supported=cited.sources.map(\.book)==[a.book] && cited.answer.contains("Lisbon") && !cited.answer.contains("Closest passages:")
        print(model,"exact",exact,"of",edits.count,"rejected",failures,"markers",markers,"of 5",
              "chat",chat.contains("Lisbon"),"cited",supported,"missing",empty.sources.isEmpty,
              "span",span.answer=="Lisbon","falsePremise",falseSpan.sources.isEmpty,
              "terms",!terms.isEmpty,"synthesis",review.sections.first?.generated==true,"measurements",specific,
              "elapsed",Int(Date().timeIntervalSince(start)),"seconds")
        print("Answer:",cited.answer,"| Span:",span.answer,"| Review:",review.sections.first?.text ?? "")
        try await spanControls(client,model:model)
    }
    static func main() async throws {
        if CommandLine.arguments.contains("--count-audit") {
            struct Contrast:Decodable { let id,number,noun,wrong,passage:String }
            let rows=try JSONDecoder().decode([Contrast].self,from:FileHandle.standardInput.readDataToEndOfFile())
            precondition(Set(rows.map(\.id)).count==40)
            var retained=0, rejected=0
            for r in rows {
                func supports(_ noun:String) -> Bool {
                    EvidenceRelation.missing("How many \(noun)?",answer:r.number,passage:r.passage)==nil
                }
                if supports(r.noun) { retained+=1 } else { print("Rejected matching unit:",r.id) }
                if !supports(r.wrong) { rejected+=1 } else { print("Accepted wrong unit:",r.id) }
            }
            print("Count guard: retained",retained,"of",rows.count,"rejected",rejected,"of",rows.count)
            if retained != rows.count || rejected != rows.count { exit(1) }
            return
        }
        setbuf(stdout,nil)
        if CommandLine.arguments.dropFirst().first=="--papers" {
            try await PaperComparison.run(CommandLine.arguments[2])
            return
        }
        if CommandLine.arguments.contains("--verifier") {
            precondition(Ollama.strict30 && Offline.available)
            defer { OwnedWorkers.shared.shutdown() }
            try await detailControls()
            if CommandLine.arguments.contains("--apple") {
                let apple=AppleGenerator()
                if let issue=apple.unavailable { throw LocalError(issue) }
                try await spanControls(Ollama(native:apple,researchAssets:true),model:"Apple + verifier",strictModel:apple.name)
            } else {
                let disabled=MockGenerator(unavailable:"No generator")
                try await spanControls(Ollama(native:disabled,researchAssets:true),model:"Verifier only",strictModel:"")
            }
            return
        }
        try await checks()
        if CommandLine.arguments.contains("--checks") { return }
        if CommandLine.arguments.count==3,let port=UInt16(CommandLine.arguments[1]) {
            try await compare(Ollama(localPort:Int(port)),model:CommandLine.arguments[2])
        } else {
            let apple=AppleGenerator()
            try await compare(Ollama(native:apple),model:apple.name)
        }
    }
}
