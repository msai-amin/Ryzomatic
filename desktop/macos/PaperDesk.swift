import SwiftUI
import PDFKit
import UniformTypeIdentifiers

private struct EquationReview: View {
    struct Input: Identifiable {
        let id = UUID()
        let equation: PaperEquation
        let image: Data
        let page, index: Int
    }
    let input: Input
    @State private var transcript: String
    @State private var error = ""
    @Environment(\.dismiss) private var dismiss

    init(input: Input) {
        self.input = input
        _transcript = State(initialValue:input.equation.expression)
    }

    var body: some View {
        let latex = PaperMath.latex(transcript)
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Equation review").font(.title2.bold())
                Spacer()
                Text("Page \(input.page)").foregroundStyle(.secondary)
            }
            if let image = NSImage(data:input.image) {
                Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:152)
            }
            if !input.equation.imageOnly {
                Text(verbatim:input.equation.source.text).textSelection(.enabled).foregroundStyle(.secondary)
            }
            if let alternate = input.equation.alternate {
                Button("Use other OCR reading: \(alternate)") { transcript = alternate }
            }
            TextField("Transcription",text:$transcript,axis:.vertical)
                .font(.body.monospaced()).lineLimit(1...4)
            Text("LaTeX draft").font(.headline)
            Text(verbatim:latex ?? "No supported transcription")
                .font(.body.monospaced()).textSelection(.enabled)
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            HStack {
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button {
                    guard let latex else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(latex,forType:.string)
                } label: { Image(systemName:"doc.on.doc") }
                    .disabled(latex==nil).help("Copy LaTeX draft").accessibilityLabel("Copy LaTeX draft")
                Button("Export LaTeX") {
                    guard let latex else { return }
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "Page-\(input.page)-Equation-\(input.index).tex"
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    do { try latex.write(to:url,atomically:true,encoding:.utf8); dismiss() }
                    catch { self.error = error.localizedDescription }
                }.disabled(latex==nil).buttonStyle(.borderedProminent)
            }
        }.padding(20).frame(width:620)
    }
}

@MainActor struct PaperDesk: View {
    enum Tab: String, CaseIterable {
        case inspect = "Page evidence", chapters = "Chapters", compare = "Compare versions"
        case prepare = "Prepare papers", organize = "PDF organizer"
        var icon: String {
            switch self {
            case .inspect: "viewfinder"
            case .chapters: "list.bullet.indent"
            case .compare: "rectangle.split.2x1"
            case .prepare: "square.stack.3d.up"
            case .organize: "doc.on.doc"
            }
        }
    }
    let library: Library
    let books: [Book]
    let book: Book
    let count: Int
    let research: Research
    let client: Ollama
    let getModel: () async -> String
    let open: (Evidence) -> Void
    let jump: (UUID,Int) -> Void
    let speak: (Range<Int>) -> Void
    let save: (Finding) -> Void
    @State var page: Int
    @Environment(\.dismiss) private var dismiss
    @State private var tab = Tab.inspect
    @State private var tools = PaperTools()
    @State private var sheet: PaperPage?
    @State private var mode = "Sources"
    @State private var busy: Task<Void,Never>?
    @State private var status = ""
    @State private var error = ""
    @State private var output: URL?
    @State private var chapters: [PaperChapter] = []
    @State private var chapter = 0
    @State private var query = ""
    @State private var hits: [Hit] = []
    @State private var answer: Finding?
    @State private var other: UUID?
    @State private var changes: [RevisionPage] = []
    @State private var selected = Set<UUID>()
    @State private var recipe = PaperRecipe()
    @State private var ranges = ""
    @State private var rotation = 0
    @State private var append: UUID?
    @State private var strip = false
    @State private var previews: [Data] = []
    @State private var review: EquationReview.Input?

    private var pdfs: [Book] { books.filter { $0.ext == "pdf" } }
    private var active: PaperChapter? { chapters.first { $0.id == chapter } }

