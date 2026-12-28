import AppKit
import Metal

enum Acceptance {
    static func endurance(_ library: Library) async throws {
        let engine = Research()
        let paths = ["../../docs/architecture/SMART_READER_DATABASE_GUIDE.pdf",
                     "../../tests/fixtures/corpus/sentinel-gap-3p.pdf",
                     "../../tests/fixtures/corpus/sentinel-5p.pdf",
                     "../../tests/fixtures/corpus/sentinel-30p.pdf"]
        var pages = 0
        for path in paths {
            let source = URL(fileURLWithPath: path)
            let book = Book(name: source.lastPathComponent, ext: "pdf")
            try FileManager.default.copyItem(at: source, to: library.file(book))
            let count = try library.read(book).pageCount
            let start = ContinuousClock.now
            _ = try await engine.index(book, in: library)
            let rows = await engine.passages(book.id)
            try require(!rows.isEmpty, "PDF not indexed: " + path)
            print("METRIC PDF", book.title, count, rows.count, start.duration(to: .now))
            pages += count
        }
        let start = ContinuousClock.now
        var iterations = 0
        var peak = 0
        while start.duration(to: .now) < .seconds(90) {
            _ = await engine.search("reader database \(iterations % 101)")
            peak = max(peak, ProcessInfo.processInfo.thermalState.rawValue)
            iterations += 1
            try await Task.sleep(for: .milliseconds(30))
        }
        var stats = rusage()
        getrusage(RUSAGE_SELF, &stats)
        print("METRIC 90s stress", pages, "pages", iterations, "searches, peak thermal", peak, "max RSS", stats.ru_maxrss)
    }
    static func require(_ ok: Bool, _ message: String) throws {
        if !ok { throw LocalError(message) }
    }
    static func fixtures(_ base: URL) async throws {
        var quotes = 0, numbers = 0, falseAlerts = 0
        for i in 1...500 {
            let source = "The trial observed \(i) participants with \(i+1).2 mg and \(i+2)% change; p = 0.03."
            let edited = source.replacingOccurrences(of: "observed", with: "enrolled")
            if Integrity.issues("“\(edited)”", source).contains(where: { $0.hasPrefix("Quotation") }) { quotes += 1 }
            let altered = [source.replacingOccurrences(of: " mg", with: " g"),
                source.replacingOccurrences(of: ".2 mg", with: ".3 mg"),
                source.replacingOccurrences(of: "0.03", with: "0.30"),
                source.replacingOccurrences(of: "\(i) participants", with: "\(i+7) participants"),
                source.replacingOccurrences(of: "\(i+2)%", with: "\(i+3)%")][i % 5]
            if Integrity.issues(altered, source).contains(where: { $0.hasPrefix("Unmatched") }) { numbers += 1 }
            if !Integrity.issues("“\(source)”", source).isEmpty { falseAlerts += 1 }
        }
        print("METRIC changed quotes \(quotes)/500 numbers \(numbers)/500 control alerts \(falseAlerts)/500")
        try require(quotes >= 495 && numbers >= 490 && falseAlerts == 0, "Integrity fixture targets missed")
        try require(Integrity.sentences("First claim. Second claim. [@Key, p. 2]").count == 2, "Citation sentence split failed")
        try require(Integrity.issues("Smoking causes changes.", "Survey found a correlation.").contains(where: { $0.contains("Causal") }), "Causal flag missing")
        var decision = Project.Decision()
        decision.firstVote = .included
        decision.secondVote = .excluded
        try require(decision.disputed, "Reviewer disagreement missing")
        let root = base.appendingPathComponent("Acceptance")
        let library = Library(root: root)
        let lease = LibraryLease()
        try lease.claim(root)
        defer { withExtendedLifetime(lease) {} }
        do { try LibraryLease().claim(root); throw CocoaError(.fileLocking) } catch is LocalError {}
        var books = [Book]()
        for n in 0..<1000 {
            let b = Book(name: "Study \(n).txt", ext: "txt", notes: "Testing \(n)")
            try "Trial \(n) studied daily reading and recall. The change was 24 percent."
                .write(to: library.file(b), atomically: true, encoding: .utf8)
            books.append(b)
        }
        books[0].resume = .init(page: 0, offset: 5, title: "Listening")
        try library.save(books)
        var desk = Workspace()
        desk.favorites.insert(books[0].id)
        desk.projects = [Project()]
        desk.lab = Lab()
        desk.lab?.notes = [.init(category: "Interest", text: "Learning")]
        try desk.save(library)
        let timer = ContinuousClock()
        let begin = timer.now
        let loaded = try library.load()
        let reopened = try Workspace.load(library)
        try require(loaded == books && reopened == desk, "Metadata mismatch")
        print("METRIC metadata 1000:", begin.duration(to: timer.now))
        let engine = Research()
        let index = timer.now
        for b in books { _ = try await engine.index(b, in: library) }
        print("METRIC cold index 1000:", index.duration(to: timer.now))
        let fresh = Research()
        let cached = timer.now
        for b in books { _ = try await fresh.index(b, in: library) }
        print("METRIC cached index 1000:", cached.duration(to: timer.now))
        let search = timer.now
        let hits = await fresh.search("reading recall")
        try require(!hits.isEmpty, "Empty library search")
        print("METRIC search:", search.duration(to: timer.now))
        let copy = try Maintenance.snapshot(library, books: books, desk: desk, into: base)
        let id = try Maintenance.restore(copy, into: base)
        let restored = Library(root: base.appendingPathComponent(id.uuidString))
        try require(try restored.load() == books && Workspace.load(restored) == desk, "Restore changed metadata")
        for b in books {
            try require(FileManager.default.contentsEqual(atPath: library.file(b).path, andPath: restored.file(b).path), "Restore changed document")
        }
        try Data("corrupt".utf8).write(to: Library(root: copy).file(books[8]))
        do { _ = try Maintenance.restore(copy, into: base); throw CocoaError(.fileReadCorruptFile) } catch is LocalError {}
        try library.save(Array(books.dropLast()))
        try Data("partial".utf8).write(to: library.index)
        try require(try library.load() == books, "Interrupted index recovery failed")
        let old = try JSONDecoder().decode(Book.self, from: Data("""
        {"id":"\(books[0].id)","name":"Study.txt","ext":"txt","page":0,"notes":"old","messages":[]}
        """.utf8))
        try require(old.resume == nil && old.notes == "old", "Upgrade lost data")
        let target = library.file(books[1])
        try FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: library.file(books[0]), to: target)
        let stats = try Maintenance.storage(library, books: Array(books.prefix(2)), compact: true)
        try require(stats.contains("1 duplicate") && FileManager.default.contentsEqual(atPath: target.path, andPath: library.file(books[0]).path), "Duplicate cleanup altered data")
        fflush(stdout)
        print("METRIC restore 1000/1000, library lock, tamper rejection, interrupted write, upgrade and duplicate checks passed")
        try require(Pronunciations().spoken("Fig. 2 ≤ 4").split(whereSeparator: \.isWhitespace).joined(separator: " ") == "Figure 2 less than or equal to 4", "Speech expansion failed")
        let passage = "Reading improved recall by 12.5%."
        let fixtures = [("Reading improved recall by 12.5%.", true), ("Reading improved recall by 12.6%.", false),
                        ("Reading improved recall by -12.5%.", false), ("Reading reduced recall.", false),
                        ("“Reading improved recall”", true), ("“Reading improved scores”", false)]
        for (answer, expected) in fixtures {
            try require(Finding.precision(answer, [passage]) == expected, "Incorrect check: " + answer)
        }
        print("METRIC six evidence checks passed; Metal device:", MTLCreateSystemDefaultDevice()?.name ?? "unavailable")
        let resources = base.appendingPathComponent("MockBundle")
        let cache = base.appendingPathComponent("MockCache")
        try FileManager.default.createDirectory(at: resources.appendingPathComponent("models"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let blob = resources.appendingPathComponent("models/fixture")
        let destination = cache.appendingPathComponent("fixture")
        let imported = cache.appendingPathComponent("imported")
        try Data("owned".utf8).write(to: imported)
        try Data("original".utf8).write(to: blob)
        try Data("broken".utf8).write(to: destination)
        try JSONEncoder().encode(["models/fixture":Maintenance.hash(blob)]).write(to: resources.appendingPathComponent("Checksums.json"))
        do {
            _ = try Maintenance.verifyModels(root: resources, cache: cache, repair: false)
            throw CocoaError(.fileReadCorruptFile)
        } catch is LocalError {}
        _ = try Maintenance.verifyModels(root: resources, cache: cache, repair: true)
        _ = try Maintenance.verifyModels(root: resources, cache: cache, repair: false)
        try require(try Data(contentsOf: imported) == Data("owned".utf8), "Repair affected imported model")
        print("METRIC cache rejection, repair and preservation passed")
        fflush(stdout)
    }

    static func corpus(_ research: Research) async throws -> (Library,[Book]) {
        let base = URL(fileURLWithPath: ".build/927")
        let directory = base.appendingPathComponent("papers")
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "pdf" }.sorted { $0.path < $1.path }
        try require(urls.count == 100, "Expected 100 academic PDFs")
        let library = Library(root: base.appendingPathComponent("PaperLibrary"))
        _ = try library.load()
        var books: [Book] = []
        if CommandLine.arguments.contains("--index-corpus") {
            try await withThrowingTaskGroup(of: Void.self) { group in
                for (i,url) in urls.enumerated() {
                    if i >= 4 { try await group.next() }
                    group.addTask {
                        var b = Book(name:url.lastPathComponent, ext:"pdf")
                        b.id = UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",i+1))!
                        if !FileManager.default.fileExists(atPath:library.file(b).path) {
                            try FileManager.default.copyItem(at:url,to:library.file(b))
                        }
                        _ = try await Research().index(b,in:library)
                        print("Cached",url.lastPathComponent)
                        fflush(stdout)
                    }
                }
                try await group.waitForAll()
            }
        }
        var pages = 0, traced = 0, probes = 0
        for (i,url) in urls.enumerated() {
            var book = Book(name: url.lastPathComponent, ext: "pdf")
            book.id = UUID(uuidString: String(format:"00000000-0000-0000-0000-%012d",i+1))!
            if !FileManager.default.fileExists(atPath: library.file(book).path) {
                try FileManager.default.copyItem(at: url,to: library.file(book))
            }
            _ = try await research.index(book,in:library)
            let passages = await research.passages(book.id)
            guard let row = passages.first else { throw LocalError("Empty paper " + book.name) }
            let doc = try library.read(book)
            pages += doc.pageCount
            if doc.page(at: row.page)?.string?.contains(row.text) == true { traced += 1 }
            books.append(book)
            for passage in [row,passages[passages.count/2]] {
                let citation = Evidence(book:book.id,page:passage.page,quote:passage.text,scanned:passage.scanned,
                                        offset:passage.start,origin:passage.origin)
                if let page = doc.page(at:passage.page), let text = page.string,
                   let range = citation.locate(in:text),
                   (range.location == passage.start || citation.selection(on:page,range:range) != nil),
                   let match = page.selection(for:range), !match.bounds(for:page).isEmpty,
                   passage.origin?.boxes.isEmpty == false { probes += 1 }
                else { print("MISS citation",book.name,"page",passage.page+1,"offset",passage.start ?? -1,
                             "length",passage.text.utf16.count,"boxes",passage.origin?.boxes.count ?? 0) }
            }
            print("Indexed",books.count,book.name,doc.pageCount)
            fflush(stdout)
        }
        print("METRIC locations",probes,"of",books.count*2)
        print("METRIC corpus",books.count,"pages",pages,"first passages located",traced)
        return (library,books)
    }

