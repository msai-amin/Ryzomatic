import AVFoundation
import PDFKit
import SwiftUI

@MainActor
final class ReaderModel: ObservableObject {
    enum Phase { case opening, ready, failed }
    enum Panel: String, CaseIterable { case marks = "Highlights", notes = "Notes", search = "Search" }

    let library = Maintenance.active
    let pdf = PDFView()
    let ink: InkController
    let speech = Speech()

    @Published private(set) var phase = Phase.opening
    @Published private(set) var books: [Book] = []
    @Published var desk = Workspace() { didSet { if phase == .ready && desk != oldValue { saveDesk() } } }
    @Published var selected: UUID? { didSet { if selected != oldValue { open() } } }
    @Published private(set) var page = 0
    @Published private(set) var count = 0
    @Published private(set) var hasSelection = false
    @Published private(set) var indexing = ""
    @Published private(set) var importing = false
    @Published private(set) var exporting = false
    @Published var problem: String?
    @Published var panel = Panel.marks
    @Published var showPanel = false
    @Published var exported: URL?

    private let research = Research()
    private var scans: [UUID:[Int:String]] = [:]
    private var overlays: [PDFAnnotation] = []
    private var starting: Task<Void, Never>?
    private var saving: Task<Void, Never>?
    private var indexer: Task<Void, Never>?
    private var links: Set<AnyCancellable> = []

