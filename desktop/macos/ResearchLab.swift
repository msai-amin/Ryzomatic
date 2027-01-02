import SwiftUI
import PDFKit

struct ResearchLab: View {
    let library: Library
    let books: [Book]
    @Binding var lab: Lab
    let engine: Research
    let client: Ollama
    let model: String
    let dictionary: [String:String]
    let reveal: (Evidence) -> Void
    @State var source: UUID?
    @State var page: Int
    @Environment(\.dismiss) private var dismiss
    @State private var tab = "Agent"
    @State private var question = ""
    @State private var error = ""
    @State private var status = ""
    @State private var task: Task<Void,Never>?
    @State private var passages: [Evidence] = []
    @State private var other: UUID?
    @State private var parallel: [Evidence] = []
    @State private var row = 0
    @State private var mode = "Explain"
    @State private var response = ""
    @State private var followup = ""
    @State private var transcript = ""
    @State private var speaker = "af_heart"
    @State private var guest = "am_michael"
    @State private var highlight = -1
    @State private var pause = 0.35
    @State private var emphasis = true
    @State private var ignoreCase = true
    @State private var note = ""
    @State private var category = "Journal"
    @State private var editing: UUID?
    @State private var days = 7
    @State private var matches: [Evidence] = []
    @State private var batch: Set<UUID> = []
    @State private var log = ""
    private var current: Evidence? { passages.indices.contains(row) ? passages[row] : nil }
    private var lines: [String] { transcript.split(whereSeparator: \.isNewline).map(String.init) }
    private var busy: Bool { task != nil }
    private var ids: Set<UUID> { Set(books.map(\.id)) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label("Research Lab", systemImage: "books.vertical").font(.headline)
                Spacer()
                Picker("Section", selection: $tab) {
                    ForEach(["Agent","Deep reading","Audio","Memory","Processing"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 520).disabled(busy)
                Spacer()
                Button("Done") { dismiss() }.disabled(busy).keyboardShortcut(.cancelAction)
            }
            Divider()
            Group {
                switch tab {
                case "Agent": agent
                case "Deep reading": reading
                case "Audio": audio
                case "Memory": memory
                default: processing
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).disabled(busy)
            Divider()
            HStack {
                if busy { ProgressView().controlSize(.small); Text(status) }
                else { Text(model.isEmpty ? "Model unavailable" : model).foregroundStyle(.secondary) }
                Spacer()
                if busy { Button(tab == "Agent" ? "Pause" : "Cancel") { task?.cancel() } }
                else { Text("\(books.count) library documents").font(.caption) }
            }
        }.padding(18).frame(width: 950, height: 580)
        .interactiveDismissDisabled(busy)
        .onAppear { question = lab.run?.question ?? ""; if source == nil { source = books.first?.id } }
        .onDisappear { task?.cancel() }
        .alert("Research Lab", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) {
            Button("OK") { error = "" }
        } message: { Text(error) }
    }
    private func work(_ message: String, _ body: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        status = message
        task = Task {
            defer { task = nil; highlight = -1 }
            do { try await body() } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    private func save(_ text: String, _ name: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        if panel.runModal() == .OK, let url = panel.url {
            do { try text.write(to: url, atomically: true, encoding: .utf8) } catch { self.error = error.localizedDescription }
        }
    }
    private func evidence(_ e: Evidence) -> some View {
        VStack(alignment: .leading) {
            let name = books.first { $0.id == e.book }?.title ?? "Unavailable"
            HStack {
                Button("\(name) · p. \(e.page+1)" + (e.scanned ? " · OCR" : "")) {
                    dismiss()
                    DispatchQueue.main.async { reveal(e) }
                }.buttonStyle(.link).lineLimit(1)
                Button { lab.notes.insert(.init(category: "Evidence", text: e.quote, source: e), at: 0) } label: {
                    Image(systemName: "bookmark")
                }.help("Save evidence to memory").accessibilityLabel("Save evidence")
            }
            Text(e.quote).font(.callout).textSelection(.enabled).foregroundStyle(.secondary)
        }
    }
    private func advance(_ all: Bool) {
        work("Starting") {
            guard var run = lab.run else { return }
            let fingerprints = try await engine.fingerprints(books, library: library)
            if let old = run.documents, old != fingerprints { throw LocalError("Library changed. Start a new plan or replay the archived passages.") }
            run.documents = fingerprints
            run.titles = Dictionary(uniqueKeysWithValues: books.map { ($0.id.uuidString, $0.title) })
            run.libraryHash = try Maintenance.hash(library.index)
            repeat {
                try Task.checkCancellation()
                if ProcessInfo.processInfo.thermalState == .critical { throw LocalError("Thermal limit reached. Resume after cooling.") }
                status = "Step \(run.findings.count+1) of \(run.steps.count) · Ranking and checking evidence"
                try await run.advance(client, model: model, engine: engine, ids: ids)
                try Task.checkCancellation()
                lab.run = run
                await Task.yield()
            } while all && !run.complete
        }
    }
    private var agent: some View {
        VStack {
            HStack {
                TextField("Research question", text: $question).textFieldStyle(.roundedBorder)
                Button("New plan") {
                    if let old = lab.run, !old.findings.isEmpty { lab.reports.insert(old, at: 0) }
                    lab.run = Lab.Run(question)
                }.disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Menu("Archive") {
                    ForEach(lab.reports.indices, id: \.self) { i in
                        Button(lab.reports[i].question) {
                            let old = lab.run
                            let chosen = lab.reports.remove(at: i)
                            if let old, !old.findings.isEmpty { lab.reports.insert(old, at: 0) }
                            lab.run = chosen
                            question = chosen.question
                        }
                    }
                }.fixedSize().disabled(lab.reports.isEmpty)
            }
            if let run = lab.run {
                HStack {
                    Text(run.question).font(.headline).lineLimit(2)
                    Spacer()
                    if !run.complete {
                        Button("Approve next") { advance(false) }
                        Button(run.findings.isEmpty ? "Run all" : "Resume") { advance(true) }.buttonStyle(.borderedProminent)
                    }
                    Menu("Evidence") {
                        Button("Report…") { save(run.report(books), "Research report.md") }
                        Button("Export session JSON…") {
                            do {
                                let encoder = JSONEncoder()
                                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                                save(String(decoding: try encoder.encode(run), as: UTF8.self), "Research evidence.json")
                            } catch { self.error = error.localizedDescription }
                        }
                        Button("Replay recorded inputs") {
                            work("Replaying recorded passages") {
                                let copy = try await run.replay(client)
                                try Task.checkCancellation()
                                lab.reports.insert(run, at: 0)
                                lab.run = copy
                            }
                        }.disabled(run.traces?.count != run.findings.count)
                    }.fixedSize()
                    Button { lab.run = nil } label: { Image(systemName: "trash") }.help("Delete current plan and findings")
                }
                ProgressView(value: Double(run.findings.count), total: Double(run.steps.count))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(run.steps.indices, id: \.self) { i in
                            Label(run.steps[i], systemImage: i < run.findings.count ? "checkmark.circle.fill" : "circle").font(.headline)
                            if i < run.findings.count {
                                let finding = run.findings[i]
                                Text(finding.sources.isEmpty ? "Insufficient evidence." : finding.displayedAnswer).textSelection(.enabled)
                                ForEach(finding.sources, id: \.self) { evidence($0) }
                            }
                            Divider()
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else { ContentUnavailableView("No active research plan", systemImage: "list.bullet.clipboard") }
        }
    }
    private func picker(_ binding: Binding<UUID?>, _ label: String) -> some View {
        Picker(label, selection: binding) {
            Text("None").tag(UUID?.none)
            ForEach(books) { Text($0.title).tag(Optional($0.id)) }
        }.frame(maxWidth: 320)
    }
    private func load(_ id: UUID?, page: Int?) async -> [Evidence] {
        guard let id else { return [] }
        let rows = await engine.passages(id)
        let pages = Dictionary(grouping: rows, by: \.page)
        var result: [Evidence] = []
        for n in pages.keys.sorted() where page == nil || page == n {
            guard let group = pages[n] else { continue }
            let text = group.map(\.text).joined()
            let paragraphs = text.components(separatedBy: "\n\n").filter { !$0.isEmpty }
            let parts = paragraphs.count > 1 ? paragraphs : text.components(separatedBy: .newlines).filter { !$0.isEmpty }
            for part in parts {
                result.append(Evidence(book: id, page: n, quote: part, scanned: group[0].scanned))
            }
            if result.count >= 200 { break }
        }
        return result
    }
    private var reading: some View {
        VStack {
            HStack {
                picker($source, "Read").onChange(of: source) { page = 0 }
                Stepper("Page \(page+1)", value: $page, in: 0...max(0, (books.first { $0.id == source }?.pageCount ?? page+1) - 1))
                Spacer()
                picker($other, "Compare")
            }
            HSplitView {
                List(passages.indices, id: \.self) { n in
                    VStack(alignment: .leading) {
                        Button("Passage \(n+1)") { row = n; response = "" }.buttonStyle(.link)
                        Text(passages[n].quote).textSelection(.enabled)
                    }.padding(6).background(row == n ? Color.accentColor.opacity(0.12) : Color.clear)
                }.frame(minWidth: 245)
                if other != nil {
                    ScrollView { LazyVStack(alignment: .leading) { ForEach(parallel.indices, id: \.self) { evidence(parallel[$0]) } } }.frame(minWidth: 230)
                }
                VStack(alignment: .leading) {
                    Picker("Passage \(row+1)", selection: $mode) {
                        ForEach(["Explain","Arguments, premises and conclusion","Socratic question","Explain equations","Glossary","Comprehension quiz"], id: \.self) { Text($0) }
                    }
                    TextField("Follow-up or quiz answer", text: $followup, axis: .vertical).textFieldStyle(.roundedBorder)
                    Button("Ask about passage") {
                        guard let e = current else { return }
                        work("Reading passage") {
                            let prompt = mode + ". Use only the passage. Flag missing evidence. For quizzes ask first, then assess a submitted answer."
                            let input = String(e.quote.prefix(3800)) + "\nPrior: " + response.prefix(800) + "\nReader: " + followup.prefix(500)
                            if Ollama.strict {
                                let hit = try await client.extract(model: model, question: followup.isEmpty ? mode : followup, scope: "Deep reading", candidates: [e])
                                response = hit.answer
                            } else { response = try await client.assist(prompt, input: String(input), model: model) }
                        }
                    }.disabled(current == nil)
                    ScrollView {
                        VStack(alignment: .leading) {
                            if !response.isEmpty { Text(Ollama.strict ? "Strict extraction" : "AI interpretation").bold(); Text(response).textSelection(.enabled) }
                            if let current { evidence(current) } else { Text("No indexed text on this page.") }
                        }
                    }
                }.padding(.leading, 8).frame(minWidth: 290)
            }
        }.task(id: "\(source?.uuidString ?? "")-\(page)") {
            row = 0; response = ""; followup = ""
            let found = await load(source, page: page)
            if !Task.isCancelled { passages = found }
        }.task(id: other) { parallel = await load(other, page: nil) }
    }

    private func play(_ export: Bool) {
        var url: URL?
        if export {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Discussion.m4a"
            guard panel.runModal() == .OK, let file = panel.url else { return }
            url = file
        }
        let script = lines
        work("Preparing two voices") {
            try await Discussion.render(script, voices: [speaker, guest], pause: pause, emphasis: emphasis,
                dictionary: Pronunciations(dictionary, ignoreCase: ignoreCase), destination: url) { i in
                highlight = i
                status = "Turn \(i+1) of \(script.count)"
            }
        }
    }
    private var audio: some View {
        VStack {
            HStack {
                Picker("Host", selection: $speaker) { ForEach(Speech.english, id: \.self) { Text($0) } }
                Picker("Guest", selection: $guest) { ForEach(Speech.english, id: \.self) { Text($0) } }
                Text("Pause \(pause, specifier: "%.1f") s")
                Slider(value: $pause, in: 0...2).frame(width: 105)
                Toggle("Slower guest", isOn: $emphasis)
            }
            HStack {
                Button("Q&A from findings") {
                    transcript = lab.run?.findings.filter { !$0.sources.isEmpty }.map {
                        $0.question.replacingOccurrences(of: "\n", with: " ") + "\n" + $0.answer.replacingOccurrences(of: "\n", with: " ")
                    }.joined(separator: "\n") ?? ""
                }.disabled(lab.run?.findings.isEmpty != false)
                Button("Draft discussion") {
                    work("Drafting discussion") {
                        let input = lab.run?.report(books) ?? ""
                        transcript = try await client.assist("Write a dialogue between two researchers discussing these findings and uncertainties. One speaker turn per line, alternating host and guest. No labels.", input: String(input.prefix(5000)), model: model)
                    }
                }.disabled(lab.run?.findings.contains { !$0.sources.isEmpty } != true)
                Button("Use reading passage") {
                    if let current { transcript = Narration.sentences(current.quote).map(\.text).joined(separator: "\n") }
                }.disabled(current == nil)
                Spacer()
                Toggle("Ignore dictionary case", isOn: $ignoreCase)
            }
            HSplitView {
                TextEditor(text: $transcript).font(.body).frame(minWidth: 310)
                ScrollViewReader { proxy in
                    ScrollView {
                        let script = lines
                        LazyVStack(alignment: .leading) {
                            ForEach(script.indices, id: \.self) { i in
                                VStack(alignment: .leading) {
                                    Text(i.isMultiple(of: 2) ? speaker : guest).font(.caption.bold())
                                    Text(script[i])
                                }.padding(8).background(highlight == i ? Color.accentColor.opacity(0.2) : .clear).id(i)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.onChange(of: highlight) { proxy.scrollTo(highlight, anchor: .center) }
                }.frame(minWidth: 340)
            }
            HStack {
                Text("\(lines.count) alternating turns · editable draft")
                Spacer()
                Button("Export M4A…") { play(true) }
                Button("Play") { play(false) }.buttonStyle(.borderedProminent)
            }.disabled(lines.isEmpty)
        }
    }
    private var memory: some View {
        HSplitView {
            VStack(alignment: .leading) {
                Picker("Entry", selection: $category) {
                    ForEach(["Journal","Interest","Hypothesis","Evidence"], id: \.self) { Text($0) }
                }
                TextField("Research note", text: $note, axis: .vertical).lineLimit(2...5).textFieldStyle(.roundedBorder)
                HStack {
                    Button(editing == nil ? "Add entry" : "Update") {
                        if let i = lab.notes.firstIndex(where: { $0.id == editing }) {
                            var item = lab.notes.remove(at: i)
                            item.previous.append(item.text)
                            item.text = note; item.category = category; item.date = Date()
                            lab.notes.insert(item, at: 0)
                        } else { lab.notes.insert(.init(category: category, text: note), at: 0) }
                        note = ""; editing = nil
                    }.disabled(note.isEmpty)
                    if editing != nil { Button("Cancel") { editing = nil; note = "" } }
                }
                Button("Rediscover papers from memory") {
                    work("Matching recurring interests and previous findings") {
                        let context = lab.notes.prefix(8).map(\.text).joined(separator: " ")
                        let excluded = Set(lab.notes.compactMap { $0.source?.book })
                        let pool = try await engine.retrieve(String(context.prefix(500)), within: ids.subtracting(excluded))
                        matches = try await client.rerank(context, pool: pool)
                    }
                }.disabled(lab.notes.isEmpty)
                List(lab.notes) { entry in
                    VStack(alignment: .leading) {
                        HStack {
                            Text(entry.category).bold()
                            Text(entry.date.formatted()).font(.caption)
                            Spacer()
                            Button { editing = entry.id; note = entry.text; category = entry.category } label: { Image(systemName: "pencil") }.help("Edit memory")
                            Button {
                                lab.notes.removeAll { $0.id == entry.id }
                                if editing == entry.id { editing = nil; note = "" }
                                matches = []
                            } label: { Image(systemName: "trash") }.help("Delete entry and versions")
                        }
                        if let e = entry.source { Button("Open original") { dismiss(); DispatchQueue.main.async { reveal(e) } } }
                        Text(entry.text).textSelection(.enabled)
                        if !entry.previous.isEmpty { DisclosureGroup("History") { Text(entry.previous.joined(separator: "\n")) } }
                        Button("Find related papers") {
                            work("Connecting library passages") {
                                let pool = try await engine.retrieve(entry.text, within: ids.subtracting([entry.source?.book].compactMap { $0 }))
                                matches = try await client.rerank(entry.text, pool: pool)
                            }
                        }
                    }.buttonStyle(.borderless)
                }
            }.frame(minWidth: 370)
            VStack(alignment: .leading) {
                Picker("Digest", selection: $days) {
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                }.pickerStyle(.segmented)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(lab.digest(days)).textSelection(.enabled)
                        Divider()
                        Text("Related papers").font(.headline)
                        ForEach(matches, id: \.self) { evidence($0) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.padding(.leading).frame(minWidth: 320)
        }
    }
    private var processing: some View {
        HStack {
            VStack {
                HStack {
                    Button("All") { batch = ids }
                    Button("Clear") { batch = [] }
                    Spacer()
                    Text("\(batch.count) selected")
                }
                List(books) { b in
                    Toggle(b.title, isOn: Binding(get: { batch.contains(b.id) }, set: { _ in batch.formSymmetricDifference([b.id]) }))
                }
            }.frame(width: 330)
            VStack(alignment: .leading) {
                HStack {
                    Button("Extract to folder…") {
                        let picker = NSOpenPanel()
                        picker.canChooseDirectories = true
                        picker.canChooseFiles = false
                        picker.canCreateDirectories = true
                        guard picker.runModal() == .OK, let url = picker.url else { return }
                        let output = url.appendingPathComponent("Extraction-" + UUID().uuidString)
                        log = output.path + "\n"
                        work("Extracting") {
                            for b in books where batch.contains(b.id) {
                                try Task.checkCancellation()
                                if ProcessInfo.processInfo.thermalState == .critical { throw LocalError("Paused for cooling. Reselect remaining files.") }
                                status = "Extracting " + b.title
                                do { log += try await engine.extract(b, library: library, output: output) + "\n" }
                                catch { log += b.title + ": " + error.localizedDescription + "\n" }
                            }
                        }
                    }.disabled(batch.isEmpty).buttonStyle(.borderedProminent)
                    Button("Check library integrity") {
                        work("Checking files") {
                            let saved = try Workspace.load(library)
                            var issues = books.filter { !FileManager.default.isReadableFile(atPath: library.file($0).path) }.map(\.title)
                            if ids.count != books.count { issues.append("Duplicate library IDs") }
                            for shelf in saved.shelves where !shelf.members.isSubset(of: ids) { issues.append("Broken collection: " + shelf.title) }
                            for p in saved.projects ?? [] where !Set(p.records.keys).isSubset(of: ids) { issues.append("Broken project: " + p.title) }
                            log = issues.isEmpty ? "Workspace readable · \(ids.count) documents present" : issues.joined(separator: "\n")
                        }
                    }
                }
                ScrollView { Text(log).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }
}