    var body: some View {
        VStack(spacing:0) {
            HStack {
                Image(systemName:"doc.text.magnifyingglass").font(.title2).foregroundStyle(.tint)
                Text("PDF Studio").font(.title2.bold())
                Divider().frame(height:18)
                Text(book.title).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(16)
            Divider()
            HStack(spacing:0) {
                VStack(spacing:5) {
                    ForEach(Tab.allCases,id:\.self) { item in
                        Button {
                            tab = item
                        } label: {
                            HStack {
                                Image(systemName:item.icon).frame(width:19)
                                Text(item.rawValue)
                                Spacer()
                            }.padding(8).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .background(tab == item ? Color.accentColor.opacity(0.16) : .clear,in:RoundedRectangle(cornerRadius:6))
                            .disabled(busy != nil || count == 0 && item != .organize && item != .prepare)
                    }
                    Spacer()
                }.padding(10).frame(width:185).background(.quaternary.opacity(0.5))
                Divider()
                VStack(alignment:.leading,spacing:14) {
                    switch tab {
                    case .inspect: inspect
                    case .chapters: chapterTools
                    case .compare: compare
                    case .prepare: preparation
                    case .organize: organizer
                    }
                }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).disabled(busy != nil)
            }
            Divider()
            HStack {
                if busy != nil { ProgressView().controlSize(.small) }
                if !error.isEmpty { Text(error).foregroundStyle(.red).lineLimit(2).help(error) }
                else { Text(status).foregroundStyle(.secondary).lineLimit(1).help(status) }
                Spacer()
                if busy != nil { Button("Cancel") { busy?.cancel() } }
                if let output { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([output]) } }
            }.padding(.horizontal,16).frame(height:46)
        }.frame(width:910,height:598).background(.background)
        .onAppear {
            selected = count > 0 ? [book.id] : []
            other = pdfs.first { $0.id != book.id }?.id
            if count == 0 { tab = .organize } else { loadPage() }
        }
        .onChange(of:tab) {
            status = ""; error = ""; output = nil
            if tab == .chapters && chapters.isEmpty {
                run("Finding chapters") {
                    chapters = try await tools.chapters(book,library:library)
                    chapter = chapters.first { $0.pages.contains(page) }?.id ?? 0
                }
            }
        }
        .onDisappear { busy?.cancel() }
        .sheet(item:$review) { EquationReview(input:$0).themed() }
    }

    private func run(_ message: String, _ work: @escaping @MainActor () async throws -> Void) {
        guard busy == nil else { return }
        status = message; error = ""; output = nil
        busy = Task {
            defer { busy = nil }
            do {
                try await work()
                if status == message { status = "" }
            } catch { self.error = Task.isCancelled ? "Cancelled" : error.localizedDescription; status = "" }
        }
    }

