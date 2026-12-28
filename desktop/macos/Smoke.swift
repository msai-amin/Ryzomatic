import Foundation
import AppKit
import PDFKit
import AVFoundation

@main struct Smoke {
    static func shutdown(_ server: Process?) async throws {
        guard let server, server.isRunning else { return }
        let pid = server.processIdentifier
        server.terminate()
        // Don't block the main run loop on Foundation's process termination notification.
        for _ in 0..<100 {
            if !server.isRunning || (kill(pid, 0) == -1 && errno == ESRCH) { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw LocalError("Temporary model server did not exit within ten seconds.")
    }
    @MainActor static func reviews(_ client: Ollama, library: Library) async throws {
        let engine = Research()
        let first = "The trial enrolled 40 participants. Daily reading improved recall by 20 percent. Small sample size limited generalizability."
        let second = "The survey included 60 students. Weekly reading improved recall by 10 percent. Selection bias limited the survey."
        var books: [Book] = []
        for (i, text) in [first, second, first, "Automobiles burn gasoline on the highway."].enumerated() {
            let book = Book(name: "=Study \(i).txt", ext: "txt")
            try text.write(to: library.file(book), atomically: true, encoding: .utf8)
            _ = try await engine.index(book, in: library)
            books.append(book)
        }
        let paper = Paper(book: books[0].id, key: "Reed2020", title: "Reading", authors: "Reed, Ana")
        let question = "How did reading affect recall?"
        let studies = try await engine.extractStudies(question, books: books, papers: [paper])
        precondition(studies.filter(\.included).count == 2 && studies[2].duplicate && studies[3].finding == nil)
        precondition(studies[0].finding?.quote.contains("percent") == true)
        precondition(studies[0].method?.quote.contains("40") == true && studies[1].limitation?.quote.contains("bias") == true)
        let fake = Ollama.reviewSection("Test", paragraph: "Daily reading improved recall by 99 percent.",
                                        sources: [studies[0].finding!])
        precondition(!fake.generated && !fake.text.contains("99"))
        for mode in [Review.Mode.literature, .synthesis] {
            let result = try await client.review(question: question, mode: mode, model: "llama3.2:1b", studies: studies) { _ in }
            let draft = result.sections[0]
            print("Review draft:", draft.text, "Generated:", result.sections.map(\.generated))
            fflush(stdout)
            precondition(result.sections.count == (mode == .literature ? 3 : 1))
            precondition(draft.generated && draft.evidence.count == 2 && draft.text.lowercased().contains("recall"))
            precondition(result.markdown.contains("[2, p. 1]") && result.markdown.contains("Reed, Ana"))
            precondition(result.csv.contains("'=Study") && result.csv.contains("Repeated excerpt"))
            var desk = Workspace()
            desk.reviews = [result]
            let reopened = try JSONDecoder().decode(Workspace.self, from: JSONEncoder().encode(desk))
            precondition(reopened.reviews == [result])
            desk.forget(books[1].id)
            precondition(desk.reviews?.isEmpty == true)
        }
        try await labTests(client, engine: engine, library: library, books: books, studies: studies)
        try await projects(client, engine: engine, books: books, studies: studies, paper: paper)
        print("Offline synthesis and literature reviews passed")
    }
    @MainActor static func labTests(_ client: Ollama, engine: Research, library: Library, books: [Book], studies: [Study]) async throws {
        let first = books[0], second = books[1]
        let text = studies[0].finding!
        let other = Evidence(book: books[3].id, page: 0, quote: "Cars burn gasoline on highways.", scanned: false)
        let ranked = try await client.rerank("Reading recall", pool: [other, text])
        guard ranked.first == text else { throw LocalError("MiniLM ranking failed") }
        var run = Lab.Run("What did daily reading improve?")
        try await run.advance(client, model: "llama3.2:1b", engine: engine, ids: Set(books.map(\.id)))
        precondition(run.findings.count == 1 && !run.complete)
        let checkpoint = try JSONDecoder().decode(Lab.Run.self, from: JSONEncoder().encode(run))
        precondition(checkpoint == run && checkpoint.report(books).contains("1/4"))
        var resumed = checkpoint
        while !resumed.complete {
            try await resumed.advance(client, model: "llama3.2:1b", engine: engine, ids: Set(books.map(\.id)))
        }
        precondition(resumed.report(books).contains("4/4"))
        let sources = resumed.findings.flatMap(\.sources)
        resumed.documents = try await engine.fingerprints(books, library: library)
        let payload = try JSONEncoder().encode(resumed)
        let evidencePackage = try JSONDecoder().decode(Lab.Run.self, from: payload)
        guard evidencePackage == resumed, let traces = evidencePackage.traces,
              traces.count == 4, traces.allSatisfy({ $0.digest != nil }) else { throw LocalError("Session recovery failed") }
        let replay = try await evidencePackage.replay(client)
        guard replay.traces == traces, replay.findings.count == 4 else { throw LocalError("Replay incomplete") }
        print("METRIC session recovery 4/4 steps; \(traces.flatMap(\.candidates).count) candidate passages retained; replay passed")
        let previous = Ollama.strict
        UserDefaults.standard.set(true, forKey: "strictAcademic")
        defer { UserDefaults.standard.set(previous, forKey: "strictAcademic") }
        let strict = try await client.grounded(model: "llama3.2:1b", question: "What improved recall?", scope: "Strict", candidates: [text])
        guard strict.answer == Ollama.refusal || (strict.sources == [text] && text.quote.contains(strict.answer)) else {
            throw LocalError("Strict mode returned text without evidence")
        }
        do {
            _ = try await client.assist("Write an unsourced claim", input: "", model: "llama3.2:1b")
            throw CocoaError(.validationMissingMandatoryProperty)
        } catch is LocalError {}
        UserDefaults.standard.set(previous, forKey: "strictAcademic")
        print("Strict extraction and free-form guard passed")
        guard !sources.isEmpty else { throw LocalError("No evidence returned by agent") }
        for source in sources {
            let rows = await engine.passages(source.book)
            precondition(rows.contains { $0.page == source.page && $0.text.contains(source.quote) })
        }
        print("Resumed report passed with \(sources.count) traceable passages")
        var lab = Lab()
        lab.run = checkpoint
        lab.notes = [.init(category: "Journal", text: "Reading recall", source: text),
                     .init(category: "Interest", text: "Reading methods")]
        precondition(lab.digest(7).contains("reading"))
        lab.links = [.init(from: Knowledge.document(first.id), to: Knowledge.document(second.id), label: "Related & compared")]
        var graph = try await engine.knowledge(books, papers: [])
        let review = Review(question: "Reading", mode: .synthesis, model: "test", studies: studies)
        graph.enrich(lab.links, reviews: [review], papers: [])
        let xml = try graph.export(xml: true)
        let json = try JSONSerialization.jsonObject(with: graph.export(xml: false)) as? [String:Any]
        precondition(XMLParser(data: xml).parse() && json?["edges"] != nil && String(decoding: xml, as: UTF8.self).contains("Related &amp; compared"))
        let recovery = library.root.appendingPathComponent("recovery-test.json")
        try Recovery.write(lab, at: recovery)
        var changed = lab
        changed.forget(first.id)
        precondition(changed.links.isEmpty && changed.notes.count == 1)
        try Recovery.write(changed, at: recovery)
        try Data("{".utf8).write(to: recovery)
        let recovered = try Recovery.read(Lab.self, at: recovery)
        precondition(recovered == lab)
        precondition(Extraction.csv("Group  N  =test") == "\"Group\",\"N\",\"'=test\"")
        let output = library.root.appendingPathComponent("extract")
        let summary = try await engine.extract(first, library: library, output: output)
        precondition(summary.contains(first.title))
        let dict = Pronunciations(["RAG":"rag"], ignoreCase: true)
        precondition(dict.apply("Rag is not ragged") == "rag is not ragged")
        let audio = library.root.appendingPathComponent("dialogue.m4a")
        var turns = [Int]()
        try await Discussion.render(["What changed?", "Reading recall improved."], voices: ["af_heart","am_michael"],
                                    pause: 0.2, emphasis: true, dictionary: dict, destination: audio) { turns.append($0) }
        let decoded = try AVAudioFile(forReading: audio)
        precondition(turns == [0,1] && decoded.length > 1000)
        print("Lab passed: MiniLM, agent checkpoint, memory, graph exports, recovery, extraction, two-voice narration")
        fflush(stdout)
    }
    @MainActor static func projects(_ client: Ollama, engine: Research, books: [Book], studies: [Study], paper: Paper) async throws {
        var project = Project()
        project.records[books[0].id] = .init(stage: .included)
        project.records[books[1].id] = .init(stage: .excluded, reason: "Population")
        var copy = paper
        copy.book = books[1].id
        precondition(project.duplicates(books, [paper, copy]).count == 2)
        let flow = project.screeningReport(books, studies: studies)
        precondition(flow.contains("Included: 1") && flow.contains("Population") && flow.contains("Daily reading"))
        var opposing = studies[1]
        opposing.finding = Evidence(book: opposing.id, page: 0, quote: "Reading reduced recall.", scanned: false)
        let gaps = Project.gaps([studies[0], opposing])
        precondition(gaps.contains { $0.title.contains("conflict") && $0.sources.count >= 2 })
        let marker = Project.marker(books[0], [paper], 0)
        project.manuscript = "# Results\nDaily reading improved recall by 99 percent. " + marker + "\nUnlinked [@Absent]"
        let flags = try await engine.audit(project.manuscript, books: books, papers: [paper])
        precondition(flags.count == 2 && flags[0].title.contains("99") && flags[1].title.contains("Missing"))
        project.snapshot()
        project.manuscript = "# Results\nDaily reading improved recall by 20 percent. " + marker
        let document = project.document(books, [paper])
        precondition(document.contains("Reed, Ana"))
        let tex = try Project.export(document, format: "tex")
        precondition(String(decoding: tex, as: UTF8.self).contains("\\section{Results}"))
        let docx = try Project.export(document, format: "docx")
        let decoded = try NSAttributedString(data: docx, options: [.documentType:NSAttributedString.DocumentType.officeOpenXML], documentAttributes: nil)
        precondition(decoded.string.contains("Daily reading") && decoded.string.contains("Reed, Ana"))
        var desk = Workspace()
        desk.projects = [project]
        let restored = try JSONDecoder().decode(Workspace.self, from: JSONEncoder().encode(desk))
        precondition(restored == desk && project.versions[0].text.contains("99"))
        let inventory = try await client.inventory()
        let model = try Project.choose("Writing", preferences: [:], inventory: inventory, available: 20_000_000_000)
        let small = try Project.choose("Writing", preferences: [:], inventory: inventory, available: 3_000_000_000)
        precondition(small == "llama3.2:1b" && model == (Offline.pro ? "qwen3:8b" : small))
        let response = try await client.assist("Proofread this sentence. Retain the word recall.", input: "Daily reading improved recall.", model: model)
        print("Project response:", response.prefix(140))
        fflush(stdout)
        guard response.lowercased().contains("recall") else { throw LocalError("Unexpected proofreading output") }
        print("Project screening, gaps, audit, history, DOCX, LaTeX and \(model) writing passed")
    }
    static func manage(_ client: Ollama) async throws {
        let base = "llama3.2:1b"
        let profile = ModelProfile(context: 4096, limit: 256, temperature: 0, topP: 0.95, minutes: 5)
        let profiles = try JSONEncoder().encode([ModelProfile.key(base, bundled: true): profile])
        precondition(ModelProfile.decode(profiles)["offline:" + base] == profile)
        let inventory = try await client.inventory()
        let maximum = try await client.maxContext(base)
        precondition(inventory.contains { $0.name == base && ($0.size ?? 0) > 0 } && (maximum ?? 0) >= 4096)
        try await client.residency(base, load: true, profile: profile)
        let loaded = try await client.inventory(running: true)
        precondition(loaded.contains { $0.name == base && ($0.size ?? 0) > 0 })
        let result = try await Ollama(bundled: true, tuning: profile).ask(model: base, history: [],
            source: "The Observatory is in Lisbon.", question: "Which city is the Observatory in?")
        precondition(result.contains("Lisbon"))
        try await client.residency(base, load: false, profile: profile)
        print("Model inventory, context, memory, profile, tuned inference and unload passed.")
        fflush(stdout)
        do {
            try await client.removeImport(base)
            preconditionFailure("Bundled model was removable")
        } catch is LocalError {}
        let folder = Offline.root.appendingPathComponent("models/blobs")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let gguf = files.first { $0.lastPathComponent.hasPrefix("sha256-74701a8c") }!
        let name = try await client.importFile(gguf, label: "Smoke Import")
        precondition(name == "ryzomatic-smoke-import:latest")
        try await client.residency(name, load: true, profile: profile)
        let live = try await client.inventory(running: true)
        precondition(live.contains { $0.name == name })
        try await client.residency(name, load: false, profile: profile)
        try await client.removeImport(name)
        let remaining = try await client.models()
        precondition(remaining.contains(base) && !remaining.contains(name))
        print("Private GGUF import and removal passed.")
        fflush(stdout)
    }
    @MainActor static func references(_ library: Library, _ book: Book) async throws {
        let fixture = #"[{"key":"ABCD2345","data":{"itemType":"journalArticle","title":"Reading studies","date":"2023-03-20","publicationTitle":"Science","volume":"4","issue":"2","pages":"1-9","DOI":"https://doi.org/10.1234/test","creators":[{"creatorType":"author","firstName":"Ana","lastName":"Reed"}]}},{"data":{"itemType":"attachment","title":"Attachment"}}]"#
        let parsed = try await CitationEngine.parse(fixture, format: "zotero")
        var desk = Workspace()
        let count = desk.importReferences(parsed + parsed)
        precondition(count == 1 && desk.references?.count == 1)
        var paper = desk.references![0]
        precondition(paper.doi == "10.1234/test" && paper.year == "2023" && paper.key == "Reed2023")
        precondition(paper.zoteroURL?.absoluteString == "zotero://select/library/items/ABCD2345")
        paper.book = book.id
        desk.references = [paper]
        try desk.save(library)
        let loaded = try Workspace.load(library)
        precondition(loaded.references == [paper])
        desk.forget(book.id)
        precondition(desk.references?.first?.book == nil)
        let suggestion = Paper.suggest(book, document: try library.read(book), scan: "Published 2020. DOI 10.4567/EXAMPLE.")
        precondition(suggestion.doi == "10.4567/EXAMPLE" && suggestion.year == "2020")
        for format in ["bib", "ris", "json"] {
            let out = try await CitationEngine.format([paper], as: format)
            let inputs = try await CitationEngine.parse(out.text, format: format)
            guard let first = inputs.first, first.title == paper.title, first.authors == paper.authors,
                  first.doi == paper.doi, first.pages == paper.pages, first.container == paper.container else {
                throw LocalError("Reference round trip failed for \(format)")
            }
        }
        var second = paper
        second.key = "Other2020"
        second.title = "A second study"
        second.authors = "Miller, Ella"
        second.year = "2020"
        second.doi = ""
        for style in ["apa", "modern-language-association", "chicago-author-date", "ieee"] {
            let formatted = try await CitationEngine.format([paper, second], as: style)
            guard formatted.inline?.isEmpty == false, formatted.text.contains("Reed"), formatted.text.contains("Miller") else {
                throw LocalError("Style failed: \(style)")
            }
        }
        let note = try Vault.write(paper, book: book, citation: "First version", folder: library.root)
        let markdown = try String(contentsOf: note, encoding: .utf8)
        precondition(markdown.contains("Lisbon") && markdown.contains("Location") && markdown.contains("ABCD2345"))
        try (markdown + "Private addition").write(to: note, atomically: true, encoding: .utf8)
        _ = try Vault.write(paper, book: book, citation: "Updated", folder: library.root)
        let updated = try String(contentsOf: note, encoding: .utf8)
        precondition(updated.contains("Updated") && updated.hasSuffix("Private addition") && !updated.contains("First version"))
        try "Unrelated note".write(to: note, atomically: true, encoding: .utf8)
        do {
            _ = try Vault.write(paper, book: book, citation: "Rejected", folder: library.root)
            preconditionFailure("Overwrote an unrelated note")
        } catch is LocalError {}
        let untouched = try String(contentsOf: note, encoding: .utf8)
        precondition(untouched == "Unrelated note")
        print("Four CSL styles, BibTeX/RIS/CSL JSON exchange, Zotero fixture, metadata and vault safety passed.")
        fflush(stdout)
    }
    @MainActor static func multilingual(_ doc: PDFDocument, root: URL) async throws {
        let samples = [
            ("af_heart", "The library opens every morning at nine o'clock."),
            ("ef_dora", "La biblioteca está abierta todas las mañanas para los estudiantes."),
            ("ff_siwis", "La bibliothèque est ouverte tous les matins pour les étudiants."),
            ("if_sara", "La biblioteca è aperta tutte le mattine per gli studenti."),
            ("pf_dora", "A biblioteca está aberta todas as manhãs para os estudantes."),
            ("hf_alpha", "पुस्तकालय हर सुबह विद्यार्थियों के लिए खुलता है।")
        ]
        let worker = try Speech.makeWorker(voice: "kokoro:auto", rate: 1)
        defer { worker.stop() }
        for (voice, sample) in samples {
            let detected = VoiceWorker.detect(sample)
            guard detected == voice else { throw LocalError("Expected \(voice), detected \(detected)") }
            let audio = try await worker.render(sample)
            precondition(audio.count > 1000 && audio.dropFirst(44).contains { $0 != 0 })
            print("Rendered \(voice): \(audio.count) bytes")
            fflush(stdout)
        }
        worker.stop()
        let output = root.appendingPathComponent("Listening test.m4b")
        let reader = Narration(document: doc, page: 0, selection: nil, continuous: true, ocr: { samples[$0 + 1].1 })
        var pages = Set<Int>()
        try await Audiobook.export(reader, to: output, voice: "kokoro:auto", rate: 1.25,
                                  dictionary: Pronunciations()) { pages.insert($0) }
        let file = try AVAudioFile(forReading: output)
        precondition(pages == [0, 1] && file.length > 24000)
        let pcm = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 24000)!
        try file.read(into: pcm)
        precondition((0..<Int(pcm.frameLength)).contains { abs(pcm.floatChannelData![0][$0]) > 0.005 })
        let original = try Data(contentsOf: output)
        let limited = Narration(document: doc, page: 0, selection: nil, continuous: true, endPage: 1, ocr: { _ in nil })
        let first = try await limited.next()
        let end = try await limited.next()
        precondition(first?.page == 0 && end == nil)
        var reachedSecondPage = false
        let cancel = Task {
            let source = Narration(document: doc, page: 0, selection: nil, continuous: true, ocr: { _ in nil })
            try await Audiobook.export(source, to: output, voice: Speech.piperID, rate: 1,
                dictionary: Pronunciations()) { page in
                    if page == 1 {
                        reachedSecondPage = true
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
        }
        if case .success = await cancel.result { throw LocalError("Cancellation failed") }
        let preserved = try Data(contentsOf: output)
        precondition(reachedSecondPage && preserved == original)
        print("M4B decode, page range and cancellation passed.")
    }
    @MainActor static func listening(_ library: Library, _ sample: Book, _ doc: PDFDocument) async throws {
        let rules = AcademicCleanup(layout: true, citations: true, references: true)
        let raw = "Science Review\nThe experi-\nment worked [2, 4–6]. Next result (Li et al., 2022).\nPage 8"
        let (masked, stop) = rules.prepare(raw, adjacent: ["Science Review 9"])
        precondition(!stop && masked.utf16.count == raw.utf16.count)
        let lines = Narration.sentences(masked)
        print("Cleaned:", lines.map(\.text))
        fflush(stdout)
        precondition(lines.map(\.text) == ["The experiment worked.", "Next result."])
        precondition(!masked.contains("Science Review") && !masked.contains("Page 8") && !masked.contains("2022") && !masked.contains("[2"))
        precondition(AcademicCleanup().prepare(raw).0 == raw)
        let refs = rules.prepare("Final sentence.\nReferences\nJones, A.")
        precondition(refs.1 && !refs.0.contains("Jones"))
        let lexicon = Pronunciations(["AI":"A eye", "AI lab":"research team", "team":"group", "C++":"C plus plus"])
        precondition(lexicon.apply("AI lab, AI, AIMS, ai, C++.") == "research team, A eye, AIMS, ai, C plus plus.")
        let mark = ListeningMark(page: 0, offset: lines[1].range.location, title: "Second result")
        var updated = sample
        updated.bookmarks = [mark]
        try library.save([updated])
        let saved = try library.load()[0].bookmarks![0]
        precondition(saved == mark)
        let resumed = Narration(document: doc, page: saved.page, selection: nil, continuous: true,
            cleanup: rules, startOffset: saved.offset, ocr: { _ in raw })
        let sentence = try await resumed.next()
        precondition(sentence?.text == lines[1].text && sentence?.range == lines[1].range)
        let native = doc.page(at: 0)!.string! as NSString
        let location = native.range(of: "Lisbon").location
        let partial = Narration(document: doc, page: 0, selection: nil, continuous: false,
                                startOffset: location, ocr: { _ in nil })
        let hit = try await partial.next()
        precondition(hit?.range.location == location && hit?.text.hasPrefix("Lisbon") == true)
        print("Academic cleanup, pronunciation, bookmark persistence and OCR/PDF resume passed.")
    }
    @MainActor static func narration(_ doc: PDFDocument) async throws {
        let view = PDFView(frame: NSRect(x: 0, y: 0, width: 500, height: 500))
        view.document = doc
        let first = doc.page(at: 0)!
        let word = (first.string! as NSString).range(of: "Lisbon")
        let selected = Narration(document: doc, page: 0, selection: first.selection(for: word),
                                 continuous: true, ocr: { _ in nil })
        let single = try await selected.next()
        let end = try await selected.next()
        precondition(single?.text == "Lisbon" && end == nil)
        let reader = Narration(document: doc, page: 0, selection: nil, continuous: true, ocr: { _ in nil })
        let speech = Speech()
        speech.volume = 0
        var seen: [Int] = []
        speech.stream(voice: "kokoro:af_heart", rate: 1, dictionary: Pronunciations(["Lisbon":"Liz bun"]),
            next: { try await reader.next() },
            highlight: { line in
                reader.highlight(line, in: view)
                precondition(view.highlightedSelections?.first?.string?.contains("Lisbon") == true)
                seen.append(line.page)
            }, clear: { view.highlightedSelections = [] })
        var paused = false
        for _ in 0..<600 where speech.active {
            try await Task.sleep(for: .milliseconds(50))
            if !paused && seen.count == 1 {
                speech.toggle()
                precondition(speech.paused)
                try await Task.sleep(for: .milliseconds(150))
                speech.toggle()
                paused = true
            }
        }
        if let error = speech.failure { throw LocalError(error) }
        precondition(!speech.active && paused && seen == [0, 1] && view.highlightedSelections?.first == nil)
        print("Kokoro stream, selection, pause, highlights and page transitions passed.")
        for id in ["bm_george", "piper"] {
            let worker = try VoiceWorker(python: Speech.python, weights: Speech.weights, voice: id, rate: 1.25)
            defer { worker.stop() }
            let data = try await worker.render("A second voice.")
            precondition(data.starts(with: "RIFF".utf8) && data.count > 1000)
            print("\(id): \(data.count) bytes.")
        }
    }
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--strict928") {
            try await Acceptance.strict928()
            return
        }
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = Library(root: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = try library.load()
        precondition(empty.isEmpty)
        if CommandLine.arguments.contains("--index-corpus") {
            _ = try await Acceptance.corpus(Research())
            return
        }
        if CommandLine.arguments.contains("--endurance") {
            try await Acceptance.endurance(library)
            return
        }
        if CommandLine.arguments.contains("--acceptance") {
            try await Acceptance.fixtures(root)
            return
        }
        let sample = Book(name: "Sample.txt", ext: "txt", notes: "saved")
        try "The Observatory is in Lisbon.".write(to: library.file(sample), atomically: true, encoding: .utf8)
        let document = try library.read(sample)
        let text = document.page(at: 0)?.string ?? ""
        precondition(text.contains("Lisbon"))
        let copy = Book(name: "Sample.pdf", ext: "pdf")
        precondition(document.write(to: library.file(copy)))
        let restored = try library.read(copy)
        precondition(restored.pageCount == 1)
        try library.save([sample, copy])
        let books = try library.load()
        precondition(books == [sample, copy])
        try await listening(library, sample, document)
        let engine = Research()
        let cars = Book(name: "Transport.txt", ext: "txt")
        try "Automobiles drive on highways and burn gasoline.".write(to: library.file(cars), atomically: true, encoding: .utf8)
        for book in [sample, copy, cars] { _ = try await engine.index(book, in: library) }
        let edges = await engine.links(sample.id)
        precondition(edges.contains { $0.id == copy.id && $0.terms.contains("lisbon") })
        if await engine.semantic {
            let results = await engine.search("cars and trucks")
            precondition(results.first?.book == cars.id)
            print("Semantic ranking passed.")
        } else { print("English embeddings unavailable; skipped semantic ranking.") }
        let scan = Book(name: "Raster.pdf", ext: "pdf")
        let image = document.page(at: 0)!.thumbnail(of: CGSize(width: 1224, height: 1584), for: .cropBox)
        let raster = PDFDocument()
        raster.insert(PDFPage(image: image)!, at: 0)
        precondition(raster.write(to: library.file(scan)))
        let recognized = try await engine.index(scan, in: library)
        precondition(recognized[0]?.contains("Lisbon") == true)
        let reopened = Research()
        let cached = try await reopened.index(scan, in: library)
        precondition(cached == recognized)
        let matches = await reopened.search("Lisbon")
        precondition(matches.first?.scanned == true && matches.first?.page == 0)
        try await reopened.remove(scan.id, in: library)
        let removed = await reopened.search("Lisbon")
        precondition(removed.isEmpty)
        print("Graph, OCR, cache and removal passed. Piper installed: \(Speech.installed)")
        let paper = document.page(at: 0)!
        let word = (text as NSString).range(of: "Lisbon")
        let spans = Highlight.capture(paper.selection(for: word)!, book: sample.id)
        precondition(spans.count == 1 && spans[0].quote == "Lisbon" && spans[0].locate(in: text) == word)
        precondition(spans[0].locate(in: "This changed.") == nil)
        let annotation = Highlight(source: spans[0], ink: .mint, note: "Location", tags: "fieldwork")
        let marks = annotation.draw(in: document)
        precondition(!marks.isEmpty && annotation.markdown(title: sample.title).contains("> Lisbon"))
        for mark in marks { mark.page?.removeAnnotation(mark) }
        var annotated = sample
        annotated.highlights = [annotation]
        try library.save([annotated, copy, cars, scan])
        let reloaded = try library.load()
        precondition(reloaded.first?.highlights == [annotation])
        let study = Paper(book: annotated.id, key: "Reed2020", title: "Observatories", authors: "Reed, Ana", doi: "10.1234/example")
        let citing = Book(name: "Reference.txt", ext: "txt")
        try "Site measurements: 10.1234/example.".write(to: library.file(citing), atomically: true, encoding: .utf8)
        _ = try await engine.index(citing, in: library)
        let graph = try await engine.knowledge(reloaded + [citing], papers: [study])
        for kind in NodeKind.allCases { precondition(graph.nodes.values.contains { $0.kind == kind }) }
        let ref = Knowledge.reference(study.id)
        let mention = graph.edges[Knowledge.document(citing.id)]?[ref]
        precondition(mention?.evidence?.quote.contains("10.1234/example") == true)
        precondition(graph.edges[ref]?[Knowledge.document(sample.id)]?.label == "Linked document")
        precondition(graph.edges[Knowledge.document(sample.id)]?[Knowledge.concept("fieldwork")]?.evidence == spans[0])
        print("Six graph types, topic clustering, DOI links and annotation evidence passed.")
        let parent = Shelf(title: "Study", members: [sample.id])
        let child = Shelf(title: "Scans", parent: parent.id, members: [scan.id])
        var desk = Workspace(shelves: [parent, child], favorites: [sample.id], queue: [scan.id])
        let question = "Which city is the Observatory in?"
        let candidates = try await engine.retrieve(question, within: Set(reloaded.map(\.id)))
        let scoped = try await engine.retrieve(question, within: desk.members(parent.id))
        precondition(Set(scoped.map(\.book)) == [sample.id, scan.id])
        precondition(scoped.first(where: \.scanned)?.locate(in: recognized[0]!) != nil)
        let wrong = Finding.resolve(#"{"answer":"Invented","sources":[99]}"#, question: question, scope: "Test", candidates: scoped)
        precondition(!wrong.answer.contains("Invented"))
        let mismatch = Finding.resolve(#"{"answer":"Gasoline","sources":[1]}"#, question: question, scope: "Test", candidates: scoped)
        precondition(!mismatch.answer.contains("Gasoline"))
        let noHits = try await engine.retrieve("Which city?", within: [])
        precondition(noHits.isEmpty)
        let valid = Finding.resolve(#"{"answer":"Lisbon","sources":[1,1]}"#, question: question, scope: "Test", candidates: scoped)
        precondition(valid.sources == [scoped[0]])
        desk.findings.append(valid)
        try desk.save(library)
        let savedDesk = try Workspace.load(library)
        precondition(savedDesk == desk)
        desk.deleteShelf(parent.id)
        precondition(desk.shelves.first?.parent == nil && desk.members(child.id) == [scan.id])
        desk.forget(scoped[0].book)
        precondition(desk.findings.isEmpty)
        print("Scoped retrieval, OCR provenance, invalid citations, highlights, nested collections and persistence passed.")
        if CommandLine.arguments.contains("--offline") || CommandLine.arguments.contains("--references") {
            try await references(library, annotated)
            if CommandLine.arguments.contains("--references") { return }
        }
        precondition(!Ollama.Model(name: "sample:cloud", remote_model: nil, remote_host: nil).local)
        precondition(!Ollama.Model(name: "remote", remote_model: "remote", remote_host: nil).local)
        let speech = Speech()
        print("Library, text, PDF and model filters passed. Voices: \(speech.voices.count)")
        precondition(!speech.voices.isEmpty)
        if CommandLine.arguments.contains("--offline") || CommandLine.arguments.contains("--narration") {
            document.insert(restored.page(at: 0)!, at: 1)
            try await multilingual(document, root: root)
            try await narration(document)
            if CommandLine.arguments.contains("--narration") { return }
        }
        if let name = CommandLine.arguments.dropFirst().first {
            let bundled = name == "--pdf931" || name == "--offline" || name == "--research" || name == "--models" || name == "--reviews"
            let client = Ollama(bundled: bundled)
            let server = bundled ? try await Offline.launch(home: root.appendingPathComponent("Test server")) : nil
            defer { if let server, server.isRunning, kill(server.processIdentifier, 0) == 0 { server.terminate() } }
            if bundled {
                precondition(Offline.available && Speech.installed)
                for _ in 0..<40 {
                    try await Task.sleep(for: .milliseconds(300))
                    if (try? await client.models())?.contains("llama3.2:1b") == true { break }
                }
                guard server?.isRunning == true else { throw LocalError("Bundled server failed") }
                if name == "--pdf931" {
                    precondition(Ollama.strict28)
                    defer { OwnedWorkers.shared.shutdown() }
                    try await Acceptance.papers(client, library: library)
                    try await shutdown(server)
                    return
                }
                if name == "--offline" {
                    if CommandLine.arguments.contains("--papers") {
                        try await Acceptance.papers(client, library: library)
                    }
                    try await Acceptance.compare(client, cache: Offline.cache(root.appendingPathComponent("Test server")))
                }
                if name == "--reviews" || name == "--offline" {
                    try await reviews(client, library: library)
                    if name == "--reviews" { try await shutdown(server); return }
                }
                if name != "--research" { try await manage(client) }
                if name == "--models" { try await shutdown(server); return }
                let finding = try await client.grounded(model: "llama3.2:1b", question: question, scope: "Library", candidates: candidates)
                print("Library answer:", finding.answer, "Sources:", finding.sources.map(\.quote))
                fflush(stdout)
                guard finding.answer.localizedCaseInsensitiveContains("Lisbon"), !finding.sources.isEmpty,
                      finding.sources.allSatisfy({ $0.quote.contains("Lisbon") }) else { throw LocalError("Incorrect grounded answer") }
                let combined = "Which city is the Observatory in and what fuel do automobiles burn?"
                let multi = try await client.researchAnswer(model: "llama3.2:1b", question: combined, scope: "Library",
                                                            engine: engine, within: Set(reloaded.map(\.id)))
                print("Two-document answer:", multi.answer, "Sources:", multi.sources.map(\.quote))
                fflush(stdout)
                guard multi.answer.localizedCaseInsensitiveContains("Lisbon"), multi.answer.localizedCaseInsensitiveContains("gasoline"),
                      multi.sources.count == 2, multi.sources.contains(where: { $0.book == cars.id }),
                      multi.sources.contains(where: { $0.quote.contains("Lisbon") }) else { throw LocalError("Missing cross-document evidence") }
                if name == "--research" { try await shutdown(server); return }
                // Exercise the same short eSpeak data path as playback on deep install paths.
                let worker = try Speech.makeWorker(voice: Speech.piperID, rate: 1)
                defer { worker.stop() }
                let bytes = try await worker.render(text)
                guard bytes.starts(with: "RIFF".utf8) && bytes.count > 1000 else {
                    try await shutdown(server)
                    throw LocalError("Piper failed: \(bytes.count) bytes, signature \(bytes.prefix(4) as NSData)")
                }
                print("Bundled Piper rendered \(bytes.count) bytes.")
            }
            let answer = try await client.ask(model: bundled ? "llama3.2:1b" : name, history: [], source: text, question: "Which city is the Observatory in?")
            print("Local model answer: \(answer.prefix(120))")
            fflush(stdout)
            guard answer.localizedCaseInsensitiveContains("Lisbon") else { throw LocalError("Missing city") }
            try await shutdown(server)
        }
    }
}
