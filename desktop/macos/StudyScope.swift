import Foundation

// Structural checks never replace the original question or evidence sent
// to preflight and NLI. A prefix can only qualify the whole comparison.
enum StudyScope {
    struct Prefix {
        let population,phase:String?
        let statement:String

        func endpoint(in outcome:String) -> String? {
            var body=outcome
            if let phase {
                guard body.hasSuffix(" "+phase) else { return nil }
                body.removeLast(phase.count+1)
            }
            if let population {
                guard let suffix=[" in "," among "].map({ $0+population }).first(where:{ body.hasSuffix($0) })
                else { return nil }
                body.removeLast(suffix.count)
            }
            return body.isEmpty ? nil : body
        }
    }

    static func prefix(_ text:String) -> Prefix? {
        guard let split=text.firstIndex(of:","),text.distance(from:text.startIndex,to:split)<=110 else { return nil }
        let header=text[..<split]
        guard let m=header.wholeMatch(of:#/(?:(?:among|in) ((?:(?:older|younger|elderly|adult|postmenopausal|premenopausal) )?(?:adults|women|men|children|patients|participants|responders|nonresponders)(?: aged \d+(?:-\d+)? years)?))?(?: )?((?:during (?:the )?(?:randomized phase|double-blind phase|open-label (?:extension|phase)|follow-up|washout period)|after (?:the )?crossover))?/#),
              m.1 != nil || m.2 != nil else { return nil }
        let statement=text[text.index(after:split)...].trimmingCharacters(in:.whitespaces)
        return Prefix(population:m.1.map(String.init),phase:m.2.map(String.init),
                      statement:statement.replacing(#/^the /#,with:""))
    }

    // Local headings and explicit scope declarations limit the following
    // sentence. It cannot be scored as a context-free finding.
    static func restrictsFollowing(_ prior:String) -> Bool {
        let s=prior.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        return s.contains(#/^(?:the )?(?:following |these )?(?:results|analyses|analysis|estimates) (?:are|were|was|is) (?:restricted|limited|confined) to\b/#) ||
            s.contains(#/^(?:the )?(?:post hoc subgroup analysis|open-label extension|follow-up phase|crossover phase|within-group (?:change|analysis)|subgroup results):$/#)
    }

    struct Changes {
        let metric,first,second:String
        let x,y:Double
        let predicate,test:String

        func direction(forward:Bool) -> TrialComparison.Direction? {
            guard StudyScope.valid(test) else { return nil }
            if predicate=="not significant" {
                guard let p=test.firstMatch(of:#/^p\s*(?:=|>)\s*(\S+)$/#),
                      let value=Double(p.1),value>=0.05 else { return nil }
                return .notSignificant
            }
            guard let p=test.firstMatch(of:#/^p\s*([=<])\s*(\S+)$/#),
                  let value=Double(p.2),value<0.05 || (value==0.05 && p.1=="<"),
                  x != y,(x>y)==(predicate=="higher") else { return nil }
            return (x>y)==forward ? .higher : .lower
        }
    }

    // A pair of within-arm tests, even a significant and a nonsignificant
    // one, is not evidence for a between-arm difference. Only accept a
    // separate explicit comparison that binds the same signed changes.
    static func changes(_ s:String) -> Changes? {
        guard s.contains("between-group"),s.contains("from baseline"),
              let m=s.wholeMatch(of:#/((?:mean )?change in [\p{L}0-9 -]+? from baseline) was ([+−-]?\d+(?:\.\d+)?) in ([\p{L}0-9 -]+?) \(within-group (p\s*[<=>]\s*[\d.]+)\) and ([+−-]?\d+(?:\.\d+)?) in ([\p{L}0-9 -]+?) \(within-group (p\s*[<=>]\s*[\d.]+)\); (?:the )?between-group difference in change was (not significant|significantly (?:higher|lower) in [\p{L}0-9 -]+? than in [\p{L}0-9 -]+?) \((p\s*[<=>]\s*[\d.]+)\)/#),
              m.3 != m.6,valid(String(m.4)),valid(String(m.7)),valid(String(m.9)),
              let x=Double(m.2.replacing("−",with:"-")),x.isFinite,
              let y=Double(m.5.replacing("−",with:"-")),y.isFinite else { return nil }
        var predicate=String(m.8)
        if let p=predicate.wholeMatch(of:#/significantly (higher|lower) in (.+) than in (.+)/#) {
            guard p.2==m.3,p.3==m.6 else { return nil }
            predicate=String(p.1)
        }
        return Changes(metric:String(m.1),first:String(m.3),second:String(m.6),
                       x:x,y:y,predicate:predicate,test:String(m.9))
    }

    private static func valid(_ test:String) -> Bool {
        guard let match=test.wholeMatch(of:#/(?i)p\s*([<=>])\s*(0?\.\d+|1(?:\.0+)?)/#),
              let p=Double(match.2),p>0,p<=1 else { return false }
        return p<1 || match.1 != ">"
    }

    private typealias Record=TrialReconstruction
    private typealias Field=TrialReconstruction.Field
    private typealias Anchor=TrialReconstruction.Anchor

    private static func admissible(_ row:Evidence) -> Bool {
        TrialGlossary.allowed(row) && row.literalRange != nil &&
        !TrialMeasurement.unsafeScale(row.quote) && !PolarEvidence.nonAssertion(row.quote) &&
        !row.quote.lowercased().contains(#/\b(?:might|could|would|if|unless|hypothesi[sz]ed|previous study|other trial|expected|planned)\b/#)
    }

    static func review(_ frame:TrialComparison,sentences:[Evidence]) throws -> TrialReconstruction? {
        guard (frame.unambiguous || frame.hasEncodedHours),frame.measurement.unit==nil,
              let head=sentences.first,sentences.allSatisfy({ $0.book==head.book &&
                  $0.origin?.digest==head.origin?.digest }) else { return nil }
        if frame.outcome.contains("within ") {
            return try windows(frame,sentences)
        }
        guard frame.measurement.visit==nil else { return nil }
        if frame.measurement.name.hasPrefix("absolute ") {
            return try strata(frame,sentences)
        }
        if frame.intervention.hasSuffix(")") && frame.comparator.hasSuffix(")") {
            return try phases(frame,sentences)
        }
        return try withinArms(frame,sentences)
    }

    // Abbreviations in a prompt are hypotheses, not evidence. A document
    // must name the term exactly and cannot assign another expansion to it.
    private static func definition(_ term:String,_ code:String,_ rows:[Evidence]) throws -> Evidence? {
        var key:Evidence?
        for row in rows where row.quote.contains("("+code+")") {
            try Task.checkCancellation()
            for hit in row.quote.matches(of:#/ \(([A-Z][A-Z0-9]{0,9})\)/#) where hit.1==code {
                let prefix=row.quote[..<hit.range.lowerBound]
                if let expansion=TrialGlossary.expansion(before:prefix,short:code),
                   expansion != term.replacing("-",with:" ") { return nil }
            }
            guard key==nil,admissible(row),
                  let span=row.quote.range(of:term+" ("+code+")",options:.caseInsensitive),
                  row.quote[span].hasSuffix("("+code+")"),
                  span.lowerBound==row.quote.startIndex || !row.quote[row.quote.index(before:span.lowerBound)].isLetter
            else { continue }
            var proof=row
            proof.mark(String(row.quote[span]),question:"")
            if proof.literalRange != nil { key=proof }
        }
        return key
    }

    private static func labeled(_ arm:String) -> (term:String,key:String)? {
        guard let m=arm.wholeMatch(of:#/([\p{L}-]+(?: [\p{L}-]+){0,7}) \(([a-z]{1,8})\)/#) else { return nil }
        return (String(m.1),m.2.uppercased())
    }

    // Resolve only an explicitly declared comparison. The shortened
    // quoted name must be the unique first word of the treatment label.
    private static func strata(_ frame:TrialComparison,_ rows:[Evidence]) throws -> Record? {
        var metric=frame.measurement.name
        var anchors=[Anchor]()
        if let m=metric.wholeMatch(of:#/absolute ([\p{L} -]+) \(([a-z]{2,8})\) ([\p{L} -]+)/#) {
            guard let proof=try definition(String(m.1),m.2.uppercased(),rows) else { return nil }
            metric="absolute "+m.2+" "+m.3
            anchors.append(Anchor(role:"Outcome definition",source:proof))
        }
        var arms=[frame.intervention,frame.comparator]
        if let quoted=frame.intervention.wholeMatch(of:#/[“"]([\p{L}-]+) [\p{L} -]+[”"] with [\p{L}-]+/#) {
            let matches=rows.filter { row in
                let text=row.quote.lowercased()
                return admissible(row) && text.hasPrefix("patients on "+frame.intervention+" (n = ") &&
                    text.contains("were compared with the corresponding quartiles on ") &&
                    text.contains("“"+frame.comparator+"” (n = ")
            }
            guard matches.count==1,let method=matches.first else { return nil }
            anchors.append(Anchor(role:"Treatment and comparator",source:method))
            arms[0]=String(quoted.1)
        }
        guard Set(arms).count==2 else { return nil }
        var found:Record?
        for row in rows where row.quote.localizedCaseInsensitiveContains(metric) {
            try Task.checkCancellation()
            guard admissible(row) else { continue }
            let clauses=row.quote.split(separator:";",omittingEmptySubsequences:false)
            guard let first=clauses.first,clauses.count<=2,
                  clauses.count==1 || clauses[1].lowercased().hasPrefix(" relative risk reduction ") else { continue }
            // Demographic parentheticals name the arms too. Exclude them
            // from value extraction and require their order to agree.
            let ages=first.matches(of:#/ \(mean age \d+ ?± ?\d+(?: years)? and \d+ ?± ?\d+ years in (?:the )?[“"]([\p{L} -]+)[”"] and [“"]([\p{L} -]+)[”"], respectively\)/#)
            guard ages.isEmpty || ages.count==2 else { continue }
            var statement=String(first)
            for age in ages { statement=statement.replacing(String(age.0),with:"") }
            let parts=statement.split(separator:",",omittingEmptySubsequences:false)
            guard parts.count==2,
                  let a=parts[0].wholeMatch(of:#/(?i)(?:in|among) (?:the )?((?:elderly|older|younger|male|female)(?: patients| adults)?|women|men),? (?:the )?([\p{L} -]+?) between [“"]?([\p{L} -]+?)[”"]? and [“"]?([\p{L} -]+?)[”"]? was (\d+(?:\.\d+)?%) \((p\s*[<=>]\s*[\d.]+)\)/#),
                  let b=parts[1].wholeMatch(of:#/(?i) (?:while|whereas) (?:in|among) (?:the )?((?:elderly|older|younger|male|female)(?: patients| adults)?|women|men) (?:this|it) was (\d+(?:\.\d+)?%) \((p\s*[<=>]\s*[\d.]+)\)\.?/#),
                  a.2.lowercased()==metric,[a.3.lowercased(),a.4.lowercased()]==arms else { continue }
            let strata=Set([a.1,b.1].map { population in
                String(population.lowercased().prefix(while:{ $0 != " " })).replacing("elderly",with:"older")
            })
            guard found==nil,ages.allSatisfy({ [$0.1.lowercased(),$0.2.lowercased()]==arms }),
                  strata==["older","younger"] || strata==["women","men"] || strata==["female","male"],
                  valid(String(a.6)),valid(String(b.3)),
                  [a.5,b.2].allSatisfy({ (Double($0.dropLast()) ?? .infinity)<=100 }) else { return nil }
            let fields=[Field("First population",String(a.1)),Field("First absolute estimate",String(a.5)),
                        Field("First test",String(a.6)),Field("Second population",String(b.1)),
                        Field("Second absolute estimate",String(b.2)),Field("Second test",String(b.3))]
            found=Record(kind:.strata,endpoint:String(a.2),fields:fields,
                         anchors:anchors+[Anchor(role:"Subgroup results",source:row)])
        }
        return found
    }

    private static func phases(_ frame:TrialComparison,_ rows:[Evidence]) throws -> Record? {
        guard let a=labeled(frame.intervention),let b=labeled(frame.comparator),a.key != b.key,
              let active=try definition(a.term,a.key,rows),let control=try definition(b.term,b.key,rows)
        else { return nil }
        let assignments=rows.filter {
            admissible($0) && $0.quote.contains(#/\bwere randomi[sz]ed to /#) &&
                ($0.quote.hasSuffix(" to "+a.key+" or "+b.key+".") || $0.quote.hasSuffix(" to "+b.key+" or "+a.key+"."))
        }
        guard assignments.count==1,let setup=assignments.first else { return nil }
        var found:Record?
        for (main,later) in zip(rows,rows.dropFirst()) where later.quote.contains("after the main study") {
            try Task.checkCancellation()
            guard main.page==later.page,let start=main.offset,let next=later.offset,
                  (1...3).contains(next-start-main.quote.utf16.count),admissible(main),admissible(later),
                  let trial=main.quote.wholeMatch(of:#/Compared (?:with|to) those randomi[sz]ed to ([A-Z]+), ([A-Z]+) participants reported (.+)\./#),
                  trial.1==b.key,trial.2==a.key,
                  let follow=later.quote.wholeMatch(of:#/([A-Z]+) participants who elected to try ([A-Z]+) for ([1-9]\d*[- ](?:days|weeks|months)) after the main study reported (?:reductions|improvements|changes) in [\p{L} -]+? for ([\p{L} -]+?) and ([\p{L} -]+?) \((\d+(?:\.\d+)?%) and (\d+(?:\.\d+)?%), respectively\)\./#),
                  follow.1==b.key,follow.2==a.key else { continue }
            let outcomes=[follow.4.lowercased(),follow.5.lowercased()]
            let rates=[follow.6,follow.7]
            // Bound the two statistics before parsing either one. A
            // missing test must not borrow the next endpoint's p-value.
            let clauses=trial.3.components(separatedBy:", and ")
            let estimates=clauses.compactMap { part in
                part.wholeMatch(of:#/a (\d+(?:\.\d+)?%) (?:improvement|reduction|change) in ([\p{L} -]+?) \([^;]+;\s*([pP]\s*[=<>]\s*[\d.]+)\)(?:, (?:a )?(?:small|medium|large) effect \(d\s*=\s*[-−]?\d+(?:\.\d+)?\))?/#)
            }
            guard clauses.count==2,estimates.count==2,Set(outcomes).count==2,estimates.map({ $0.2.lowercased() })==outcomes,
                  let k=outcomes.firstIndex(of:frame.measurement.name) else { continue }
            guard found==nil,estimates.allSatisfy({ valid(String($0.3)) }),
                  (rates+estimates.map(\.1)).allSatisfy({ (Double($0.dropLast()) ?? .infinity)<=100 })
            else { return nil }
            let fields=[Field("Randomized estimate",String(estimates[k].1)),
                        Field("Randomized test",String(estimates[k].3)),
                        Field("Voluntary follow-up",String(follow.3)),
                        Field("Follow-up estimate",String(rates[k]))]
            found=Record(kind:.studyPhases,endpoint:String(estimates[k].2),fields:fields,anchors:[
                Anchor(role:"Intervention",source:active),Anchor(role:"Comparator",source:control),
                Anchor(role:"Randomization",source:setup),Anchor(role:"Randomized result",source:main),
                Anchor(role:"Elective follow-up",source:later)])
        }
        return found
    }

    private static func withinArms(_ frame:TrialComparison,_ rows:[Evidence]) throws -> Record? {
        let roles=[frame.intervention,frame.comparator]
        let metric=frame.measurement.name
        var found:Record?
        for row in rows where row.quote.localizedCaseInsensitiveContains(metric) {
            try Task.checkCancellation()
            guard admissible(row) else { continue }
            if let pair=row.quote.wholeMatch(of:#/(?i)(?:the )?([\p{L}0-9 -]+?) (?:changed|increased|decreased) from baseline in (?:the )?([\p{L}0-9 -]+?) \((?:within-group )?(p\s*[<=>]\s*[\d.]+)\) and (?:in )?(?:the )?([\p{L}0-9 -]+?) \((?:within-group )?(p\s*[<=>]\s*[\d.]+)\)\./#),
               pair.1.lowercased()==metric,Set([pair.2.lowercased(),pair.4.lowercased()])==Set(roles) {
                guard found==nil,valid(String(pair.3)),valid(String(pair.5)) else { return nil }
                found=Record(kind:.withinArms,endpoint:String(pair.1),fields:[
                    Field("First arm",String(pair.2)),Field("First baseline test",String(pair.3)),
                    Field("Second arm",String(pair.4)),Field("Second baseline test",String(pair.5))],
                    anchors:[Anchor(role:"Changes from baseline",source:row)])
                continue
            }
            guard let m=row.quote.wholeMatch(of:#/(?i)in both (placebo )?([\p{L}-]+) formulations, significant (?:intra-[\p{L}-]+|within-subject) differences in ([\p{L} -]+) were observed between (?:the )?(?:averaged )?baseline and (?:the )?(\d+ (?:hours?|days?|weeks?) post-[\p{L}-]+) timepoint, with ([\p{L}-]+) (?:inducing|showing) (more|fewer) changes (.+) than ([\p{L}-]+) (.+?)(?: \(two-tailed, paired t test, [^()]+\))?\./#),
                  m.3.lowercased()==metric,m.5.lowercased() != m.8.lowercased() else { continue }
            let suffix=" "+m.2.lowercased()
            guard roles.allSatisfy({ $0.hasSuffix(suffix) }) else { continue }
            let names=roles.map { String($0.dropLast(suffix.count)) }
            var anchors=[Anchor]()
            var matched=Set<String>()
            for name in [m.5,m.8] {
                if names.contains(name.lowercased()) { matched.insert(name.lowercased());continue }
                guard name.wholeMatch(of:#/[A-Z]{2,8}/#) != nil else { return nil }
                let proofs=try names.compactMap { term -> (String,Evidence)? in
                    guard let proof=try definition(term,String(name),rows) else { return nil }
                    return (term,proof)
                }
                guard proofs.count==1,let (term,proof)=proofs.first else { return nil }
                matched.insert(term)
                anchors.append(Anchor(role:"Formulation definition",source:proof))
            }
            guard matched==Set(names) else { continue }
            let fraction=#/^\((\d+)\/(\d+)(?: [\p{L}-]+)? \((\d+(?:\.\d+)?)%\), ([pP]\s*[<=>]\s*[\d.]+)\)$/#
            guard found==nil,let a=m.7.wholeMatch(of:fraction),let b=m.9.wholeMatch(of:fraction),
                  let x=Double(a.1),let y=Double(b.1),let n=Double(a.2),n.isFinite,n>0,a.2==b.2,
                  x<=n,y<=n,x != y,(x>y)==(m.6.lowercased()=="more"),
                  valid(String(a.4)),valid(String(b.4)) else { return nil }
            for (count,rate) in [(x,a.3),(y,b.3)] {
                let digits=rate.split(separator:".").dropFirst().first?.count ?? 0
                guard let printed=Double(rate),printed<=100,
                      abs(100*(count/n)-printed)<=0.5*pow(10.0,-Double(digits))+1e-10 else { return nil }
            }
            var fields=[Field("Timepoint",String(m.4)),Field("First formulation",String(m.5)),
                        Field("First baseline result",String(m.7)),Field("Second formulation",String(m.8)),
                        Field("Second baseline result",String(m.9))]
            if let placebo=m.1 { fields.insert(Field("Formulations",String(placebo)+m.2+" formulations"),at:0) }
            found=Record(kind:.withinArms,endpoint:String(m.3),fields:fields,
                         anchors:anchors+[Anchor(role:"Within-subject results",source:row)])
        }
        return found
    }

    private static func windows(_ frame:TrialComparison,_ rows:[Evidence]) throws -> Record? {
        let outcome=frame.outcome.replacing("&nbsp;",with:" ")
        guard let query=outcome.wholeMatch(of:#/([\p{L} -]+) within (\d+)\s*(?:h|hours?)/#),
              let a=labeled(frame.intervention),let b=labeled(frame.comparator),a.key != b.key,
              let active=try definition(a.term,a.key,rows),let control=try definition(b.term,b.key,rows)
        else { return nil }
        var assignment:Evidence?,found:Record?
        for row in rows where row.quote.contains("random") {
            try Task.checkCancellation()
            // NLTokenizer can merge an objective with a sentence starting
            // in an enrollment count. Retain the allocation's real offset.
            var source=row
            if let boundary=row.quote.firstMatch(of:#/\.[ \t]+(?=\d+ (?:patients|participants|subjects|volunteers) (?:with|were) )/#),
               let offset=row.offset {
                let text=String(row.quote[boundary.range.upperBound...])
                source=Evidence(book:row.book,page:row.page,quote:text,scanned:row.scanned,
                    offset:offset+row.quote[..<boundary.range.upperBound].utf16.count,origin:row.origin,answerSpan:text)
            }
            guard admissible(source),
                  let m=source.quote.wholeMatch(of:#/[^;]+ were randomi[sz]ed to ([A-Z]+) (\d+(?:\.\d+)?\s*mg) or ([A-Z]+) (\d+(?:\.\d+)?\s*mg)\./#),
                  Set([String(m.1),String(m.3)])==Set([a.key,b.key]) else { continue }
            guard assignment==nil,m.2==m.4 else { return nil }
            assignment=source
        }
        guard let setup=assignment else { return nil }
        for row in rows where row.quote.contains("especially") {
            try Task.checkCancellation()
            guard admissible(row),
                  let m=row.quote.wholeMatch(of:#/([\p{L} -]+?) (within (\d+)\s*(?:h|hours?)) was (?:better|worse) for ([A-Z]+) especially (between (\d+) and (\d+)\s*(?:h|hours?)) \(([pP]\s*[=<>]\s*[\d.]+)\)\./#),
                  m.1.lowercased()==query.1,m.3==query.2,[a.key,b.key].contains(String(m.4))
            else { continue }
            guard found==nil,let from=Int(m.6),let to=Int(m.7),let total=Int(m.3),
                  from<to,to<=total,to-from<total,valid(String(m.8)) else { return nil }
            found=Record(kind:.timeWindows,endpoint:String(m.1),fields:[
                Field("Overall window",String(m.2)),Field("Named arm",String(m.4)),
                Field("Highlighted interval",String(m.5)),Field("Reported test",String(m.8))],
                anchors:[Anchor(role:"Intervention",source:active),Anchor(role:"Comparator",source:control),
                         Anchor(role:"Allocation",source:setup),Anchor(role:"Timing",source:row)])
        }
        return found
    }
}
