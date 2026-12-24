import SwiftUI
import PDFKit
import UniformTypeIdentifiers

@main
struct Ryzomatic: App {
    var body: some Scene {
        Window("Ryzomatic", id: "reader") {
            Reader().frame(minWidth: 970, minHeight: 590)
        }
        .defaultSize(width: 1320, height: 830)
    }
}

struct Pages: NSViewRepresentable {
    let view: PDFView
    func makeNSView(context: Context) -> PDFView {
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        return view
    }
    func updateNSView(_ nsView: PDFView, context: Context) {}
}

@MainActor
struct Reader: View {
    private let library = Library(root: URL.applicationSupportDirectory.appendingPathComponent("Ryzomatic"))
    @State private var bundled = Offline.available
    private var ollama: Ollama { Ollama(bundled: bundled) }
    @StateObject private var speech = Speech()
    @State private var research = Research()
    @State private var scans: [UUID:[Int:String]] = [:]
    @State private var progress = ""
    @State private var revision = 0
    @State private var graph = false
    @State private var exploring = false
    @State private var showOCR = false
    @State private var scanning = false
    @State private var pdf = PDFView()
    @State private var books: [Book] = []
    @State private var selected: UUID?
    @State private var ready = false
    @State private var query = ""
    @State private var passage = ""
    @State private var selection = ""
    @State private var page = 0
    @State private var count = 0
    @State private var problem: String?
    @State private var models: [String] = []
    @State private var status = "Checking Ollama..."
    @State private var connected = false
    @State private var starting = false
    @State private var process: Process?
    @State private var panel = 0
    @State private var question = ""
    @State private var task: Task<Void, Never>?
    @State private var removing = false
    @State private var chatError = ""
    @AppStorage("model") private var model = ""
    @AppStorage("voice") private var voice = Speech.defaultVoice
    @AppStorage("continuousNarration") private var continuous = true
    @AppStorage("cleanLayout") private var cleanLayout = true
    @AppStorage("skipCitations") private var skipCitations = false
    @AppStorage("skipReferences") private var skipReferences = false
    @AppStorage("pronunciations") private var pronunciationData = Data()
    @State private var listeningLine: Sentence?
    @State private var editingWords = false
    @AppStorage("accessibleReading") private var accessible = false
    @State private var exportOptions = false
    @State private var exportTask: Task<Void, Never>?
    @State private var exportStatus = ""
    @State private var exported: URL?
    private var words: [String:String] {
        (try? JSONDecoder().decode([String:String].self, from: pronunciationData)) ?? [:]
    }
    @AppStorage("rate") private var rate = 1.0
    @AppStorage("lastBook") private var lastBook = ""
    private var index: Int? { books.firstIndex { $0.id == selected } }
    private var recognized: String? { selected.flatMap { scans[$0]?[page] } }
    private var source: String { selection.isEmpty ? (recognized ?? passage) : selection }
    private var scope: String { selection.isEmpty ? "Page \(page + 1)" : "Selection" }
    private var tint: Color { Color(red: 0.12, green: 0.49, blue: 0.41) }

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 185, ideal: 225, max: 320)
        } detail: {
            HSplitView {
                reader.frame(minWidth: 410)
                inspector.frame(minWidth: 285, idealWidth: 335, maxWidth: 520)
            }
        }
        .tint(tint)
        .navigationTitle(index.map { books[$0].title } ?? "Ryzomatic")
        .task {
            do {
                books = try library.load()
                if voice.hasPrefix("kokoro:") && !Speech.kokoro { voice = Speech.defaultVoice }
                ready = true
                selected = books.first(where: { $0.id.uuidString == lastBook })?.id ?? books.first?.id
            } catch { problem = "Library could not be opened: \(error.localizedDescription)" }
            if bundled { await start() } else { await refresh() }
        }
        .onChange(of: selected) { openBook() }
        .sheet(isPresented: $exportOptions) {
            if let i = index {
                ExportOptions(title: books[i].title, count: count, hasSelection: !selection.isEmpty,
                    voice: voice.hasPrefix("kokoro:") || voice == Speech.piperID ? voice : Speech.defaultVoice,
                    speed: rate, first: page + 1, last: count, start: exportBook)
            }
        }
        .sheet(isPresented: $editingWords) {
            DictionaryEditor(entries: words) { updated in
                do { pronunciationData = try JSONEncoder().encode(updated) }
                catch { problem = error.localizedDescription }
            }
        }
        .task(id: books.map(\.id)) { await indexLibrary() }
        .onChange(of: speech.failure) {
            if let error = speech.failure { problem = error; speech.failure = nil }
        }
        .sheet(isPresented: $exploring) {
            if let id = selected ?? books.first?.id {
                Explore(engine: research, books: books, progress: progress, revision: revision,
                        navigate: jump, graph: graph, focus: id)
            }
        }
        .sheet(isPresented: $showOCR) {
            VStack {
                HStack {
                    Text("Recognized text · Page \(page + 1)").bold()
                    Spacer()
                    Button("Done") { showOCR = false }.keyboardShortcut(.cancelAction)
                }
                ScrollView { Text(recognized ?? "").textSelection(.enabled).lineSpacing(4) }
            }.padding().frame(width: 560, height: 440)
        }
        .onReceive(NotificationCenter.default.publisher(for: .PDFViewPageChanged, object: pdf)) { _ in
            guard let doc = pdf.document, let current = pdf.currentPage, let i = index else { return }
            let n = doc.index(for: current)
            guard n < doc.pageCount else { return }
            page = n
            passage = current.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if books[i].page != n { books[i].page = n; save() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .PDFViewSelectionChanged, object: pdf)) { _ in
            selection = pdf.currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            exportTask?.cancel()
            speech.stop()
            if process?.isRunning == true { process?.terminate() }
        }
        .alert("Ryzomatic", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
        .confirmationDialog("Remove this local copy, bookmarks, notes and chat? The original file will not change.",
                            isPresented: $removing, titleVisibility: .visible) {
            Button("Remove from Library", role: .destructive) { remove() }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Ryzomatic", systemImage: "point.3.connected.trianglepath.dotted")
                .font(.title2.bold()).padding(.horizontal)
            Button(action: importBooks) {
                Label("Import document", systemImage: "plus").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large).padding(.horizontal)
                .keyboardShortcut("o").disabled(!ready)
            HStack {
                Button { graph = false; exploring = true } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }.keyboardShortcut("f", modifiers: [.command, .shift])
                Button { graph = true; exploring = true } label: {
                    Label("Graph", systemImage: "point.3.connected.trianglepath.dotted")
                }
            }.controlSize(.small).disabled(books.isEmpty).padding(.horizontal)
            if !progress.isEmpty { Text(progress).font(.caption).foregroundStyle(.secondary).padding(.horizontal) }
            TextField("Filter titles", text: $query).textFieldStyle(.roundedBorder).padding(.horizontal)
            List(selection: $selected) {
                Section("On this Mac") {
                    ForEach(books.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { book in
                        Label(book.title, systemImage: book.ext == "pdf" ? "doc.richtext" : "doc.text")
                            .lineLimit(2).help(book.name).tag(book.id)
                    }
                }
            }
            HStack {
                Text("\(books.count) documents").foregroundStyle(.secondary)
                Spacer()
                Button { removing = true } label: { Image(systemName: "trash") }
                    .disabled(index == nil).help("Remove local copy")
            }.padding()
        }.padding(.top, 12)
    }

    private var reader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { speech.stop(); pdf.goToPreviousPage(nil) } label: { Image(systemName: "chevron.left") }
                    .disabled(page == 0).accessibilityLabel("Previous page").keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                Text(count > 0 ? "\(page + 1) / \(count)" : "No document").monospacedDigit()
                Button { speech.stop(); pdf.goToNextPage(nil) } label: { Image(systemName: "chevron.right") }
                    .disabled(page + 1 >= count).accessibilityLabel("Next page").keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                Spacer()
                Toggle(isOn: $accessible) { Image(systemName: "textformat.size") }
                    .toggleStyle(.button).keyboardShortcut("r", modifiers: [.command, .shift])
                    .help("Accessible reading view").accessibilityLabel("Accessible reading view")
                    .onChange(of: accessible) { pdf.clearSelection() }
                if Speech.installed {
                    Button { exportOptions = true } label: { Image(systemName: "square.and.arrow.up") }
                        .help("Export audiobook").accessibilityLabel("Export audiobook")
                        .keyboardShortcut("e", modifiers: [.command, .shift]).disabled(count == 0 || exportTask != nil)
                }
                Button(action: bookmark) { Image(systemName: "bookmark") }
                    .keyboardShortcut("d").disabled(count == 0 || (speech.active && listeningLine == nil))
                    .help("Save listening bookmark").accessibilityLabel("Save listening bookmark")
                Button { scanPage() } label: {
                    Image(systemName: recognized == nil ? "text.viewfinder" : "doc.text.viewfinder")
                }.disabled(scanning || count == 0).help(recognized == nil ? "Recognize page offline" : "Show recognized text")
                    .accessibilityLabel(recognized == nil ? "Recognize page offline" : "Show recognized text")
                if scanning { ProgressView().controlSize(.small) }
                if !accessible {
                    Button { pdf.zoomOut(nil) } label: { Image(systemName: "minus.magnifyingglass") }.help("Zoom out").accessibilityLabel("Zoom out")
                    Button { pdf.autoScales = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Fit").accessibilityLabel("Fit page")
                    Button { pdf.zoomIn(nil) } label: { Image(systemName: "plus.magnifyingglass") }.help("Zoom in").accessibilityLabel("Zoom in")
                }
            }.buttonStyle(.borderless).padding(14)
            Divider()
            Pages(view: pdf).accessibilityHidden(accessible).overlay {
                if count == 0 {
                    ContentUnavailableView("Open a document", systemImage: "books.vertical",
                        description: Text("PDF, plain text or Markdown"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
                } else if accessible {
                    let n = listeningLine?.page ?? page
                    let raw = selected.flatMap { scans[$0]?[n] } ?? pdf.document?.page(at: n)?.string ?? ""
                    AccessiblePage(text: raw, page: n, active: listeningLine).id(n)
                }
            }
            if let caption = speech.caption, !accessible {
                Text(caption).textSelection(.enabled).padding(8).frame(maxWidth: .infinity)
                    .background(Color.yellow.opacity(0.2))
            }
            if exportTask != nil || exported != nil {
                HStack {
                    if exportTask != nil { ProgressView().controlSize(.small) }
                    Text(exportStatus).lineLimit(1)
                    Spacer()
                    if let exported {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([exported]) }
                    }
                    Button {
                        exportTask?.cancel()
                        exported = nil
                    } label: { Image(systemName: "xmark.circle") }
                    .accessibilityLabel(exportTask == nil ? "Dismiss export" : "Cancel export")
                    .help(exportTask == nil ? "Dismiss export" : "Cancel export")
                }.padding(8)
            }
            Divider()
            HStack(spacing: 6) {
                Button {
                    if speech.active { speech.toggle() }
                    else { narrate() }
                } label: {
                    if speech.preparing && !speech.paused { ProgressView().controlSize(.small).frame(width: 14) }
                    else { Image(systemName: speech.active && !speech.paused ? "pause.fill" : "play.fill").frame(width: 14) }
                }.disabled(!speech.active && count == 0).help(speech.active ? (speech.paused ? "Resume" : "Pause") : "Read aloud")
                .keyboardShortcut("p", modifiers: [.command, .option])
                .accessibilityLabel(speech.active ? (speech.paused ? "Resume" : "Pause") : "Read aloud")
                Button { speech.stop() } label: { Image(systemName: "stop.fill") }.disabled(!speech.active).help("Stop")
                    .keyboardShortcut(".", modifiers: .command).accessibilityLabel("Stop narration")
                Toggle(isOn: $continuous) { Image(systemName: "infinity") }
                    .toggleStyle(.button).disabled(speech.active || !selection.isEmpty)
                    .help(continuous ? "Continuous reading on" : "Read this page only")
                    .accessibilityLabel("Continuous reading")
                Picker("Voice", selection: $voice) {
                    NeuralChoices()
                    Text("System voice").tag("")
                    ForEach(speech.voices, id: \.identifier) { v in Text("\(v.name) · \(v.language)").tag(v.identifier) }
                }.labelsHidden().frame(minWidth: 96, maxWidth: .infinity).disabled(speech.active)
                Picker("Speed", selection: $rate) {
                    ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { speed in Text("\(speed.formatted())x").tag(speed) }
                }.labelsHidden().frame(width: 75).disabled(speech.active)
            }.padding(12)
        }
    }

    private func exportBook(_ url: URL, _ narrator: String, _ speed: Double, _ pages: Range<Int>?) {
        guard let doc = pdf.document, let i = index, exportTask == nil else { return }
        let chosen = pages == nil ? pdf.currentSelection : nil
        guard pages != nil || chosen != nil else { problem = "Select text before exporting."; return }
        let book = books[i]
        let reader = makeReader(doc, book: book, start: pages?.lowerBound ?? page, selection: chosen,
                                continuous: true, offset: 0, end: pages?.upperBound)
        let dictionary = Pronunciations(words)
        exported = nil
        exportStatus = "Preparing audiobook..."
        exportTask = Task {
            defer { exportTask = nil }
            do {
                try await Audiobook.export(reader, to: url, voice: narrator, rate: speed, dictionary: dictionary) { n in
                    exportStatus = "Exporting · Page \(n + 1) of \(pages?.upperBound ?? doc.pageCount)"
                }
                exported = url
                exportStatus = "Audiobook saved"
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    private func bookmark() {
        guard let i = index else { return }
        let n = listeningLine?.page ?? page
        let offset = listeningLine?.range.location ?? 0
        let title = listeningLine.map { String($0.text.prefix(90)) } ?? "Page \(n + 1)"
        var marks = books[i].bookmarks ?? []
        if !marks.contains(where: { $0.page == n && $0.offset == offset }) {
            marks.insert(ListeningMark(page: n, offset: offset, title: title), at: 0)
            books[i].bookmarks = marks
            save()
        }
        panel = 2
    }
    private func narrate(from mark: ListeningMark? = nil) {
        guard let document = pdf.document, let i = index else { return }
        let book = books[i]
        if let mark, let target = document.page(at: mark.page) {
            pdf.clearSelection()
            pdf.go(to: target)
        }
        let reader = makeReader(document, book: book, start: mark?.page ?? page,
            selection: mark != nil || selection.isEmpty ? nil : pdf.currentSelection,
            continuous: continuous, offset: mark?.offset ?? 0)
        speech.stream(voice: voice, rate: rate, dictionary: Pronunciations(words), next: { try await reader.next() },
                      highlight: { listeningLine = $0; reader.highlight($0, in: pdf) },
                      clear: { listeningLine = nil; pdf.highlightedSelections = [] })
    }
    private func makeReader(_ document: PDFDocument, book: Book, start: Int, selection: PDFSelection?,
                            continuous: Bool, offset: Int, end: Int? = nil) -> Narration {
        let cleanup = AcademicCleanup(layout: cleanLayout, citations: skipCitations, references: skipReferences)
        return Narration(document: document, page: start, selection: selection, continuous: continuous,
            cleanup: cleanup, startOffset: offset, endPage: end, nearby: { scans[book.id]?[$0] }) { n in
                if let cached = scans[book.id] { return cached[n] }
                if document.page(at: n)?.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
                    return nil
                }
                return try await research.index(book, in: library)[n]
            }
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Workspace", selection: $panel) {
                Text("Local chat").tag(0)
                Text("Notes").tag(1)
                Text("Listening").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            if panel == 2 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Academic cleanup").font(.headline)
                    Toggle("Repair split words and skip running headers, footers and page numbers", isOn: $cleanLayout)
                    Toggle("Skip inline citations", isOn: $skipCitations)
                    Toggle("Stop at references", isOn: $skipReferences)
                    Button { editingWords = true } label: {
                        Label("Pronunciations (\(words.count))", systemImage: "character.book.closed")
                    }
                }.disabled(speech.active)
                Divider()
                HStack {
                    Text("Listening bookmarks").font(.headline)
                    Spacer()
                    Button(action: bookmark) { Image(systemName: "bookmark.fill") }
                        .disabled(count == 0 || (speech.active && listeningLine == nil)).help("Save listening bookmark")
                }
                if let i = index {
                    BookmarkList(marks: books[i].bookmarks ?? [], play: { narrate(from: $0) }) { updated in
                        guard let current = index else { return }
                        books[current].bookmarks = updated
                        save()
                    }.id(books[i].id)
                } else { Spacer() }
            } else if panel == 1 {
                if index != nil {
                    TextEditor(text: Binding(get: { index.map { books[$0].notes } ?? "" }, set: { value in
                        if let i = index { books[i].notes = value; save() }
                    })).font(.body).id(selected)
                    Button("Insert selection") {
                        if let i = index { books[i].notes += "\n\n\(selection)\n"; save() }
                    }.disabled(selection.isEmpty)
                } else { Text("Select a document for notes.").foregroundStyle(.secondary); Spacer() }
            } else {
                if Offline.available {
                    Picker("Server", selection: $bundled) {
                        Text("Built-in · Built with Llama").tag(true)
                        Text("External Ollama").tag(false)
                    }.disabled(starting || task != nil)
                    .onChange(of: bundled) {
                        models = []
                        connected = false
                        Task { if bundled { await start() } else { await refresh() } }
                    }
                }
                HStack {
                    Image(systemName: "cpu").foregroundStyle(tint)
                    if models.isEmpty { Text(status).font(.callout) }
                    else {
                        Picker("Model", selection: $model) {
                            ForEach(models, id: \.self) { Text($0).tag($0) }
                        }.labelsHidden().disabled(task != nil)
                    }
                    Spacer()
                    Button { Task { await refresh() } } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(starting || task != nil).help("Refresh Ollama models")
                }
                if !connected && !starting {
                    Button("Start Ollama") { Task { await start() } }.disabled(starting)
                }
                Divider()
                conversation
                if !chatError.isEmpty { Text(chatError).foregroundStyle(.red).font(.caption) }
                if count > 0 {
                    Text(source.isEmpty ? "No selectable text on this page" : "\(scope) · \(min(source.count, 6000)) characters")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack(alignment: .bottom) {
                    TextField("Ask about this passage", text: $question, axis: .vertical)
                        .lineLimit(1...6).textFieldStyle(.roundedBorder).onSubmit(ask)
                    if task != nil {
                        Button { cancel() } label: { Image(systemName: "stop.circle") }.help("Cancel response")
                    } else {
                        Button(action: ask) { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                            .buttonStyle(.plain).foregroundStyle(tint).disabled(!canAsk).help("Send")
                    }
                }
            }
        }.padding(16)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if let i = index {
                        let messages = books[i].messages
                        ForEach(messages.indices, id: \.self) { n in
                            let message = messages[n]
                            VStack(alignment: .leading, spacing: 5) {
                                Text(message.role == "user" ? "You" : "Ryzomatic").bold().foregroundStyle(tint)
                                Text(message.content).textSelection(.enabled).lineSpacing(3)
                                if message.role == "assistant" {
                                    Button { speech.read(message.content, voice: voice, rate: rate, dictionary: Pronunciations(words)) } label: {
                                        Image(systemName: "speaker.wave.2")
                                    }.buttonStyle(.borderless).help("Read answer aloud")
                                }
                            }
                        }
                    }
                    if task != nil { ProgressView().controlSize(.small) }
                    Color.clear.frame(height: 1).id("end")
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.id(selected).onChange(of: index.map { books[$0].messages.count }) {
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }

    private func indexLibrary() async {
        var failed = 0
        for (offset, book) in books.enumerated() where scans[book.id] == nil {
            guard !Task.isCancelled else { return }
            progress = "Indexing \(offset + 1) of \(books.count)"
            do {
                let result = try await research.index(book, in: library)
                guard !Task.isCancelled, books.contains(where: { $0.id == book.id }) else { return }
                scans[book.id] = result
                revision += 1
            } catch {
                if Task.isCancelled { return }
                failed += 1
                problem = "\(book.name): \(error.localizedDescription)"
            }
        }
        progress = failed == 0 ? "" : "\(failed) not indexed"
    }
    private func scanPage() {
        guard let i = index else { return }
        if recognized != nil { showOCR = true; return }
        let book = books[i], n = page
        scanning = true
        Task {
            defer { scanning = false }
            do {
                let result = try await research.index(book, in: library, rescan: n)
                guard books.contains(where: { $0.id == book.id }) else { return }
                scans[book.id] = result
                revision += 1
                if selected == book.id && page == n { showOCR = true }
            } catch { problem = error.localizedDescription }
        }
    }
    private func jump(_ id: UUID, _ n: Int) {
        guard let i = books.firstIndex(where: { $0.id == id }) else { return }
        query = ""
        books[i].page = n
        save()
        if selected == id { openBook() } else { selected = id }
    }
    private func save() {
        guard ready else { return }
        do { try library.save(books) } catch { problem = error.localizedDescription }
    }
    private func importBooks() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText]
        picker.allowsMultipleSelection = true
        guard picker.runModal() == .OK else { return }
        for url in picker.urls {
            let book = Book(name: url.lastPathComponent, ext: url.pathExtension.lowercased())
            do {
                try FileManager.default.copyItem(at: url, to: library.file(book))
                _ = try library.read(book)
                try library.save([book] + books)
                books.insert(book, at: 0)
                query = ""
                selected = book.id
            } catch {
                try? FileManager.default.removeItem(at: library.file(book))
                problem = "\(book.name): \(error.localizedDescription)"
            }
        }
    }
    private func remove() {
        guard exportTask == nil else { problem = "Finish or cancel audiobook export first."; return }
        guard let i = index else { return }
        do {
            let book = books[i]
            let rest = books.filter { $0.id != book.id }
            try library.save(rest)
            books = rest
            scans[book.id] = nil
            Task {
                do { try await research.remove(book.id, in: library); revision += 1 }
                catch { problem = error.localizedDescription }
            }
            selected = rest.first?.id
            try FileManager.default.removeItem(at: library.file(book))
        } catch { problem = error.localizedDescription }
    }
    private func openBook() {
        cancel()
        speech.stop()
        question = ""
        chatError = ""
        selection = ""
        passage = ""
        count = 0
        page = 0
        pdf.document = nil
        guard let i = index else { return }
        let book = books[i]
        lastBook = book.id.uuidString
        do {
            let doc = try library.read(book)
            let target = max(0, min(book.page, doc.pageCount - 1))
            pdf.document = doc
            count = doc.pageCount
            if let p = doc.page(at: target) {
                pdf.go(to: p)
                page = target
                passage = p.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
        } catch { problem = error.localizedDescription }
    }
    private func refresh() async {
        do {
            let local = bundled
            let names = try await ollama.models()
            guard local == bundled else { return }
            if local && (process?.isRunning != true || !names.contains("llama3.2:1b")) {
                throw LocalError("Bundled model not ready")
            }
            models = names
            connected = true
            status = "No local models. Run ollama pull llama3.2:1b in Terminal."
            if !models.contains(model) { model = models.first ?? "" }
        } catch {
            models = []
            connected = false
            status = "Ollama offline"
        }
    }
    private func start() async {
        starting = true
        defer { starting = false }
        if bundled {
            status = "Starting local model..."
            do {
                if process?.isRunning != true { process = try await Offline.launch() }
                for _ in 0..<40 {
                    try await Task.sleep(for: .milliseconds(300))
                    guard process?.isRunning == true else { break }
                    await refresh()
                    if connected { return }
                }
                problem = "The bundled Ollama server could not load Llama 3.2. Retry Start Ollama."
            } catch { problem = error.localizedDescription }
            return
        }
        let paths = ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama", "/Applications/Ollama.app/Contents/Resources/ollama"]
        guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            problem = "Install Ollama or start ollama serve in Terminal."
            return
        }
        let server = Process()
        server.executableURL = URL(fileURLWithPath: path)
        server.arguments = ["serve"]
        server.environment = ProcessInfo.processInfo.environment.merging(["OLLAMA_HOST":"127.0.0.1:11434", "OLLAMA_NO_CLOUD":"1"]) { _, value in value }
        do {
            if Offline.available {
                problem = "Start your external Ollama server, then refresh the model list."
                return
            }
            if process?.isRunning != true { try server.run(); process = server }
            for _ in 0..<12 {
                try await Task.sleep(for: .milliseconds(500))
                await refresh()
                if connected { return }
            }
            problem = "Ollama did not start. Check ollama serve in Terminal."
        } catch { problem = error.localizedDescription }
    }
    private var canAsk: Bool {
        task == nil && index != nil && models.contains(model) && !source.isEmpty &&
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private func cancel() {
        task?.cancel()
        task = nil
    }
    private func ask() {
        guard canAsk, let i = index else { return }
        if bundled && process?.isRunning != true { connected = false; models = []; return }
        let book = books[i]
        let prompt = question
        let context = "\(scope):\n\(source)"
        chatError = ""
        task = Task {
            do {
                let answer = try await ollama.ask(model: model, history: book.messages, source: context, question: prompt)
                guard !Task.isCancelled, selected == book.id, let current = index else { return }
                books[current].messages += [Turn(role: "user", content: prompt), Turn(role: "assistant", content: answer)]
                if question == prompt { question = "" }
                save()
            } catch {
                guard !Task.isCancelled else { return }
                chatError = error.localizedDescription
            }
            task = nil
        }
    }
}