    private func folder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func destination(_ name:String, _ type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func loadPage() {
        sheet = nil; previews = []
        run("Reading page \(page+1)") {
            let result = try await tools.inspect(book,library:library,page:page,research:research)
            previews = try await tools.images(result,book:book,library:library)
            sheet = result
            let tables = result.tables.count == 1 ? "1 table" : "\(result.tables.count) tables"
            let figures = result.figures.count == 1 ? "1 figure candidate" : "\(result.figures.count) figure candidates"
            status = "\(result.scanned ? "Vision OCR" : "PDFKit")  ·  \(tables)  ·  \(figures)"
        }
    }

    private var inspect: some View {
        Group {
            HStack {
                Button { page -= 1; loadPage() } label: { Image(systemName:"chevron.left") }.disabled(page <= 0).help("Previous page")
                Text("Page \(page+1) of \(count)").monospacedDigit()
                Button { page += 1; loadPage() } label: { Image(systemName:"chevron.right") }.disabled(page+1>=count).help("Next page")
                Spacer()
                Picker("View",selection:$mode) {
                    ForEach(["Sources","Markdown"],id:\.self) { Text($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:200)
            }
            if let sheet {
                ScrollView {
                    if mode == "Markdown" {
                        Text(verbatim:sheet.markdown).font(.body.monospaced()).textSelection(.enabled)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    } else {
                        VStack(alignment:.leading,spacing:12) {
                            ForEach(sheet.tables.indices,id:\.self) { i in gridView(sheet.tables[i],sheet,i) }
                            if let equations = sheet.equations {
                                Text("Equation candidates").font(.headline)
                                ForEach(equations.indices,id:\.self) { i in
                                    let item = equations[i]
                                    let index = sheet.figures.count+i
                                    HStack {
                                        if let number = item.number { Text("(\(number))").bold() }
                                        Text(verbatim:item.imageOnly ? "Image only" : item.source.text)
                                            .font(.body.monospaced()).textSelection(.enabled)
                                        Spacer()
                                        if previews.indices.contains(index) {
                                            Button {
                                                review = .init(equation:item,image:previews[index],page:page+1,index:i+1)
                                            } label: { Image(systemName:"square.and.pencil") }
                                                .help("Review transcription and export LaTeX")
                                                .accessibilityLabel("Review transcription")
                                            Button {
                                                guard let url = destination("Page-\(page+1)-Equation-\(i+1).png",.png) else { return }
                                                let data = previews[index]
                                                run("Exporting equation") { try data.write(to:url,options:.atomic); output = url }
                                            } label: { Image(systemName:"square.and.arrow.down") }.help("Export source image")
                                        }
                                        sourceButton(item.source.evidence(book:book.id,page:sheet,section:"Equation"))
                                    }
                                    if let alternate = item.alternate {
                                        Label("Other OCR reading: \(alternate)",systemImage:"exclamationmark.triangle")
                                            .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                                    }
                                    if let draft = item.latex, !sheet.scanned {
                                        HStack {
                                            Text("LaTeX draft").font(.caption).foregroundStyle(.secondary)
                                            Text(verbatim:draft).font(.body.monospaced()).textSelection(.enabled)
                                            Spacer()
                                            Button {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(draft,forType:.string)
                                            } label: { Image(systemName:"doc.on.doc") }
                                                .help("Copy LaTeX draft").accessibilityLabel("Copy LaTeX draft")
                                        }
                                    }
                                    if previews.indices.contains(index), let image = NSImage(data:previews[index]) {
                                        Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:104)
                                    }
                                }
                            }
                            ForEach(sheet.figures.indices,id:\.self) { i in figureView(sheet,i) }
                            Text("Passages").font(.headline).padding(.top,6)
                            ForEach(sheet.blocks.indices,id:\.self) { i in
                                let row = sheet.blocks[i]
                                HStack(alignment:.top) {
                                    Text(sheet.sections[i]).lineLimit(2).font(.caption).foregroundStyle(.secondary)
                                        .frame(width:104,alignment:.leading)
                                    Text(verbatim:row.text).textSelection(.enabled)
                                    Spacer()
                                    sourceButton(row.evidence(book:book.id,page:sheet,section:sheet.sections[i]))
                                }
                            }
                        }.padding(.trailing,6)
                    }
                }
            }
        }
    }

    private func sourceButton(_ source: Evidence) -> some View {
        Button { dismiss(); open(source) } label: { Image(systemName:"scope") }
            .help("Locate original on page \(source.page+1)").accessibilityLabel("Locate source")
    }

    private func gridView(_ grid: PaperGrid,_ sheet: PaperPage,_ i: Int) -> some View {
        let part = PaperTableSeries.Part(sheet)
        let caption = part?.grid != nil ? part?.caption : nil
        return VStack(alignment:.leading) {
            HStack {
                Text("Table \(caption?.key ?? String(i+1))").font(.headline)
                if grid.numericOnly == true { Text("Unverified headers").foregroundStyle(.secondary) }
                if caption?.continuation != nil { Text("Continued").foregroundStyle(.secondary) }
                Spacer()
                Button("Export CSV") {
                    guard let url = destination("Page-\(page+1)-Table-\(i+1).csv",.commaSeparatedText) else { return }
                    run("Writing CSV") { try grid.csv.write(to:url,atomically:true,encoding:.utf8); output = url }
                }
            }
            ScrollView(.horizontal) {
                Grid(alignment:.leading,horizontalSpacing:14,verticalSpacing:8) {
                    if let groups = grid.groups {
                        GridRow {
                            Color.clear.gridCellUnsizedAxes([.horizontal,.vertical])
                            ForEach(groups,id:\.first) { group in
                                Button {
                                    dismiss()
                                    open(group.title.evidence(book:book.id,page:sheet,section:"Table"))
                                } label: {
                                    Text(verbatim:group.title.text).fontWeight(.semibold)
                                        .frame(maxWidth:.infinity).padding(.bottom,5)
                                        .overlay(alignment:.bottom) {
                                            Rectangle().fill(Color.secondary.opacity(0.25)).frame(height:1)
                                        }
                                }.buttonStyle(.plain).gridCellColumns(group.count).help("Locate group heading")
                            }
                        }
                    }
                    ForEach(grid.rows.indices,id:\.self) { r in
                        GridRow {
                            ForEach(grid.visibleColumns(in:r),id:\.self) { c in
                                if let span = grid.rows[r][c] {
                                    let width = grid.merged?[span.start] ?? 1
                                    let label = grid.label(for:span)
                                    let alignment: Alignment = grid.groups != nil && c > 0 ? .center : .leading
                                    Button {
                                        dismiss()
                                        open(span.evidence(book:book.id,page:sheet,section:"Table",caption:label))
                                    } label: {
                                        Text(verbatim:span.text).fontWeight(r == 0 ? .semibold : .regular)
                                            .frame(minWidth:100,alignment:alignment)
                                            .foregroundStyle(r == 0 ? Color.primary : Color.accentColor)
                                    }.buttonStyle(.plain).gridCellColumns(width)
                                        .help(width > 1 ? "Merged value across \(width) columns" : label ?? "Locate table source")
                                        .accessibilityLabel(Text(verbatim:label.map { $0 + ": " + span.text } ?? span.text))
                                } else if r == 0 && grid.numericOnly == true {
                                    Text(grid.header[c]).font(.callout).foregroundStyle(.secondary)
                                } else {
                                    Text("–").frame(minWidth:100,alignment:grid.groups != nil && c > 0 ? .center : .leading)
                                        .foregroundStyle(.secondary).accessibilityLabel("Empty cell")
                                }
                            }
                        }
                    }
                }.padding(12)
            }.background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:6))
        }
    }