    init() {
        pdf.displayMode = .singlePageContinuous
        pdf.displaysPageBreaks = true
        pdf.autoScales = true
        ink = InkController(pdf)
        ink.report = { [weak self] in self?.problem = $0 }
        let center = NotificationCenter.default
        center.publisher(for: .PDFViewPageChanged, object: pdf).receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.pageChanged() }.store(in: &links)
        center.publisher(for: .PDFViewSelectionChanged, object: pdf).receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                hasSelection = pdf.currentSelection?.string?.isEmpty == false
            }.store(in: &links)
        speech.$failure.compactMap { $0 }.receive(on: RunLoop.main)
            .sink { [weak self] in self?.problem = $0; self?.speech.failure = nil }.store(in: &links)
    }

    var index: Int? { books.firstIndex { $0.id == selected } }
    var book: Book? { index.map { books[$0] } }

    // MARK: Library

    /// Opening a file can launch the app, so two callers may wait for the same first load.
    func start() async {
        if starting == nil { starting = Task { await load() } }
        await starting?.value
    }
    private func load() async {
        do {
            let (stored, workspace) = try await Task.detached(priority: .userInitiated) { [library] in
                try FileManager.default.createDirectory(at: library.root, withIntermediateDirectories: true)
                try QuitJournal.recover(library)
                return try (library.load(), Workspace.load(library))
            }.value
            books = stored
            desk = workspace
            phase = .ready
            let last = UserDefaults.standard.string(forKey: "lastBook")
            selected = books.first { $0.id.uuidString == last }?.id
            reindex()
        } catch {
            // Nothing is written after a failed load, so the stored library is left as it was.
            phase = .failed
            problem = "Library could not be opened: " + error.localizedDescription
        }
    }

    func add(_ urls: [URL]) async {
        guard phase == .ready, !importing else { return }
        importing = true
        defer { importing = false; reindex() }
        for url in urls {
            do {
                let (book, isNew) = try await Task.detached(priority: .userInitiated) { [library, books] in
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    if let same = books.first(where: { FileManager.default.contentsEqual(atPath: url.path, andPath: library.file($0).path) }) {
                        return (same, false)
                    }
                    var book = Book(name: url.lastPathComponent, ext: url.pathExtension.lowercased())
                    do {
                        try FileManager.default.copyItem(at: url, to: library.file(book))
                        book.pageCount = try library.read(book).pageCount
                    } catch {
                        try? FileManager.default.removeItem(at: library.file(book))
                        throw error
                    }
                    return (book, true)
                }.value
                if isNew {
                    books.insert(book, at: 0)
                    save()
                }
                selected = book.id
            } catch { problem = "\(url.lastPathComponent): \(error.localizedDescription)" }
        }
    }
    func addSample() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Welcome to Ryzomatic.txt")
        do {
            try Self.sample.write(to: url, atomically: true, encoding: .utf8)
            await add([url])
        } catch { problem = error.localizedDescription }
    }
    func remove(_ id: UUID) {
        guard let book = books.first(where: { $0.id == id }) else { return }
        if selected == id { selected = nil }
        books.removeAll { $0.id == id }
        save()
        desk.forget(id)
        scans[id] = nil
        do {
            try FileManager.default.removeItem(at: library.file(book))
            try InkStore(library: library).remove(id)
        } catch { problem = error.localizedDescription }
        Task {
            do { try await research.remove(id, in: library) } catch { problem = error.localizedDescription }
        }
    }
    func save() {
        saving?.cancel()
        saving = nil
        guard phase == .ready else { return }
        do { try library.save(books) } catch { problem = "Library was not saved: " + error.localizedDescription }
    }
    private func saveDesk() {
        do { try desk.save(library) } catch { problem = "Library was not saved: " + error.localizedDescription }
    }
    private func saveSoon() {
        saving?.cancel()
        saving = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            self?.save()
        }
    }
    /// Called when the app leaves the screen, because iPadOS may end it without warning.
    func flush() {
        ink.flush()
        if saving != nil { save() }
    }

    // MARK: Reading

    private func open() {
        if saving != nil { save() }
        speech.stop()
        overlays = []
        hasSelection = false
        let book = book
        ink.open(book?.id, in: library)
        guard let book else { pdf.document = nil; count = 0; page = 0; return }
        do {
            let document = try library.read(book)
            count = document.pageCount
            page = min(book.page, max(0, document.pageCount - 1))
            let target = page
            pdf.document = document
            pdf.autoScales = true
            redrawMarks()
            go(target)
            UserDefaults.standard.set(book.id.uuidString, forKey: "lastBook")
        } catch {
            ink.open(nil, in: library)
            pdf.document = nil
            count = 0
            page = 0
            problem = "\(book.name): \(error.localizedDescription)"
        }
    }
    private func pageChanged() {
        guard let document = pdf.document, let current = pdf.currentPage, let i = index else { return }
        let n = document.index(for: current)
        guard n < document.pageCount else { return }
        page = n
        ink.focus()
        if books[i].page != n { books[i].page = n; saveSoon() }
    }
    func go(_ n: Int) {
        guard let target = pdf.document?.page(at: n) else { return }
        pdf.go(to: target)
    }
    func reveal(_ source: Evidence) {
        if selected != source.book { selected = source.book }
        guard let target = pdf.document?.page(at: source.page) else { return }
        pdf.go(to: target)
        guard !source.scanned, let range = source.locate(in: target.string ?? ""),
              let match = target.selection(for: range) else { return }
        ink.write(false)
        pdf.setCurrentSelection(match, animate: true)
        pdf.go(to: match.bounds(for: target), on: target)
    }
    func setNotes(_ text: String) {
        guard let i = index else { return }
        books[i].notes = text
        saveSoon()
    }

    // MARK: Highlights

    func highlight(_ color: Ink) {
        guard let i = index, let selection = pdf.currentSelection else { return }
        let marks = Highlight.capture(selection, book: books[i].id).map { Highlight(source: $0, ink: color) }
        books[i].highlights = marks + (books[i].highlights ?? [])
        pdf.clearSelection()
        save()
        redrawMarks()
    }
    func update(_ mark: Highlight) {
        guard let i = index, let n = books[i].highlights?.firstIndex(where: { $0.id == mark.id }) else { return }
        books[i].highlights?[n] = mark
        save()
        redrawMarks()
    }
    func removeMark(_ id: UUID) {
        guard let i = index else { return }
        books[i].highlights?.removeAll { $0.id == id }
        save()
        redrawMarks()
    }
    private func redrawMarks() {
        for mark in overlays { mark.page?.removeAnnotation(mark) }
        overlays = []
        guard let book, let document = pdf.document else { return }
        overlays = (book.highlights ?? []).flatMap { $0.draw(in: document) }
    }

    // MARK: Search, read aloud, export

    private func reindex() {
        indexer?.cancel()
        indexer = Task { [weak self] in
            guard let self else { return }
            for (n, book) in books.enumerated() where scans[book.id] == nil {
                while speech.active || ProcessInfo.processInfo.isLowPowerModeEnabled
                    || ProcessInfo.processInfo.thermalState == .critical {
                    indexing = "Indexing paused"
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                }
                indexing = "Indexing \(n + 1) of \(books.count)"
                do {
                    let result = try await research.index(book, in: library)
                    guard !Task.isCancelled else { return }
                    scans[book.id] = result
                } catch {
                    if Task.isCancelled { return }
                    problem = "\(book.name) could not be indexed: \(error.localizedDescription)"
                }
            }
            indexing = ""
        }
    }
    func search(_ text: String, everywhere: Bool) async -> [Hit] {
        let scope = everywhere ? nil : selected.map { Set([$0]) }
        return await research.search(text, within: scope)
    }

    func toggleSpeech() {
        if speech.active { speech.toggle(); return }
        guard let document = pdf.document, let book else { return }
        do {
            // Read aloud must be heard with the silent switch on and with the screen locked.
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { problem = error.localizedDescription; return }
        let cleanup = AcademicCleanup(layout: true, citations: false, references: false)
        let reader = Narration(document: document, page: page, selection: hasSelection ? pdf.currentSelection : nil,
                               continuous: true, cleanup: cleanup, nearby: { [weak self] in self?.scans[book.id]?[$0] }) { [weak self] n in
            self?.scans[book.id]?[n]
        }
        speech.stream(voice: "", rate: 1, next: { try await reader.next() },
                      highlight: { [weak self] line in
                          guard let self, selected == book.id else { return }
                          reader.highlight(line, in: pdf)
                      },
                      clear: { [weak self] in self?.pdf.highlightedSelections = nil })
    }

    func export() async {
        guard let book, !exporting else { return }
        exporting = true
        defer { exporting = false }
        flush()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = folder.appendingPathComponent(book.title + " annotated.pdf")
        do {
            try await Task.detached(priority: .userInitiated) { [library] in
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try InkExport.write(book, library: library, to: url)
            }.value
            exported = url
        } catch { problem = "Export failed: " + error.localizedDescription }
    }

    static let sample = """
    Welcome to Ryzomatic

    This page is a safe place to try your Apple Pencil.

    Tap the pencil button at the top of the screen, then write anywhere on this page. \
    Choose a pen, highlighter, eraser or ruler from the tool bar that appears. Your finger \
    still scrolls and zooms while you write.

    If you do not have a Pencil with you, turn on Draw with finger next to the pencil button.

    Tap the pencil button again to go back to reading. Then press and hold on a word to \
    select text, and tap the highlighter button to keep it.

    Your handwriting is saved on this iPad as you write. Share makes a PDF copy that \
    includes your handwriting and highlights. The original file is never changed.
    """
}
