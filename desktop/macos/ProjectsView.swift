import SwiftUI
import PDFKit
import Darwin
import UniformTypeIdentifiers

struct ProjectsView: View {
    let library: Library
    let books: [Book]
    @Binding var desk: Workspace
    let engine: Research
    let client: Ollama
    let models: [String]
    let startsInWriter: Bool
    let prepareAssistant: @MainActor () async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var project = Project()
    @State private var panel = "Screen"
    @State private var source: UUID?
    @State private var pdf = PDFView()
    @StateObject private var writer = WriterHost()
    @State private var sideBySide = false
    @State private var passage = ""
    @State private var ticket: Int?
    private let revisionActions = ["Proofread","Rewrite academically","Refine argument","Make concise"]
    @State private var editingPassage = false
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
                        Button("New project") { leavingWriter { switchTo(Project()) } }
                        Divider()
                        ForEach(projects) { p in Button(p.title) { leavingWriter { switchTo(p.id == project.id ? project : p) } } }
                        Divider()
                        Button("Delete project", role: .destructive) { deleting = true }
                    } label: { Image(systemName: "folder") }.fixedSize().help("Projects")
                    TextField("Project", text: $project.title).textFieldStyle(.plain).font(.headline)
                    Picker("", selection: Binding(get: {panel},set: { next in leavingWriter { panel = next } })) {
                        ForEach(["Screen","Gaps","Write","Verify","History","Models"], id: \.self) { Text($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 480)
                    Button("Done") { leavingWriter { dismiss() } }.keyboardShortcut(.cancelAction)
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
        }.padding().frame(width: 990, height: 640).interactiveDismissDisabled(busy || panel == "Write")
        .onAppear {
            guard !initialized else { return }
            initialized = true
            switchTo(projects.first { $0.id.uuidString == last } ?? projects.first ?? Project())
            if startsInWriter { panel = "Write" }
        }
        .onChange(of: project) { old, new in
            if old.manuscript != new.manuscript { audit = [] }
            persist()
        }
        .onDisappear { job?.cancel(); persist(); writer.closePage(); writer.update = nil; writer.reviseSelection = nil }
        .onChange(of: writer.error) { _, value in
            if !value.isEmpty { error = value; writer.error = "" }
        }
        .sheet(isPresented:$editingPassage) {
            VStack(alignment:.leading) {
                Text("Passage to revise").font(.headline)
                Menu("Choose paragraph") {
                    ForEach(Array(project.manuscript.components(separatedBy:"\n").enumerated()),id:\.offset) { _,line in
                        if !line.isEmpty && !line.hasPrefix("#") {
                            Button(String(line.prefix(95))) { passage = line; ticket = nil }
                        }
                    }
                }
                ScrollView {
                    Text(passage.isEmpty ? "Select a passage or choose a paragraph." : passage)
                        .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10)
                }.background(.quaternary.opacity(0.3),in:RoundedRectangle(cornerRadius:6))
                HStack {
                    Button("Cancel") { editingPassage = false }
                    Spacer()
                    ForEach(revisionActions,id:\.self) { action in
                        Button(action) { editingPassage = false; generate(action) }
                    }.disabled(passage.isEmpty || passage.count > 4800 || passage.contains("\n"))
                }
            }.padding().frame(width:740,height:300).themed()
        }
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
                    if replace { ScrollView { Text(passage).textSelection(.enabled) }.frame(width: 300) }
                    TextEditor(text: $suggestion)
                }
                HStack {
                    Button("Discard") { suggestion = "" }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(replace ? "Accept replacement" : "Insert at cursor") {
                        let proposed = suggestion
                        if replace {
                            do { try WriterPassage(passage).validate(proposed) }
                            catch { reviewIssue = error.localizedDescription; return }
                        }
                        reviewIssue = ""
                        suggestion = ""
                        run("Applying reviewed edit") {
                            try await writer.flush()
                            project.snapshot(origin:"Before AI edit")
                            if replace {
                                try await writer.replace(passage,with:proposed,ticket:ticket)
                            } else {
                                _ = try await writer.perform("insert",["text":proposed])
                            }
                            try await writer.flush()
                            project.snapshot(origin:"AI-assisted · accepted by reviewer")
                        }
                    }.buttonStyle(.borderedProminent).disabled(suggestion.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
                if !reviewIssue.isEmpty { Text(reviewIssue).foregroundStyle(.red).font(.callout) }
            }.padding().frame(width: 740, height: 430).themed()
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
                if let span = e.locate(on:page), let selection = e.selection(on:page,range:span) {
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
            Pages(view: pdf,customize:sourceMenu).frame(minWidth: 320)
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
            Pages(view: pdf,customize:sourceMenu)
            if let book {
                HStack {
                    Button("Insert citation") { insert(citation(book)) }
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
                        guard selection.pages.count == 1 else { error = "Quote one page at a time."; return }
                        insert("“" + text.split(whereSeparator: \.isWhitespace).joined(separator: " ") + "” " +
                            Project.marker(book, papers, doc.index(for: page)))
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
    private func sourceMenu(_ menu:DocumentMenu,_ target:PageTarget) {
        guard let book else { return }
        let marker=Project.marker(book,papers,target.index)
        if panel=="Write" {
            if target.singlePage {
                menu.command("Quote Selection in Writer","text.quote",enabled:writer.ready && !busy) {
                    insert(target.quotation(marker))
                }
            }
            menu.command("Insert Citation in Writer","book.closed",enabled:writer.ready && !busy) { insert(" "+marker) }
            menu.addItem(.separator())
        }
        menu.citations(target,marker:marker)
    }
    private func citation(_ b: Book) -> String {
        let page = pdf.currentPage.flatMap { pdf.document?.index(for: $0) } ?? 0
        return " " + Project.marker(b, papers, page)
    }
    private func leavingWriter(_ next: @escaping @MainActor () -> Void) {
        guard panel == "Write", writer.ready else { next(); return }
        run("Saving manuscript") {
            try await writer.flush()
            persist()
            next()
        }
    }
    @State private var reviewIssue = ""
    private func choosePassage(_ fallback:String = "") {
        guard !Ollama.strict else { error="Strict Academic Mode blocks generative drafting."; return }
        run("Reading selection") {
            let target = try await writer.revisionTarget()
            try await writer.flush()
            passage = target.text.isEmpty ? fallback : target.text
            ticket = target.ticket
            editingPassage = true
        }
    }
    private func launchWriter(file: Data? = nil, template: String = "") {
        let id = project.id
        writer.reviseSelection = { text in
            guard project.id == id, writer.ready, !busy else { return }
            choosePassage(text)
        }
        writer.update = { state in
            guard project.id == id else { return }
            project.writerFile = state.data
            project.manuscript = state.text
        }
        writer.open(data:file, text:project.manuscript, title:project.title, template:template)
    }
    private func replaceDraft(file: Data? = nil, template: String = "") {
        leavingWriter {
            project.snapshot(origin:"Before "+(template.isEmpty ? "opening DOCX" : template))
            launchWriter(file:file,template:template)
        }
    }
    private func insert(_ value: String) {
        run("Inserting passage") {
            _ = try await writer.perform("insert",["text":value])
            try await writer.flush()
        }
    }
    private func updateZotero(refresh: Bool) {
        run(refresh ? "Refreshing Zotero fields" : "Building Zotero bibliography") {
            try await writer.flush()
            guard let uris=try await writer.perform("zoteroURIs") as? [String], !uris.isEmpty else {
                throw LocalError("No Zotero fields linked to this library.")
            }
            let source=refresh ? try await ZoteroReader().fetch() : papers
            var cited=[Paper]()
            for uri in uris {
                let matches=source.filter { $0.zoteroURI==uri }
                guard matches.count==1, var paper=matches.first, let local=papers.first(where:{$0.zoteroURI==uri}) else {
                    throw LocalError("Missing or ambiguous Zotero item. Reimport the library or refresh in Word.")
                }
                paper.id=local.id; paper.key=local.key; paper.book=local.book
                cited.append(paper)
            }
            let bibliography=try await CitationEngine.format(cited,as:"apa").text
            if refresh {
                var records=[[String:Any]]()
                for paper in cited {
                    try Task.checkCancellation()
                    records.append(try await paper.writerRecord())
                }
                project.snapshot(origin:"Before Zotero refresh")
                _ = try await writer.perform("zoteroRefresh",["records":records,"bibliography":bibliography])
                for paper in cited {
                    if let i=desk.references?.firstIndex(where:{$0.id==paper.id}) { desk.references?[i]=paper }
                }
            } else {
                _ = try await writer.perform("zoteroBib",["text":bibliography])
            }
            try await writer.flush()
        }
    }
    private var referencesMenu: some View {
        Menu("References") {
            Button("Import local Zotero library",systemImage:"square.and.arrow.down") {
                run("Reading local Zotero library") {
                    let items = try await ZoteroReader().fetch()
                    _ = desk.importReferences(items)
                }
            }
            Menu("Insert reference",systemImage:"text.quote") {
                ForEach(papers) { p in
                    Button(p.zoteroURI == nil ? p.title : "Zotero: "+p.title) {
                        run("Inserting reference") {
                            let input=try await p.writerRecord()
                            _ = try await writer.perform(p.zoteroURI == nil ? "cite":"zotero",input)
                            try await writer.flush()
                        }
                    }
                }
            }.disabled(papers.isEmpty)
            Button("Insert Word bibliography",systemImage:"list.number") { run("Creating bibliography") { _ = try await writer.perform("bib") } }
            Button("Insert Zotero bibliography",systemImage:"books.vertical") { updateZotero(refresh:false) }
            Button("Refresh Zotero fields",systemImage:"arrow.clockwise") { updateZotero(refresh:true) }
        }.fixedSize()
    }
    private var writerMenu: some View {
        Menu("File") {
            Button("Open DOCX…",systemImage:"folder") {
                let picker = NSOpenPanel()
                picker.allowedContentTypes = [UTType(filenameExtension:"docx")!]
                guard picker.runModal() == .OK, let url = picker.url else { return }
                do {
                    guard try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max <= 24*1024*1024
                        else { throw LocalError("Choose a DOCX smaller than 24 MiB.") }
                    replaceDraft(file:try Data(contentsOf:url))
                } catch { self.error = error.localizedDescription }
            }
            Menu("New from template",systemImage:"doc.badge.plus") {
                ForEach(["Journal","Thesis","Dissertation"],id:\.self) { name in
                    Button(name) { replaceDraft(template:name) }
                }
            }
            Button("Snapshot",systemImage:"clock.arrow.circlepath") { leavingWriter { project.snapshot() } }
            Divider()
            ForEach(["docx","pdf","md","tex"],id:\.self) { ext in
                Button("Export "+ext.uppercased()+"…",systemImage:"square.and.arrow.up") {
                    run("Preparing manuscript") {
                        let state = try await writer.flush()
                        let data: Data
                        switch ext {
                        case "docx": data = state.data
                        case "pdf": data = try await writer.pdf()
                        default: data = try Project.export(document,format:ext)
                        }
                        save(data,"Manuscript."+ext)
                    }
                }
            }
        }.fixedSize()
    }
    private func editorCommand(_ command:String) {
        run("Editing document") {
            _ = try await writer.perform(command)
            try await writer.flush()
        }
    }
    private var editMenu: some View {
        Menu("Edit") {
            Button("Undo",systemImage:"arrow.uturn.backward") { editorCommand("undo") }
            Button("Redo",systemImage:"arrow.uturn.forward") { editorCommand("redo") }
            Divider()
            Button("Bold",systemImage:"bold") { editorCommand("bold") }
            Button("Italic",systemImage:"italic") { editorCommand("italic") }
            Button("Underline",systemImage:"underline") { editorCommand("underline") }
        }.fixedSize().disabled(!writer.ready)
    }
    private var assistMenu: some View {
        Menu {
            if Ollama.strict {
                Text("Strict Academic Mode: drafting disabled")
            } else {
                Section("Selection or current paragraph") {
                    ForEach(revisionActions,id:\.self) { action in
                        Button(action,systemImage:action == "Proofread" ? "text.badge.checkmark" : "pencil.line") {
                            generate(action,fromEditor:true)
                        }
                    }
                    Button("Choose passage…",systemImage:"text.cursor") { choosePassage() }
                }
                Section("Research project") {
                    Button("Draft outline from sources",systemImage:"list.bullet.indent") { generate("Outline") }
                }
            }
        } label: { Label("Assist",systemImage:"sparkles") }
        .fixedSize().disabled(!writer.ready)
    }
    private var writing: some View {
        VStack(spacing:6) {
            HStack {
                Button { focus.toggle() } label: {
                    Image(systemName:focus ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }.help("Focus mode")
                Button { sideBySide.toggle() } label: { Image(systemName:"sidebar.left") }
                    .help("Show or hide source PDF")
                Text("Writer").font(.headline)
                writerMenu
                editMenu
                referencesMenu
                assistMenu
                if !Ollama.strict {
                    Button("Proofread",systemImage:"text.badge.checkmark") { generate("Proofread",fromEditor:true) }
                        .help("Proofread selection or current paragraph").disabled(!writer.ready)
                }
                Button("Strict audit") {
                    run("Checking claims against indexed passages") {
                        try await writer.flush()
                        let text = project.manuscript
                        focus = false
                        panel = "Verify"
                        guard Offline.available else { throw LocalError("The strict verifier needs the offline edition.") }
                        let rows = try await engine.audit(text, books:books, papers:papers)
                        let checked = try await CrossEncoder.verifier.assess(rows)
                        try Task.checkCancellation()
                        audit = checked.map { item in
                            let supported = !item.sources.isEmpty && item.title.contains(" · Supported · ")
                                && !item.title.contains("Review required") && !item.title.contains("Uncited")
                            return supported ? item : Project.Insight(title:"Insufficient or disputed evidence · " + item.title,
                                                                      text:item.text, sources:item.sources)
                        }
                        if audit.isEmpty { error = "No verifiable claims. This draft has not been validated." }
                    }
                }
                Spacer()
                if !writer.ready {
                    Button("Reopen saved draft") { launchWriter(file:project.writerFile) }
                } else {
                    Text(writer.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            HSplitView {
                if sideBySide && !focus && !books.isEmpty { reading }
                WriterCanvas(host:writer).frame(minWidth:450)
            }
        }
        .onAppear { launchWriter(file:project.writerFile) }
        .onDisappear { writer.closePage(); writer.update = nil; writer.reviseSelection = nil }
        .onChange(of:writer.ready) { _,ready in
            if ready { Task { do { try await writer.flush() } catch { self.error = error.localizedDescription } } }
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
                        project.writerFile = compare.writerFile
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
            if let native=client.native {
                LabeledContent("AI provider",value:native.name)
                if let issue=native.unavailable { Text(issue).foregroundStyle(.secondary) }
            } else {
                ForEach(Project.tasks, id: \.self) { role in
                    Picker(role, selection: Binding(get: { project.roles[role] ?? "" }, set: { project.roles[role] = $0 })) {
                        Text("Active model").tag("")
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }
                }
            }
        }.formStyle(.grouped)
    }
    private func generate(_ action: String, fromEditor: Bool = false) {
        run("Selecting local models") {
            reviewIssue = ""
            if Ollama.strict && action == "Gaps" {
                let studies = try await engine.extractStudies(project.question, books: selected, papers: papers)
                project.insights = Integrity.reason(studies)
                if project.insights.isEmpty { error = "Insufficient evidence for comparison." }
                return
            }
            guard !Ollama.strict else { throw LocalError("Strict Academic Mode blocks generative drafting.") }
            if fromEditor {
                let target = try await writer.revisionTarget()
                try await writer.flush()
                ticket = target.ticket
                passage = target.text
                if passage.isEmpty { editingPassage = true; return }
            }
            guard let active=await prepareAssistant() else {
                throw LocalError(client.native?.unavailable ?? "Choose a connected model in Ask.")
            }
            try Task.checkCancellation()
            let inventory = try await client.inventory()
            func model(_ role: String) throws -> String {
                if client.native != nil || project.roles[role]?.isEmpty != false { return active }
                return try Project.choose(role, preferences: project.roles, inventory: inventory, available: UInt64(Project.availableMemory))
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
                status = "\(action) · \(writer)"
                let proposed = try await client.revisePassage(passage,action:action,model:writer)
                try Task.checkCancellation()
                guard proposed != passage else { throw LocalError("No changes suggested for this passage.") }
                replace = true
                suggestion = proposed
            }
        }
    }
}
