import SwiftUI
import PDFKit
import Darwin

struct ProjectsView: View {
    let library: Library
    let books: [Book]
    @Binding var desk: Workspace
    let engine: Research
    let client: Ollama
    let models: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var project = Project()
    @State private var panel = "Screen"
    @State private var source: UUID?
    @State private var pdf = PDFView()
    @State private var preview = false
    @State private var focus = false
    @State private var compare: Project.Version?
    @State private var error = ""
    @State private var suggestion = ""
    @State private var replace = false
    @State private var audit: [Project.Insight] = []
    @State private var job: Task<Void,Never>?
    @State private var status = ""
    @State private var initialized = false
    @State private var deleting = false
    @State private var search = ""
    @State private var selectionText = ""
    @AppStorage("lastProject") private var last = ""
    private var papers: [Paper] { desk.references ?? [] }
    private var projects: [Project] { desk.projects ?? [] }
    private var selected: [Book] { books.filter { project.active.contains($0.id) } }
    private var book: Book? { books.first { $0.id == source } }
    private var busy: Bool { job != nil }
    private var review: Review? { desk.reviews?.first { $0.id == project.review } }
    private var document: String { project.document(books, papers) }

    var body: some View {
        VStack(spacing: 10) {
            if !focus {
                HStack {
                    Menu {
                        Button("New project") { switchTo(Project()) }
                        Divider()
                        ForEach(projects) { p in Button(p.title) { switchTo(p) } }
                        Divider()
                        Button("Delete project", role: .destructive) { deleting = true }
                    } label: { Image(systemName: "folder") }.fixedSize().help("Projects")
                    TextField("Project", text: $project.title).textFieldStyle(.plain).font(.headline)
                    Picker("", selection: $panel) {
                        ForEach(["Screen","Gaps","Write","Verify","History","Models"], id: \.self) { Text($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 480)
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                }.disabled(busy)
                TextField("Research question", text: $project.question).textFieldStyle(.roundedBorder).disabled(busy)
                Divider()
            }
            Group {
                switch panel {
                case "Screen": screening
                case "Gaps": analysis
                case "Write": writing
                case "Verify": verification
                case "History": history
                default: routing
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).disabled(busy)
            if busy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(status)
                    Spacer()
                    Button("Cancel") { job?.cancel() }
                }
            }
        }.padding().frame(width: 990, height: 600).interactiveDismissDisabled(busy)
        .onAppear {
            guard !initialized else { return }
            initialized = true
            switchTo(projects.first { $0.id.uuidString == last } ?? projects.first ?? Project())
        }
        .onChange(of: project) { old, new in
            if old.manuscript != new.manuscript { audit = [] }
            persist()
        }
        .onDisappear { job?.cancel(); persist() }
        .alert("Projects", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) {
            Button("OK") { error = "" }
        } message: { Text(error) }
        .confirmationDialog("Delete this project, manuscript and all versions?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete project", role: .destructive) {
                desk.projects?.removeAll { $0.id == project.id }
                switchTo(projects.first ?? Project())
            }
        }
        .sheet(isPresented: Binding(get: { !suggestion.isEmpty }, set: { if !$0 { suggestion = "" } })) {
            VStack(alignment: .leading) {
                Text("AI suggestion · check facts and references").font(.headline)
                HStack {
                    if replace { ScrollView { Text(project.manuscript).textSelection(.enabled) }.frame(width: 300) }
                    TextEditor(text: $suggestion)
                }
                HStack {
                    Button("Discard") { suggestion = "" }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(replace ? "Accept replacement" : "Append to manuscript") {
                        project.snapshot()
                        project.manuscript = replace ? suggestion : project.manuscript + "\n\n" + suggestion
                        project.snapshot(origin: "AI-assisted · accepted by reviewer")
                        suggestion = ""
                    }.buttonStyle(.borderedProminent)
                }
            }.padding().frame(width: 740, height: 430)
        }
    }
    private func persist() {
        var list = projects
        if let i = list.firstIndex(where: { $0.id == project.id }) { list[i] = project }
        else { list.insert(project, at: 0) }
        desk.projects = list
        last = project.id.uuidString
    }
    private func switchTo(_ next: Project) {
        project = next
        compare = nil
        audit = []
        search = ""
        panel = "Screen"
        open(selected.first ?? books.first)
        persist()
    }
    private func open(_ b: Book?, evidence: Evidence? = nil) {
        selectionText = ""
        source = b?.id
        pdf.document = nil
        guard let b else { return }
        do {
            let doc = try library.read(b)
            pdf.document = doc
            if let e = evidence, let page = doc.page(at: e.page) {
                pdf.go(to: page)
                if let span = e.locate(in: page.string ?? ""), let selection = e.selection(on:page,range:span) {
                    pdf.setCurrentSelection(selection, animate: false)
                    pdf.go(to: selection)
                } else if !e.scanned {
                    error = "The saved citation could not be verified on this page."
                }
            }
        } catch { self.error = error.localizedDescription }
    }
    private func save(_ data: Data, _ name: String) {
        let picker = NSSavePanel()
        picker.nameFieldStringValue = name
        if picker.runModal() == .OK, let url = picker.url {
            do { try data.write(to: url, options: .atomic) } catch { self.error = error.localizedDescription }
        }
    }
    private var screening: some View {
        let duplicates = project.duplicates(books, papers)
        return HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading) {
                HStack {
                    TextField("Filter library", text: $search)
                    Menu("Add") {
                        Button("All documents") { add(Set(books.map(\.id))) }
                        ForEach(desk.shelves) { s in Button(s.title) { add(desk.members(s.id)) } }
                    }.fixedSize()
                }
                List(books.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }) { b in
                    HStack {
                        Toggle("", isOn: Binding(get: { project.records[b.id] != nil }, set: { enabled in
                            project.records[b.id] = enabled ? Project.Decision() : nil
                            project.insights = []
                            open(b)
                        })).labelsHidden()
                        Button { open(b) } label: {
                            VStack(alignment: .leading) {
                                Text(b.title).lineLimit(2)
                                Text((project.records[b.id]?.stage.rawValue ?? "Outside project") + (duplicates.contains(b.id) ? " · Possible duplicate" : ""))
                                    .font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }.padding(5).background(source == b.id ? Color.accentColor.opacity(0.15) : .clear)
                }.listStyle(.bordered)
            }.frame(width: 245)
            Pages(view: pdf).frame(minWidth: 320)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    ProtocolForm(project: $project)
                    Text("Eligibility").font(.headline)
                    TextField("Inclusion criteria", text: $project.inclusion, axis: .vertical)
                    TextField("Exclusion criteria", text: $project.exclusion, axis: .vertical)
                    if let b = book, let record = Binding($project.records[b.id]) {
                        Text(b.title).bold().lineLimit(2)
                        StudyAssessment(decision: record).id(b.id)
                        Picker("Final stage", selection: record.stage) {
                            ForEach(Project.Stage.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.onChange(of: record.stage.wrappedValue) { project.insights = [] }
                        TextField("Reason / notes", text: record.reason, axis: .vertical)
                        Picker("Quality", selection: record.design) {
                            Text("Quantitative").tag("Quantitative")
                            Text("Qualitative").tag("Qualitative")
                        }.onChange(of: record.design.wrappedValue) { record.checks.wrappedValue = [] }
                        ForEach(record.wrappedValue.criteria, id: \.self) { label in
                            Toggle(label, isOn: Binding(get: { record.wrappedValue.checks.contains(label) },
                                set: { _ in record.wrappedValue.checks.formSymmetricDifference([label]) }))
                        }
                    }
                    Divider()
                    Text("Study flow").font(.headline)
                    ForEach(project.flow, id: \.self) { step in
                        if step != project.flow.first { Image(systemName: "arrow.down").foregroundStyle(.secondary) }
                        Text(step).font(.callout)
                    }
                    Button("Export flow and evidence table…") {
                        run("Extracting evidence") {
                            let studies = try await engine.extractStudies(project.question, books: selected, papers: papers)
                            save(Data(project.screeningReport(books, studies: studies).utf8), "Screening.md")
                        }
                    }
                }.textFieldStyle(.roundedBorder).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(width: 310)
        }
    }
    private func add(_ ids: Set<UUID>) {
        for id in ids where project.records[id] == nil { project.records[id] = .init() }
    }