    private func figureView(_ sheet: PaperPage,_ i: Int) -> some View {
        let figure = sheet.figures[i]
        return VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(figure.caption.text).font(.headline).lineLimit(2)
                Spacer()
                sourceButton(figure.caption.evidence(book:book.id,page:sheet,section:"Figure"))
            }
            if previews.indices.contains(i), let image = NSImage(data:previews[i]) {
                Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:220)
                HStack {
                    Button("Export PNG") {
                        guard let url = destination("Figure-\(i+1).png",.png) else { return }
                        run("Writing figure") { try previews[i].write(to:url,options:.atomic); output = url }
                    }
                    Button("Animate with Manim",systemImage:"film") {
                        guard let url = destination("Figure-\(i+1).mp4",.mpeg4Movie) else { return }
                        run("Rendering with Manim") {
                            let clip = try await VisualEngine().renderFigure(previews[i],page:page)
                            try Data(contentsOf:clip.movie).write(to:url,options:.atomic)
                            output = url
                        }
                    }.disabled(!VisualEngine().canRender)
                }
            }
        }
    }

    private var chapterTools: some View {
        Group {
            HStack {
                Picker("Chapter",selection:$chapter) {
                    ForEach(chapters) { part in Text("\(part.title) · \(part.id+1)–\(part.pages.upperBound)").tag(part.id) }
                }.labelsHidden().onChange(of:chapter) { answer = nil; hits = [] }
                if let active {
                    Button("Open") { dismiss(); jump(book.id,active.id) }
                    Button("Read aloud",systemImage:"speaker.wave.2") { dismiss(); speak(active.pages) }
                }
            }
            HStack {
                TextField("Search or ask this chapter",text:$query).textFieldStyle(.roundedBorder)
                    .onSubmit { lookup(false) }
                Group {
                    Button("Search") { lookup(false) }
                    Button("Ask chapter") { lookup(true) }.buttonStyle(.borderedProminent)
                }.disabled(query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.disabled(active == nil)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) {
                    if let answer {
                        Text(answer.answer).textSelection(.enabled)
                        ForEach(answer.sources.indices,id:\.self) { i in
                            HStack { Text(answer.sources[i].quote).textSelection(.enabled); Spacer(); sourceButton(answer.sources[i]) }
                        }
                    }
                    ForEach(hits) { hit in
                        Button { dismiss(); jump(book.id,hit.page) } label: {
                            VStack(alignment:.leading) {
                                Text("Page \(hit.page+1)").font(.headline).foregroundStyle(.tint)
                                Text(verbatim:hit.excerpt)
                            }
                        }.buttonStyle(.plain)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }

    private func lookup(_ ask: Bool) {
        guard let active else { return }
        let q = query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        run(ask ? "Checking chapter evidence" : "Searching chapter") {
            answer = nil; hits = []
            _ = try await research.index(book,in:library)
            if ask {
                let model = await getModel()
                try Task.checkCancellation()
                guard !model.isEmpty else { throw LocalError("Select a connected local model in the reader first.") }
                let result = try await client.researchAnswer(model:model,question:q,scope:book.title+" · "+active.title,
                    engine:research,within:[book.id],pages:active.pages)
                try Task.checkCancellation()
                answer = result; save(result)
            } else {
                hits = await research.search(q,within:[book.id],pages:active.pages)
                status = "\(hits.count) matching pages"
            }
        }
    }

    private var compare: some View {
        Group {
            HStack {
                Picker("Revision",selection:$other) {
                    Text("Choose revision").tag(UUID?.none)
                    ForEach(pdfs.filter { $0.id != book.id }) { Text($0.title).tag(Optional($0.id)) }
                }.onChange(of:other) { changes = []; status = "" }
                Button("Compare") {
                    guard let target = books.first(where: { $0.id == other }) else { return }
                    run("Comparing text by page") {
                        changes = try await tools.revisions(book,other:target,library:library)
                        status = "\(changes.count) changed pages"
                    }
                }.disabled(other == nil).buttonStyle(.borderedProminent)
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:16) {
                    ForEach(changes) { row in
                        HStack {
                            Text("Page \(row.id+1)").font(.headline)
                            Text("+\(row.additions)").foregroundStyle(.green)
                            Text("−\(row.deletions)").foregroundStyle(.red)
                            Spacer()
                            if row.id < count { Button("Original") { dismiss(); jump(book.id,row.id) } }
                            if let other, row.id < (books.first { $0.id == other }?.pageCount ?? Int.max) {
                                Button("Revision") { dismiss(); jump(other,row.id) }
                            }
                        }
                        row.runs.reduce(Text("")) { result, run in
                            let text = Text(verbatim:run.text+" ")
                            return result + (run.change > 0 ? text.bold().foregroundColor(.green).underline() :
                                run.change < 0 ? text.strikethrough().foregroundColor(.red) : text)
                        }.textSelection(.enabled)
                        Divider()
                    }
                }
            }
        }
    }

    private var preparation: some View {
        Group {
            HStack {
                Text("Preparation queue").font(.headline)
                Spacer()
                Button("Select all") { selected = Set(pdfs.map(\.id)) }
                Button("Clear") { selected = [] }
            }
            List(pdfs) { item in
                Toggle(item.title,isOn:Binding(get:{ selected.contains(item.id) },set:{ state in
                    if state { selected.insert(item.id) } else { selected.remove(item.id) }
                })).lineLimit(1)
            }
            Toggle("Clean scans and rebuild searchable PDF",isOn:$recipe.restore)
            if recipe.restore {
                Toggle("Reduce shadows on text pages",isOn:$recipe.levelShadows)
                    .help("Even out uneven lighting. Leave off for photographs and shaded figures.")
                HStack {
                    Picker("Rotate",selection:$recipe.rotation) { rotations }.frame(width:146)
                    Text("Contrast")
                    Slider(value:$recipe.contrast,in:1...2,step:0.05)
                    Text(recipe.contrast,format:.number.precision(.fractionLength(2))).monospacedDigit()
                }
            }
            Toggle("Structured Markdown, CSV, citations and figures",isOn:$recipe.extract)
            Toggle("Reading EPUB (text only)",isOn:$recipe.epub)
            Toggle("Split at chapter boundaries",isOn:$recipe.split)
            Toggle("Copy without document metadata",isOn:$recipe.strip)
            HStack {
                Spacer()
                Button("Prepare \(selected.count) PDFs") {
                    guard let dir = folder() else { return }
                    let queue = pdfs.filter { selected.contains($0.id) }
                    run("Preparing") {
                        var failed: [String] = []
                        for (i,item) in queue.enumerated() {
                            try Task.checkCancellation()
                            status = "\(i+1) / \(queue.count) · \(item.title)"
                            do { _ = try await tools.prepare(item,library:library,recipe:recipe,output:dir) }
                            catch { try Task.checkCancellation(); failed.append(item.title+": "+error.localizedDescription) }
                        }
                        output = dir
                        status = "\(queue.count-failed.count) completed"
                        error = failed.joined(separator:"; ")
                    }
                }.buttonStyle(.borderedProminent).disabled(selected.isEmpty || !recipe.valid)
            }
        }
    }

    private var rotations: some View {
        ForEach([0,90,180,270],id:\.self) { Text("\($0)°").tag($0) }
    }
    private var organizer: some View {
        VStack(alignment:.leading,spacing:18) {
            Text("Export a new copy").font(.headline)
            TextField("Pages in order, e.g. 4, 1-3 (blank for all)",text:$ranges).textFieldStyle(.roundedBorder)
            Picker("Rotate",selection:$rotation) { rotations }.pickerStyle(.segmented)
            Picker("Append PDF",selection:$append) {
                Text("None").tag(UUID?.none)
                ForEach(pdfs.filter { $0.id != book.id }) { Text($0.title).tag(Optional($0.id)) }
            }
            Toggle("Remove document metadata",isOn:$strip)
            Button("Export PDF") {
                guard let dest = destination(book.title+"-copy.pdf",.pdf) else { return }
                run("Exporting PDF") {
                    let pages = try PaperTools.pages(ranges,count:count)
                    try await tools.rewrite(source:library.file(book),pages:pages,rotation:rotation,
                        append:pdfs.first { $0.id == append }.map(library.file),strip:strip,destination:dest)
                    output = dest
                }
            }.buttonStyle(.borderedProminent).disabled(count == 0)
            Divider()
            Text("Recover a damaged PDF").font(.headline)
            Button("Choose file to repair…") {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.pdf]
                guard panel.runModal() == .OK, let url = panel.url,
                      let dest = destination("Repaired.pdf",.pdf) else { return }
                run("Rebuilding PDF") {
                    try await tools.rewrite(source:url,strip:strip,destination:dest)
                    output = dest
                }
            }
        }
    }
}