    static func papers(_ client: Ollama, library: Library) async throws {
        let fixtures = [
            ("transformer", "What BLEU score did the Transformer achieve on the WMT 2014 English to German translation task?", "28.4"),
            ("bert", "What GLUE score did BERT achieve?", "80.5")
        ]
        let research = Research()
        var books: [Book] = []
        var corpusIDs = Set<UUID>()
        if CommandLine.arguments.contains("--corpus") {
            let (store,all) = try await corpus(research)
            corpusIDs = Set(all.map(\.id))
            if CommandLine.arguments.contains("--reviewed") {
                struct Review: Decodable {
                    let id, file, sha256, question, answer, quote: String
                    let page: Int
                    let reviewed: Bool
                }
                let bytes = try Data(contentsOf:URL(fileURLWithPath:".build/927/review/labels.json"))
                let labels = try JSONDecoder().decode([Review].self,from:bytes)
                try require(labels.count == 500 && Set(labels.map(\.question)).count == 500, "Incomplete PDF review")
                for item in labels {
                    guard item.reviewed, item.page>0, !item.question.isEmpty, !item.answer.isEmpty,
                          item.quote.contains(item.answer), let book=all.first(where:{ $0.name==item.file }),
                          try Maintenance.hash(store.file(book))==item.sha256,
                          let doc = try? store.read(book), let pdfPage=doc.page(at:item.page-1), let page=pdfPage.string,
                          page.contains(item.quote) else { throw LocalError("Invalid PDF label: "+item.id) }
                    let candidates = try await client.ranked(item.question,engine:research,ids:corpusIDs)
                    let finding = try await client.extract(model:Offline.pro ? "qwen3:8b" : "llama3.2:1b",
                                                           question:item.question,scope:"papers",candidates:candidates)
                    let located = finding.sources.contains { source in
                        guard source.book==book.id, source.page==item.page-1,
                              let range=source.locate(in:page),
                              let selection=source.selection(on:pdfPage,range:range),
                              selection.string == item.answer, selection.numberOfTextRanges(on:pdfPage) == 1 else { return false }
                        let focus = selection.range(at:0,on:pdfPage)
                        let expected = (page as NSString).range(of:item.quote,options:.literal)
                        return NSIntersectionRange(focus,expected).length>0 &&
                            (page as NSString).substring(with:focus).contains(item.answer)
                    }
                    print("METRIC PDF reviewed",item.id,"correct",finding.answer==item.answer,"located",located)
                }
            }
            for name in ["1706.03762.pdf","1810.04805.pdf"] {
                guard let b = all.first(where: { $0.name == name }) else { throw LocalError("Missing reference paper") }
                try FileManager.default.copyItem(at: store.file(b),to: library.file(b))
                books.append(b)
            }
        } else {
        for (name,_,_) in fixtures {
            let book = Book(name: name + ".pdf",ext: "pdf")
            let url = URL(fileURLWithPath: ".build/922/" + name + ".pdf")
            try FileManager.default.copyItem(at: url,to: library.file(book))
            _ = try await research.index(book,in: library)
            books.append(book)
        }
        }
        for (i,fixture) in fixtures.enumerated() {
            let candidates = try await client.ranked(fixture.1,engine: research, ids: corpusIDs.isEmpty ? Set(books.map(\.id)) : corpusIDs)
            let model = Offline.pro ? "qwen3:8b" : "llama3.2:1b"
            let answer = try await client.extract(model:model,question:fixture.1,scope:"papers",candidates:candidates)
            var trace = false
            if let e = answer.sources.first, e.book == books[i].id,
               let doc = try? library.read(books[i]), let page = doc.page(at:e.page),
               let raw = page.string, let range = e.locate(in:raw) {
                trace = e.selection(on:page,range:range)?.string == answer.answer
            }
            print("METRIC PDF QA", fixture.0, "correct",answer.answer.contains(fixture.2),"located",trace,answer.checks?.first?.reason ?? "")
        }
    }