    private func run(_ title: String, _ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        status = title
        job = Task {
            defer { job = nil }
            do { try await work() } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    private func results(_ items: [Project.Insight]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(items) { item in
                    Text(item.title).font(.headline)
                    Text(item.text).textSelection(.enabled)
                    ForEach(item.sources, id: \.self) { e in
                        if let b = books.first(where: { $0.id == e.book }) {
                            Button("\(b.title) · p. \(e.page + 1)") { open(b, evidence: e); panel = "Write" }.buttonStyle(.link)
                            Text(e.quote).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                    Divider()
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var analysis: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("\(selected.count) included · exploratory signals, not established gaps").foregroundStyle(.secondary)
                Spacer()
                Button("Compare methods") {
                    run("Reviewing designs and assumptions") {
                        let studies = try await engine.extractStudies(project.question, books: selected, papers: papers)
                        project.insights = Integrity.reason(studies)
                        if project.insights.isEmpty { error = "No comparable evidence identified." }
                    }
                }.disabled(selected.count < 2)
                Button("Analyze gaps") { generate("Gaps") }.disabled(selected.count < 2).buttonStyle(.borderedProminent)
            }
            if project.insights.isEmpty {
                ContentUnavailableView("No gap analysis", systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("Requires two included studies and a research question."))
            } else { results(project.insights) }
        }
    }
    private var verification: some View {
        VStack {
            HStack {
                Text("Sentence checks · textual overlap is not proof").foregroundStyle(.secondary)
                Spacer()
                Button("Save report…") {
                    let rows = audit.map { item in
                        "## " + item.title + "\n\n" + item.text + "\n\n" + item.sources.map { e in
                            "> \(books.first { $0.id == e.book }?.title ?? e.book.uuidString), p. \(e.page + 1): \(e.quote)"
                        }.joined(separator: "\n")
                    }
                    save(Data(rows.joined(separator: "\n\n").utf8), "Citation report.md")
                }.disabled(audit.isEmpty)
                Button("Check citations") {
                    run("Checking indexed pages") {
                        let report = try await engine.audit(project.manuscript, books: books, papers: papers)
                        try Task.checkCancellation()
                        audit = Offline.available ? try await CrossEncoder.verifier.assess(report) : report
                        if report.isEmpty { error = "No citations or candidate claims identified." }
                    }
                }.disabled(project.manuscript.isEmpty).buttonStyle(.borderedProminent)
            }
            results(audit)
        }
    }
    private var reading: some View {
        VStack {
            Picker("Source", selection: Binding(get: { source }, set: { id in open(books.first { $0.id == id }) })) {
                ForEach(books) { b in Text(b.title).tag(Optional(b.id)) }
            }.labelsHidden()
            Pages(view: pdf)
            if let book {
                HStack {
                    Button("Insert citation") { project.manuscript += citation(book) }
                        .onDrag { NSItemProvider(object: citation(book) as NSString) }
                    if !selectionText.isEmpty {
                        Image(systemName: "quote.bubble").help("Drag selected quotation with citation")
                            .onDrag { NSItemProvider(object: selectionText as NSString) }
                    }
                    Button("Quote selection") {
                        guard let selection = pdf.currentSelection, let text = selection.string,
                              let page = selection.pages.first, let doc = pdf.document else {
                            error = "Select a passage in the PDF first."; return
                        }
                        project.manuscript += "\n\n> " + text.split(whereSeparator: \.isWhitespace).joined(separator: " ") +
                            " " + Project.marker(book, papers, doc.index(for: page))
                    }
                }
            }
        }.frame(minWidth: 315)
        .onReceive(NotificationCenter.default.publisher(for: .PDFViewSelectionChanged, object: pdf)) { _ in
            selectionText = ""
            if let b = book, let selection = pdf.currentSelection, let text = selection.string,
               let page = selection.pages.first, let doc = pdf.document {
                selectionText = "> " + text.split(whereSeparator: \.isWhitespace).joined(separator: " ") +
                    " " + Project.marker(b, papers, doc.index(for: page))
            }
        }
    }
    private func citation(_ b: Book) -> String {
        let page = pdf.currentPage.flatMap { pdf.document?.index(for: $0) } ?? 0
        return " " + Project.marker(b, papers, page)
    }
    private var writing: some View {
        VStack {
            HStack {
                Button { focus.toggle() } label: { Image(systemName: focus ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.help("Focus mode")
                Toggle("Preview", isOn: $preview).toggleStyle(.button)
                Button("Snapshot") { project.snapshot() }
                Picker("Review", selection: $project.review) {
                    Text("Included studies").tag(UUID?.none)
                    ForEach(desk.reviews ?? []) { r in Text(r.question).tag(Optional(r.id)) }
                }.frame(maxWidth: 260)
                Spacer()
                Menu("Assist") {
                    Button("Draft outline") { generate("Outline") }
                    ForEach(["Rewrite academically","Proofread","Refine argument"], id: \.self) { title in
                        Button(title) { generate(title) }.disabled(project.manuscript.isEmpty)
                    }
                }.fixedSize()
                Menu("Export") {
                    ForEach(["md","docx","tex"], id: \.self) { ext in
                        Button(ext.uppercased()) {
                            do { save(try Project.export(document, format: ext), "Manuscript." + ext) }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                }.fixedSize()
            }
            HSplitView {
                if !focus { reading }
                TextEditor(text: $project.manuscript).font(.system(size: 15)).lineSpacing(4).frame(minWidth: 275)
                if preview {
                    ScrollView {
                        let lines = document.components(separatedBy: "\n")
                        LazyVStack(alignment: .leading) {
                            ForEach(lines.indices, id: \.self) { n in
                                Text(Project.formatted(lines[n])).textSelection(.enabled)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding()
                    }.frame(minWidth: 255)
                }
            }
            Text("\(project.manuscript.split(whereSeparator: \.isWhitespace).count) words · \(project.versions.count) snapshots")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private var history: some View {
        HStack {
            List(project.versions.reversed()) { version in
                Button((version.origin ?? "Legacy") + "\n" + version.date.formatted(date: .abbreviated, time: .standard)) { compare = version }
            }.frame(width: 200)
            if let compare {
                VStack {
                    Button("Restore snapshot") {
                        project.snapshot()
                        project.manuscript = compare.text
                        panel = "Write"
                    }
                    ScrollView { Text(compare.text).textSelection(.enabled) }
                }.frame(maxWidth: .infinity)
                Divider()
                VStack {
                    Text("Current draft").bold()
                    ScrollView { Text(project.manuscript).textSelection(.enabled) }
                }.frame(maxWidth: .infinity)
            } else { ContentUnavailableView("No snapshot selected", systemImage: "clock") }
        }
    }
    private var routing: some View {
        Form {
            Text(Offline.pro ? "Research Pro" : "Standard").font(.title2.bold())
            Text("Available memory: " + ByteCountFormatter.string(fromByteCount: Int64(Project.availableMemory), countStyle: .memory))
            ForEach(Project.tasks, id: \.self) { role in
                Picker(role, selection: Binding(get: { project.roles[role] ?? "" }, set: { project.roles[role] = $0 })) {
                    Text("Automatic").tag("")
                    ForEach(models, id: \.self) { Text($0).tag($0) }
                }
            }
        }.formStyle(.grouped)
    }
    private func generate(_ action: String) {
        run("Selecting local models") {
            let inventory = try await client.inventory()
            func model(_ role: String) throws -> String {
                try Project.choose(role, preferences: project.roles, inventory: inventory, available: UInt64(Project.availableMemory))
            }
            if Ollama.strict && action == "Gaps" {
                let studies = try await engine.extractStudies(project.question, books: selected, papers: papers)
                project.insights = Integrity.reason(studies)
                if project.insights.isEmpty { error = "Insufficient evidence for comparison." }
                return
            }
            if action == "Gaps" || action == "Outline" {
                let topic = project.question.isEmpty && action == "Outline" ? review?.question ?? "" : project.question
                guard !topic.isEmpty else { throw LocalError("Enter a research question.") }
                let studies: [Study]
                if action == "Outline", let review {
                    studies = review.included
                } else {
                    guard !selected.isEmpty else { throw LocalError("Mark documents Included under Screen.") }
                    let retriever = try model("Retrieval")
                    status = "Expanding search terms · " + retriever
                    let terms = try await client.assist("Return three search terms only.", input: String(topic.prefix(500)), model: retriever)
                    studies = try await engine.extractStudies(topic + " " + terms.prefix(90), books: selected, papers: papers).filter(\.included)
                }
                let gaps = action == "Gaps"
                guard studies.count >= (gaps ? 2 : 1) else { throw LocalError("Too few distinct matching studies.") }
                let writer = try model(gaps ? "Reasoning" : "Writing")
                var signals = gaps ? Project.gaps(studies) : []
                var output: [String] = []
                let count = (studies.count + 3) / 4
                for n in 0..<count {
                    status = "\(action) · \(writer) · \(n+1)/\(count)"
                    let group = studies[(n * studies.count / count)..<((n+1) * studies.count / count)]
                    let evidence = group.flatMap { [$0.finding, $0.method, $0.limitation].compactMap { $0 } }
                    let data = evidence.compactMap { e -> String? in
                        guard let b = books.first(where: { $0.id == e.book }) else { return nil }
                        return Project.marker(b, papers, e.page) + " " + e.quote
                    }.joined(separator: "\n")
                    let instruction = gaps ? "Compare methodological weaknesses. Propose one specific research question and testable hypothesis based only on these excerpts. Do not claim a field-wide gap." : "Draft a concise Markdown academic outline with headings and the supplied citation markers."
                    let context = gaps ? "" : (review?.sections.map(\.text).joined(separator: "\n") ?? "")
                    let input = String(topic.prefix(500)) + "\n" + String(context.prefix(1600)) + "\n" + data
                    let result = try await client.assist(instruction, input: input, model: writer)
                    signals.append(.init(title: "AI hypothesis · \(writer)", text: result, sources: evidence))
                    output.append(result)
                }
                try Task.checkCancellation()
                if gaps { project.insights = signals; return }
                replace = false
                suggestion = output.joined(separator: "\n\n")
            } else {
                let writer = try model("Writing")
                var remaining = project.manuscript[...]
                var output: [String] = []
                while !remaining.isEmpty {
                    let block = remaining.prefix(4800)
                    let end = block.count == remaining.count ? block.endIndex :
                        block.dropFirst(3000).lastIndex(where: \.isWhitespace) ?? block.endIndex
                    status = "\(action) · \(writer) · part \(output.count+1)"
                    let result = try await client.assist(action + ". Preserve Markdown, meaning and all citations.",
                        input: String(remaining[..<end]), model: writer)
                    output.append(result)
                    remaining = remaining[end...]
                }
                try Task.checkCancellation()
                replace = true
                suggestion = output.joined(separator: "\n\n")
            }
        }
    }
}