    static func strict928() async throws {
        defer { OwnedWorkers.shared.shutdown() }
        let model = Ollama(bundled: true)
        let source = Evidence(book: UUID(), page: 0, quote: "The museum is in London.", scanned: false)
        for version in [false, true] {
            let (decision, _) = try await CrossEncoder.verifier.verify("Where is the museum?",
                candidates: [source], proposal: "", strict27: version)
            try require(decision.answer == "London", "Reader answer lost")
        }
        let denied = Evidence(book: UUID(), page: 1, quote: "Alice hired Bob in Rome.", scanned: false)
        let result = try await model.extract(model: "unused", question: "Where was Alice hired by Bob?",
                                             scope: "fixture", candidates: [denied])
        try require(result.answer == Ollama.refusal && result.sources.isEmpty, "Rejection used as support")
        try require(result.checks?.first?.category == "Contradicted" &&
                    result.checks?.first?.reviewSources == [denied], "Missing contrary evidence")
        var desk = Workspace()
        desk.findings = [result]
        desk = try JSONDecoder().decode(Workspace.self, from: JSONEncoder().encode(desk))
        try require(desk.findings == [result], "Evidence changed on restore")
        desk.forget(denied.book)
        try require(desk.findings.isEmpty, "Forgotten passage survived in review data")
        print("METRIC Strict 2.7: reader, refusal, review evidence, restore and deletion passed")
    }

    static func verification(_ client: Ollama) async throws {
        let text = "The museum is in London."
        let evidence = Evidence(book: UUID(), page: 0, quote: text, scanned: false)
        var index = BM25()
        index.replace(evidence.book, rows: [.init(page: 0, text: text, vector: [], scanned: false)])
        try require(try index.rank("London", within: [evidence.book]).count == 1, "Missing posting")
        try require(try index.rank("London", within: []).isEmpty, "Scope leak")
        index.replace(evidence.book, rows: [])
        try require(try index.rank("London", within: [evidence.book]).isEmpty, "Stale posting")
        for (claim, label) in [(text,"Supported"),("The museum is not in London.","Contradicted"),
                                ("The museum is blue.","Insufficient evidence")] {
            let scores = try await CrossEncoder.verifier.classify(claim, evidence: text)
            try require(scores.verdict == label, "Incorrect NLI verdict: " + scores.verdict)
        }
        for (question, expected) in [("Where is the museum?", "London"), ("Who founded the museum?", Ollama.refusal)] {
            let finding = try await client.extract(model: "llama3.2:1b", question: question, scope: "fixture", candidates: [evidence])
            let answered = expected != Ollama.refusal
            try require(finding.answer == expected && finding.sources == (answered ? [evidence] : []), "Strict span or refusal failed")
            try require(finding.checks?.first?.accepted == answered, "Reliability mismatch")
            let restored = try JSONDecoder().decode(Finding.self, from: JSONEncoder().encode(finding))
            try require(restored == finding, "Verification persistence failed")
        }
        let premise = Evidence(book: UUID(), page: 0, quote: "Alice hired Bob in 2010. The sample weighed 20 mg.", scanned: false)
        for q in ["When was Charlie hired?", "Who did Bob hired Alice to assist?", "Who was hired in 2011?",
                  "Who was not hired?", "Who weighed the 20 kg sample?"] {
            let (decision, _) = try await CrossEncoder.verifier.verify(q, candidates: [premise], proposal: "Bob")
            try require(decision.answer.isEmpty, "False premise accepted")
        }
        print("METRIC adversarial 5/5")
        print("METRIC BM25 replacement, scope, NLI, strict span, refusal and telemetry passed")
    }

    private static func independent(_ client: Ollama) async throws {
        struct Case: Decodable {
            struct Source: Decodable { let document,text:String }
            let question,task:String
            let answers:[String]
            let sources:[Source]
        }
        let path=URL(fileURLWithPath:".build/927/review/independent.jsonl")
        let lines=try String(contentsOf:path,encoding:.utf8).split(separator:"\n")
        try require(lines.count==9500, "Missing independent text cases")
        for (index,line) in lines.enumerated() {
            let item=try JSONDecoder().decode(Case.self,from:Data(line.utf8))
            var correct=false
            if item.task=="claim" {
                let scores=try await CrossEncoder.verifier.classify(item.question,evidence:item.sources[0].text,scientific:true)
                let decision=["entailment":scores.entailment,"neutral":scores.neutral,"contradiction":scores.contradiction]
                correct=decision.max { $0.value < $1.value }?.key==item.answers.first
            } else {
                var books:[String:UUID]=[:]
                let evidence=item.sources.map { source -> Evidence in
                    let book=books[source.document] ?? UUID()
                    books[source.document]=book
                    let origin=CitationOrigin(digest:source.document,label:"1",section:"Body",
                        method:item.task=="science" ? "PDFKit" : "Text",confidence:nil,boxes:[])
                    return Evidence(book:book,page:0,quote:source.text,scanned:false,origin:origin)
                }
                let finding=try await client.extract(model:Offline.pro ? "qwen3:8b" : "llama3.2:1b",
                    question:item.question,scope:"Blind",candidates:evidence)
                if item.answers.isEmpty {
                    correct=finding.sources.isEmpty && finding.answer==Ollama.refusal
                } else {
                    correct=item.answers.contains(finding.answer) && !finding.sources.isEmpty &&
                        finding.sources.allSatisfy { $0.quote.contains(finding.answer) }
                }
            }
            print("METRIC independent",index,item.task,correct)
            if index%100==99 { fflush(stdout) }
        }
    }

    static func compare(_ client: Ollama, cache: URL) async throws {
        if CommandLine.arguments.contains("--independent") { try await independent(client) }
        try await verification(client)
        let count = try Maintenance.verifyModels(root: Offline.root, cache: cache, repair: false)
        print("METRIC offline resources verified:", count)
        let evidence = Evidence(book: UUID(), page: 2, quote: "The Observatory is in Lisbon. Daily reading improved recall by 20 percent.", scanned: false)
        let tasks = [("Which city is the Observatory in?", "Lisbon"), ("What improved recall?", "reading")]
        for model in try await client.models() where ["llama3.2:1b","qwen3:8b"].contains(model) {
            var correct = 0, traced = 0, total = 0
            let start = ContinuousClock.now
            for (q, expected) in tasks {
                let result = try await client.grounded(model: model, question: q, scope: "fixture", candidates: [evidence])
                if result.answer.localizedCaseInsensitiveContains(expected) { correct += 1 }
                total += result.sources.count
                traced += result.sources.filter { $0 == evidence && $0.locate(in: evidence.quote) != nil }.count
            }
            let missing = try await client.grounded(model: model, question: "Unknown", scope: "fixture", candidates: [])
            try require(missing.sources.isEmpty && missing.answer.contains("Not enough"), "Missing evidence not reported")
            print("METRIC", model, "correct \(correct)/2, traceable \(traced)/\(total), elapsed", start.duration(to: .now))
            try require(total > 0 && traced == total, "Untraceable fixture")
            fflush(stdout)
        }
    }
}
