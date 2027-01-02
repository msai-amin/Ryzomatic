import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import AVFoundation

final class ReaderDelegate: NSObject, NSApplicationDelegate {
    static let started = ProcessInfo.processInfo.systemUptime
    override init() {
        super.init()
        _ = Self.started
    }
    private var terminationSignal: DispatchSourceSignal?
    enum Phase { case launching, ready, cancelling, persisting, stopping, stopped }
    private(set) var phase = Phase.launching
    func persisting() { phase = .persisting }
    private var saveFailed = false
    private var pendingReply = false
    weak var readerWindow: NSWindow?

    // Keep a single Close item. Closing the reader must request quit
    // while SwiftUI still owns the workspace, so a failed save can cancel it.
    @MainActor func installCloseRoute() {
        guard let readerWindow else { return }
        let button = readerWindow.standardWindowButton(.closeButton)
        button?.target = self
        button?.action = #selector(closeFrontWindow(_:))
        let menus = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
        guard menus.count > 1 else { return }
        let file = menus[1]
        let existing = file.items.first { $0.keyEquivalent == "w" && $0.keyEquivalentModifierMask == .command }
        let action = #selector(closeFrontWindow(_:))
        let item = existing ?? NSMenuItem(title: "Close Window", action: action, keyEquivalent: "w")
        item.target = self
        item.action = action
        if existing == nil {
            file.insertItem(item, at: 0)
        }
    }

    func applicationDidUpdate(_ notification: Notification) {
        if readerWindow?.isVisible == true, let menu = NSApp.mainMenu, menu.items.count > 1,
           let file = menu.items[1].submenu,
           !file.items.contains(where: { $0.action == #selector(closeFrontWindow(_:)) }) {
            installCloseRoute()
        }
    }

    @MainActor @objc private func closeFrontWindow(_ sender: Any?) {
        guard let window = (sender as? NSButton)?.window ?? NSApp.keyWindow ?? readerWindow ?? NSApp.mainWindow else { return }
        if window.sheetParent != nil { window.performClose(nil); return }
        if let sheet = window.attachedSheet { sheet.performClose(nil); return }
        guard window === readerWindow else { window.performClose(nil); return }
        guard phase == .ready || phase == .launching else { return }
        NSApp.terminate(nil)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        installCloseRoute()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SIGTERM can arrive with an active sheet. Run cleanup on the main
        // queue, without depending on a second interactive quit request.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            guard self.phase != .stopping else { return }
            self.prepareExit()
            if self.saveFailed { OwnedWorkers.shared.shutdown() }
            exit(self.saveFailed ? EXIT_FAILURE : EXIT_SUCCESS)
        }
        source.resume()
        terminationSignal = source
        phase = .ready
        installCloseRoute()
#if NATIVE_QUIT_TEST
        NativeQuitProbe.schedule()
#endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if pendingReply { return .terminateLater }
        if phase == .persisting || phase == .cancelling { return .terminateCancel }
        prepareExit(asyncShutdown: true)
        if saveFailed { return .terminateCancel }
        return phase == .stopping ? .terminateLater : .terminateNow
    }

    private func prepareExit(asyncShutdown: Bool = false) {
        guard phase == .ready || phase == .launching else { return }
        phase = .cancelling
        saveFailed = false
        NotificationCenter.default.post(name: .prepareReaderExit, object: self)
        if saveFailed { phase = .ready; return }
        phase = .stopping
        if asyncShutdown && OwnedWorkers.shared.hasRunningChildren {
            pendingReply = true
            DispatchQueue.global(qos:.userInitiated).async {
                OwnedWorkers.shared.shutdown()
                RunLoop.main.perform(inModes:[.common,.modalPanel]) {
                    MainActor.assumeIsolated {
                        guard self.pendingReply else { return }
                        self.pendingReply = false
                        self.phase = .stopped
                        NSApp.reply(toApplicationShouldTerminate: true)
                    }
                }
            }
            return
        }
        OwnedWorkers.shared.shutdown()
        phase = .stopped
    }

    func failedToSave() {
        saveFailed = true
    }
}

private extension Notification.Name {
    static let prepareReaderExit = Notification.Name("Ryzomatic.prepareReaderExit")
}

#if !LAYOUT_CHECK
@main
#endif
struct Ryzomatic: App {
    @NSApplicationDelegateAdaptor(ReaderDelegate.self) private var delegate
    var body: some Scene {
        Window("Ryzomatic", id: "reader") {
            Reader().frame(minWidth: 1020, minHeight: 640)
                .background(ReaderWindowAnchor(delegate:delegate))
        }
        .defaultSize(width: 1320, height: 830)
        .commands {
            SidebarCommands()
            WorkspaceCommands()
        }
    }
}

private struct WorkspaceActions {
    let hasBooks: Bool
    let hasPage: Bool
    let run: (DeskCommand) -> Void
}
private struct WorkspaceKey: FocusedValueKey {
    typealias Value = WorkspaceActions
}
private extension FocusedValues {
    var workspaceActions: WorkspaceActions? {
        get { self[WorkspaceKey.self] }
        set { self[WorkspaceKey.self] = newValue }
    }
}
private struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspaceActions) private var actions
    private func item(_ command:DeskCommand) -> some View {
        let page = [.visualize,.notes,.marks,.listening,.reading,.ask].contains(command)
        let library = [.search,.graph].contains(command)
        return Button(command.name,systemImage:command.icon) { actions?.run(command) }
            .disabled(actions == nil || (page && actions?.hasPage != true) || (library && actions?.hasBooks != true))
    }
    var body: some Commands {
        CommandGroup(after:.newItem) {
            item(.add).keyboardShortcut("o")
            item(.writer).keyboardShortcut("w",modifiers:[.command,.option])
        }
        CommandMenu("Document") {
            item(.paper).keyboardShortcut("p",modifiers:[.command,.shift,.option])
            item(.visualize).keyboardShortcut("v",modifiers:[.command,.option])
            Divider()
            item(.ask)
            item(.notes)
            item(.marks)
            Divider()
            item(.listening)
            item(.reading).keyboardShortcut("r",modifiers:[.command,.shift])
        }
        CommandMenu("Research") {
            item(.search).keyboardShortcut("f",modifiers:[.command,.shift])
            item(.graph)
            Divider()
            item(.projects).keyboardShortcut("p",modifiers:[.command,.shift])
            item(.lab).keyboardShortcut("j",modifiers:[.command,.shift])
            item(.reviews).keyboardShortcut("l",modifiers:[.command,.shift])
            item(.references).keyboardShortcut("b",modifiers:[.command,.shift])
            Divider()
            item(.models).keyboardShortcut("m",modifiers:[.command,.shift])
        }
    }
}

private struct ReaderWindowAnchor: NSViewRepresentable {
    class Anchor: NSView {
        weak var owner: ReaderDelegate?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                owner?.readerWindow = window
                owner?.installCloseRoute()
            }
        }
    }
    let delegate: ReaderDelegate
    func makeNSView(context: Context) -> Anchor {
        let anchor=Anchor()
        anchor.owner=delegate
        return anchor
    }
    func updateNSView(_ nsView: Anchor,context:Context) {}
}

private struct VoiceChoice: Sendable {
    let identifier, name, language: String
}

struct Pages: NSViewRepresentable {
    let view: PDFView
    var customize:PageMenuController.Customize? = nil
    func makeCoordinator() -> PageMenuController { PageMenuController() }
    func makeNSView(context: Context) -> PDFView {
        context.coordinator.install(on:view)
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        return view
    }
    func updateNSView(_ nsView: PDFView, context: Context) { context.coordinator.customize=customize }
    static func dismantleNSView(_ view: PDFView, coordinator:PageMenuController) {
        coordinator.remove()
        coordinator.customize=nil
    }
}

@MainActor
struct Reader: View {
    @State private var library = Maintenance.active
    @State private var lease: LibraryLease?
    @State private var stopping = false
    @State private var ocrTask: Task<Void, Never>?
    @State private var care = false
    @State private var setup = false
    @AppStorage("onboard091") private var onboard = false
    @AppStorage("strictAcademic") private var strict = false
    @AppStorage("strictAcademic30") private var strict30 = false
    @AppStorage("strictAcademic29") private var strict29 = false
    @AppStorage("strictAcademic28") private var strict28 = false
    @AppStorage("strictAcademic27") private var strict27 = false
    @AppStorage("dailyCopies") private var daily = true
    @AppStorage("lowImpact") private var lowImpact = true
    @AppStorage("sidebarVisible") private var sidebar = true
    @AppStorage("inspectorWidth") private var inspectorWidth = 344.0
    @AppStorage("libraryWidth") private var libraryWidth = 238.0
    @AppStorage("interfaceSize") private var interfaceSize = 14.0
    @AppStorage("quietMotion") private var quietMotion = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("readingContrast") private var contrast = false
    @AppStorage("desktopAIProvider") private var preference: AIProvider = .automatic
    @AppStorage("ownOllamaPort") private var ownPort = 11434
    @AppStorage("lmStudioPort") private var studioPort = 1234
    @AppStorage("lmStudioModel") private var studioModel = ""
    @State private var detected: AIProvider = .local
    @State private var rescan = 0
    @State private var appleIssue: String?
    private var provider: AIProvider {
        preference.resolved(appleReady:appleIssue == nil,bundled:Offline.available,detected:detected)
    }
    private var serverPort: Int { provider == .studio ? studioPort : ownPort }
    private var bundled: Bool { provider == .builtIn }
    private var modelBinding: Binding<String> { bundled ? $bundledModel : provider == .studio ? $studioModel : $ownModel }
    private var model: String { provider == .apple ? AppleGenerator().name : modelBinding.wrappedValue }
    private var activeModel: String? {
        if provider == .apple { return appleIssue == nil ? model : nil }
        return connected && models.contains(model) && (!bundled || process?.isRunning == true) ? model : nil
    }
    @AppStorage("modelProfiles") private var profiles = Data()
    @State private var managingModels = false
    private var ollama: Ollama {
        let configuration = ModelProfile.decode(profiles)[ModelProfile.key(model, bundled: bundled, studio:provider == .studio)]
        return Ollama(bundled:bundled,tuning:configuration,native:provider == .apple ? AppleGenerator() : nil,
                      researchAssets:Offline.available,localPort:serverPort,studio:provider == .studio)
    }
    @StateObject private var speech = Speech()
    @State private var systemChoices: [VoiceChoice] = []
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
    @State private var desk = Workspace()
    @State private var reliability = false
    @State private var filter = LibraryFilter.all
    @State private var chatScope = "library"
    @FocusState private var asking:Bool
    @State private var editingMark: Highlight?
    @State private var palette = false
    @State private var showingLab = false
    @State private var showingProjects = false
    @State private var openWriter = false
    @State private var showingStudio = false
    @State private var showingReferences = false
    @State private var additionalQuotes: [Evidence] = []
    @State private var overlays: [PDFAnnotation] = []
    @State private var pendingQuote: Evidence?
    #if P1_VERIFIED_VIEWER
    @State private var citationSession: ViewerCitation.Session?
    #endif
    @State private var ocrQuote: String?
    @State private var tabs: [UUID] = []
    @State private var columns = NavigationSplitViewVisibility.all
    @AppStorage("inspectorVisible") private var showPanel = true
    @State private var comparison: (book: Book, doc: PDFDocument)?
    @AppStorage("appearance") private var appearance = "System"
    @State private var selected: UUID?
    @State private var ready = false
    @State private var resumeSave: Task<Void,Never>?
    @State private var query = ""
    @State private var passage = ""
    @State private var selection = ""
    @State private var visualSource: VisualSource?
    @State private var paperDesk = false
    @State private var page = 0
    @State private var count = 0
    @State private var problem: String?
    @State private var models: [String] = []
    @State private var status = "Checking local models..."
    @State private var connected = false
    @State private var starting = false
    @State private var process: Process?
    @AppStorage("workspacePanel") private var panel = 0
    @State private var question = ""
    @State private var choosingComparison = false
    @State private var comparisonQuery = ""
    @State private var task: Task<Void, Never>?
    @State private var removing = false
    @State private var chatError = ""
    @AppStorage("model") private var bundledModel = ""
    @AppStorage("ownOllamaModel") private var ownModel = ""
    @AppStorage("voice") private var voice = ""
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
    @State private var exportQueue: [() -> Void] = []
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

    private func restoreLibrary() async {
        do {
            guard !ready else { return }
            let begin = ProcessInfo.processInfo.systemUptime
            let restored = try await Task.detached(priority: .userInitiated) { [library] in
                let lease = LibraryLease()
                try lease.claim(library.root)
                try QuitJournal.recover(library)
                return try (library.load(), Workspace.load(library), lease)
            }.value
            try Task.checkCancellation()
            guard !stopping else { return }
            lease = restored.2
            NSLog("Library restored in %.3f seconds", ProcessInfo.processInfo.systemUptime - begin)
            books = restored.0
            desk = restored.1
            if voice.hasPrefix("kokoro:") && !Speech.kokoro { voice = "" }
            ready = true
#if NATIVE_QUIT_TEST
            NativeQuitProbe.ready = true
#endif
            NSLog("Reader ready %.3f seconds after launch", ProcessInfo.processInfo.systemUptime - ReaderDelegate.started)
            // Restore selection after the list has committed the new rows.
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, !stopping else { return }
            if selected == nil {
                selected = books.first(where: { $0.id.uuidString == lastBook })?.id ?? books.first?.id
            }
#if !NATIVE_QUIT_TEST
            setup = Offline.available && !onboard
#endif
            if let interrupted = try? ExportCheckpoint.load(library), let slot = books.firstIndex(where: { $0.id == interrupted.book }) {
                selected = interrupted.book
                books[slot].page = interrupted.page
                exported = nil
                problem = "Audiobook export interrupted on page \(interrupted.page+1). Open audiobook export to restart from this page. Check the destination before replacing it."
                try? ExportCheckpoint.clear(library)
            }
            if daily {
                Task {
                    do {
                        try await Task.detached(priority: .background) { [library, books, desk] in
                            try Maintenance.daily(library, books: books, desk: desk)
                        }.value
                    } catch { problem = "Automatic backup: " + error.localizedDescription }
                }
            }
        } catch { problem = "Library could not be opened: \(error.localizedDescription)"; return }
        appleIssue = AppleGenerator().unavailable
    }

    private var workspace: some View {
        NavigationSplitView(columnVisibility: $columns) {
            LibraryPane(books: books, selected: $selected, desk: $desk, filter: $filter, query: $query,
                        progress: progress, ready: ready, tools: runCommand, add: importBooks,
                        explore: { graph = $0; exploring = true }, compare: compare, remove: { removing = true })
                .disabled(setup)
                .navigationSplitViewColumnWidth(min: 212, ideal: libraryWidth, max: 310)
                .background(GeometryReader { geo in Color.clear.onChange(of: geo.size.width) {
                    if (212...310).contains(geo.size.width) { libraryWidth = geo.size.width }
                } })
        } detail: {
            // A first-run sheet can defer external quit until the user dismisses it.
            if setup {
                CareView(library: library, books: books, desk: desk, preference:$preference, appleIssue:$appleIssue, server: $process,
                         restart: { if bundled { Task { await start() } } },
                         finishSetup: { setup = false })
                    .frame(maxWidth:.infinity, maxHeight:.infinity)
            } else if ready {
            VStack(spacing: 0) {
                tabStrip
                Divider()
                HSplitView {
                    reader.frame(minWidth: 452)
                    if let comparison {
                        ReferencePane(title: comparison.book.title, document: comparison.doc,
                            citation:{ Project.marker(comparison.book,desk.references ?? [],$0) },close:closeComparison)
                            .id(comparison.book.id)
                    }
                    if showPanel {
                        inspector.frame(minWidth: 306, idealWidth: inspectorWidth, maxWidth: 520)
                            .background(GeometryReader { geo in Color.clear.onChange(of: geo.size.width) {
                                if (306...520).contains(geo.size.width) { inspectorWidth = geo.size.width }
                            } })
                            .background(Color(nsColor: .controlBackgroundColor))
                    }
                }
            }
            .toolbar { workspaceTools }
            } else if problem != nil {
                ContentUnavailableView("Library unavailable", systemImage: "exclamationmark.triangle")
            } else {
                ProgressView("Opening library").frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .font(.system(size: interfaceSize))
        .transaction { if quietMotion || reduceMotion { $0.disablesAnimations = true } }
        .onChange(of: sidebar, initial: true) { columns = sidebar ? .all : .detailOnly }
        .onChange(of: columns) { sidebar = columns != .detailOnly }
        .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "System" ? nil : .light)
        .overlay { if appearance == "Sepia" { Color.orange.opacity(0.10).allowsHitTesting(false) } }
        .tint(contrast ? Color.accentColor : tint)
        .navigationTitle(index.map { books[$0].title } ?? "Ryzomatic")
        .focusedSceneValue(\.workspaceActions, workspaceActions)
        .task { await restoreLibrary() }
        .task(id: discoveryKey) { await discoverModels() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            guard ready, !starting, task == nil, !managingModels, !showingProjects, !showingLab, !showingStudio else { return }
            appleIssue = AppleGenerator().unavailable
            if provider != .apple { rescan += 1 }
        }
        .onChange(of: selected) { openBook() }
        .onChange(of: desk) {
            guard ready else { return }
            do { try desk.save(library) } catch { problem = error.localizedDescription }
        }
    }

    var body: some View {
        workspace
        .sheet(isPresented: $managingModels, onDismiss: { Task { await refresh() } }) {
            ModelManager(client: ollama, active: modelBinding, profiles: $profiles)
        }
        .sheet(isPresented: $care) {
            CareView(library: library, books: books, desk: desk, preference:$preference, appleIssue:$appleIssue, server: $process,
                restart: { if bundled { Task { await start() } } })
        }
        .sheet(isPresented: $showingLab) {
            ResearchLab(library: library, books: books, lab: Binding(get: { desk.lab ?? Lab() }, set: { desk.lab = $0 }),
                engine: research, client: ollama, model: activeModel ?? "", dictionary: words, reveal: reveal,
                source: selected, page: page)
        }
        .sheet(isPresented: $showingProjects, onDismiss: { openWriter = false }) {
            ProjectsView(library: library, books: books, desk: $desk, engine: research, client: ollama, models: models,
                         startsInWriter:openWriter, prepareAssistant:{
                            if bundled && process?.isRunning != true { await start() }
                            return activeModel
                         })
        }
        .sheet(isPresented: $showingStudio) {
            ReviewStudio(books: books, indexed: Set(scans.keys), desk: $desk, engine: research,
                client: ollama, model: strict ? "Extractive review" : activeModel,
                initialScope: Set(books.filter { filter.includes($0, in: desk) }.map(\.id)), reveal: reveal)
        }
        .sheet(isPresented: $showingReferences) {
            ReferenceManager(desk: $desk, books: books, current: selected) {
                guard let i = index, let doc = pdf.document else { return nil }
                return Paper.suggest(books[i], document: doc, scan: scans[books[i].id]?[0])
            }
        }
        .sheet(isPresented: $palette) {
            JumpPalette(books: books, shelves: desk.shelves, run: runCommand,
                open: { jump($0.id, $0.page) },
                browse: { shelf in
                    columns = .all
                    filter = .shelf(shelf.id)
                    query = ""
                })
        }
        .sheet(item: $visualSource) { item in
            VisualizeView(source: item)
        }
        .sheet(isPresented: $paperDesk) { studio }
        .sheet(item: $editingMark) { mark in
            HighlightEditor(item: mark, save: storeMark)
        }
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
        .task(id: stopping ? [] : books.map(\.id)) {
            guard ready && !stopping else { return }
            do { try await Task.sleep(for: .milliseconds(books.count >= 1000 ? 1500 : 650)) } catch { return }
            await indexLibrary()
        }
        .onChange(of: speech.failure) {
            if let error = speech.failure { problem = error; speech.failure = nil }
        }
        .sheet(isPresented: $exploring) {
            if let id = selected ?? books.first?.id {
                Explore(desk: $desk, engine: research, books: books, progress: progress, revision: revision,
                        navigate: jump, papers: desk.references ?? [], reveal: reveal, graph: graph, focus: id)
            }
        }
        .sheet(isPresented: $showOCR, onDismiss: { ocrQuote = nil }) {
            VStack {
                HStack {
                    Text("Recognized text · Page \(page + 1)").bold()
                    Spacer()
                    Button("Done") { showOCR = false }.keyboardShortcut(.cancelAction)
                }
                ScrollView {
                    if let ocrQuote { Text(ocrQuote).textSelection(.enabled).padding(10).background(Color.yellow.opacity(0.25)) }
                    Text(recognized ?? "").textSelection(.enabled).lineSpacing(4)
                }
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
        .onReceive(NotificationCenter.default.publisher(for: .prepareReaderExit)) { notice in
            stopping = true
            ocrTask?.cancel()
            exportQueue.removeAll()
            exportTask?.cancel()
            speech.stop()
            task?.cancel()
            resumeSave?.cancel()
            if ready {
                do {
                    (notice.object as? ReaderDelegate)?.persisting()
                    try QuitJournal.persist(books, desk, in: library)
                } catch {
                    stopping = false
                    (notice.object as? ReaderDelegate)?.failedToSave()
                    problem = "Could not save before quitting: " + error.localizedDescription
                }
            }
        }
        .alert("Ryzomatic", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
        .confirmationDialog("Remove this local copy, annotations, bookmarks, notes, chats and reviews using it? The original file will not change.",
                            isPresented: $removing, titleVisibility: .visible) {
            Button("Remove from Library", role: .destructive) { remove() }
        }
    }

    @ToolbarContentBuilder private var workspaceTools: some ToolbarContent {
        ToolbarItemGroup {
            Button { care = true } label: { Image(systemName: "gearshape") }
                .help("Settings and maintenance").accessibilityLabel("Settings and maintenance")
                .keyboardShortcut(",", modifiers: .command).disabled(!ready || task != nil || starting || exportTask != nil)
            Button { palette = true } label: { Image(systemName: "command") }
                .help("Command palette").keyboardShortcut("k")
            Button { manageModels() } label: { Image(systemName: "cpu") }
                .help("Model manager").keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(starting || task != nil)
            Button { openWriter = true; showingProjects = true } label: { Label("Writer",systemImage:"square.and.pencil") }
                .help("Writer").keyboardShortcut("w",modifiers:[.command,.option])
                .disabled(!ready || task != nil)
            if Offline.available {
                Button { withAI { showingLab = true } } label: { Label("Research Lab", systemImage: "books.vertical") }
                    .keyboardShortcut("j", modifiers: [.command, .shift]).help("Research Lab").disabled(!ready || task != nil)
                Button { withAI { showingProjects = true } } label: { Label("Projects", systemImage: "folder.badge.plus") }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                    .help("Research projects").disabled(!ready || task != nil)
                Button { withAI { showingStudio = true } } label: { Label("Review Studio", systemImage: "text.book.closed") }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
                    .help("Review Studio").disabled(!ready || task != nil)
                Button { showingReferences = true } label: { Label("References", systemImage: "text.quote") }
                    .help("References and bibliography").keyboardShortcut("b", modifiers: [.command, .shift])
                    .disabled(!ready)
            }
            Button { annotate() } label: { Image(systemName: "highlighter") }
                .help("Annotate selection or page").keyboardShortcut("h", modifiers: [.command, .shift]).disabled(index == nil)
            Button { comparisonQuery = ""; choosingComparison = true } label: { Image(systemName: "rectangle.split.2x1") }
            .popover(isPresented: $choosingComparison) {
                VStack {
                    TextField("Filter titles", text: $comparisonQuery).textFieldStyle(.roundedBorder)
                    ScrollView {
                        LazyVStack(alignment: .leading) {
                            ForEach(books.filter { $0.id != selected && (comparisonQuery.isEmpty ||
                                $0.title.localizedCaseInsensitiveContains(comparisonQuery)) }) { book in
                                Button {
                                    choosingComparison = false
                                    compare(book)
                                } label: {
                                    Text(book.title).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading)
                                        .padding(5).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.padding().frame(width:340,height:390)
            }
            .disabled(books.count < 2 || selected == nil).help("Compare documents")
            Menu {
                Picker("Appearance", selection: $appearance) {
                    ForEach(["System", "Light", "Dark", "Sepia"], id: \.self) { Text($0) }
                }
            } label: { Image(systemName: "circle.lefthalf.filled") }.help("Appearance")
            Button {
                let focus = columns != .detailOnly || showPanel || comparison != nil
                comparison = nil
                columns = focus ? .detailOnly : .all
                showPanel = !focus
            } label: { Image(systemName: "viewfinder") }
                .keyboardShortcut("f", modifiers: [.option, .command]).help("Toggle focus mode")
            Button {
                if comparison != nil { closeComparison() } else { showPanel.toggle() }
            } label: { Image(systemName: "sidebar.right") }
                .help("Toggle research panel")
        }
    }

    private var tabStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(tabs, id: \.self) { id in
                        if let book = books.first(where: { $0.id == id }) {
                            HStack(spacing: 10) {
                                Button { selected = id } label: {
                                    Label(book.title, systemImage: "doc.text").lineLimit(1).frame(maxWidth: 180)
                                }.help(book.name)
                                Button {
                                    tabs.removeAll { $0 == id }
                                    if selected == id { selected = tabs.last }
                                } label: { Image(systemName: "xmark").font(.caption) }.help("Close tab")
                            }.buttonStyle(.plain).padding(.horizontal, 12).frame(height: 35)
                            .foregroundStyle(id == selected ? Color.primary : .secondary)
                            .background(id == selected ? tint.opacity(0.09) : Color.clear)
                            .overlay(alignment: .bottom) { if id == selected { Rectangle().fill(tint).frame(height: 2) } }
                            .id(id)
                            Divider()
                        }
                    }
                }
            }.frame(height: tabs.isEmpty ? 0 : 35)
            .onChange(of: tabs) { if let selected { proxy.scrollTo(selected) } }
            .onChange(of: selected) { if let selected { proxy.scrollTo(selected) } }
        }
    }
    private var workspaceActions: WorkspaceActions? {
        guard ready, !setup, task == nil, !starting, !showingProjects, !showingLab,
              !showingStudio, !managingModels, !care, !paperDesk, visualSource == nil,
              !showingReferences, !palette, !exploring else { return nil }
        return WorkspaceActions(hasBooks:!books.isEmpty,hasPage:count > 0,run:runCommand)
    }
    private func runCommand(_ command: DeskCommand) {
        switch command {
        case .writer: openWriter = true; showingProjects = true
        case .paper: paperDesk = true
        case .visualize: visualize()
        case .lab: if ready && task == nil { withAI { showingLab = true } }
        case .projects: if ready && task == nil { withAI { showingProjects = true } }
        case .reviews: if ready && task == nil { withAI { showingStudio = true } }
        case .models: manageModels()
        case .references: showingReferences = true
        case .add: importBooks()
        case .search, .graph: graph = command == .graph; exploring = true
        case .ask, .notes, .marks, .listening:
            closeComparison()
            panel = command == .ask ? 0 : command == .notes ? 1 : command == .marks ? 3 : 2
        case .reading: accessible.toggle()
        }
    }
    private var studio: some View {
        let current = index.map { books[$0] }
        let pdfSelected = current?.ext == "pdf"
        return PaperDesk(library:library,books:books,book:current ?? Book(name:"Library",ext:"pdf"),
                         count:pdfSelected ? count : 0,research:research,client:ollama,
                         getModel:{
                             if bundled && process?.isRunning != true { await start() }
                             return activeModel ?? ""
                         },open:reveal,jump:jump,speak:{ pages in
                             speech.stop()
                             pdf.clearSelection()
                             narrate(chapter:pages)
                         },save:{ desk.findings.append($0) },page:pdfSelected ? page : 0)
    }
    private func visualize(_ target: PageTarget? = nil, line: Bool = false) {
        guard let i = index, count > 0 else { return }
        let picked = target?.selection ?? (target == nil ? pdf.currentSelection : nil)
        let p = target?.page ?? picked?.pages.first ?? pdf.document?.page(at:page)
        let selectedValue = picked.flatMap { selection in p.map { FormulaText.read($0,selection:selection) } }
        let selectedText = (line ? target?.line : selectedValue)?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        let n = target?.index ?? p.flatMap { pdf.document?.index(for:$0) } ?? page
        guard (0..<count).contains(n) else { return }
        let ocr = scans[books[i].id]?[n]
        let full = ocr ?? p.map { FormulaText.read($0) } ?? passage
        let label = selectedText.isEmpty ? (ocr == nil ? "" : "OCR · ") : (line ? "Line · " : "Selection · ")
        visualSource = VisualSource(title:books[i].title,location:label+"Page \(n+1)",
                                    text:selectedText.isEmpty ? full : selectedText,
                                    pageText:selectedText.isEmpty ? nil : full)
    }
    private func closeComparison() {
        comparison = nil
        columns = .all
        showPanel = true
    }
    private func compare(_ book: Book) {
        do {
            comparison = (book, try library.read(book))
            showPanel = false
            columns = .detailOnly
        } catch { problem = error.localizedDescription }
    }

    private var reader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Button { speech.stop(); pdf.goToPreviousPage(nil) } label: { Image(systemName: "chevron.left") }
                    .disabled(page == 0).accessibilityLabel("Previous page").keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                Text(count > 0 ? "\(page + 1) / \(count)" : "No document").monospacedDigit()
                Button { speech.stop(); pdf.goToNextPage(nil) } label: { Image(systemName: "chevron.right") }
                    .disabled(page + 1 >= count).accessibilityLabel("Next page").keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                Spacer()
                Button { paperDesk = true } label: { Image(systemName:"doc.text.magnifyingglass") }
                    .keyboardShortcut("p", modifiers: [.command, .option, .shift])
                    .help("PDF Studio").accessibilityLabel("PDF Studio")
                Button { visualize() } label: { Image(systemName: "function") }
                    .keyboardShortcut("v", modifiers: [.command, .option]).disabled(count == 0)
                    .help("Visualize selection or page").accessibilityLabel("Visualize selection or page")
                Toggle(isOn: $accessible) { Image(systemName: "textformat.size") }
                    .toggleStyle(.button).keyboardShortcut("r", modifiers: [.command, .shift])
                    .help("Accessible reading view").accessibilityLabel("Accessible reading view")
                    .onChange(of: accessible) { pdf.clearSelection() }
                if Speech.installed {
                    Button { exportOptions = true } label: { Image(systemName: "square.and.arrow.up") }
                        .help("Export audiobook").accessibilityLabel("Export audiobook")
                        .keyboardShortcut("e", modifiers: [.command, .shift]).disabled(count == 0 || exportQueue.count >= 8)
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
            Pages(view: pdf,customize:pageMenu).accessibilityHidden(accessible).overlay {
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
                        exportQueue.removeAll()
                        exportTask?.cancel()
                        try? ExportCheckpoint.clear(library)
                        exported = nil
                    } label: { Image(systemName: "xmark.circle") }
                    .accessibilityLabel(exportTask == nil ? "Dismiss export" : "Cancel export queue")
                    .help(exportTask == nil ? "Dismiss export" : "Cancel export queue")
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
                Menu {
                    Button("Preview voice") { speech.read("A short introduction to research methods.", voice: voice, rate: rate, dictionary: Pronunciations(words)) }
                    if let i = index, let mark = books[i].resume {
                        Button("Resume · page \(mark.page+1)") { narrate(from: mark) }
                    }
                } label: { Image(systemName: "headphones") }.fixedSize().disabled(speech.active)
                    .help("Voice preview and resume").accessibilityLabel("Voice preview and resume")
                Picker("Voice", selection: $voice) {
                    NeuralChoices()
                    Text("System voice").tag("")
                    if systemChoices.isEmpty && !voice.isEmpty && !voice.hasPrefix("kokoro:") && voice != Speech.piperID {
                        Text("Selected system voice").tag(voice)
                    }
                    ForEach(systemChoices, id: \.identifier) { v in Text("\(v.name) · \(v.language)").tag(v.identifier) }
                }.labelsHidden().frame(minWidth: 96, maxWidth: .infinity).disabled(speech.active)
                .task {
                    guard systemChoices.isEmpty else { return }
                    let loaded = await Task.detached(priority:.utility) {
                        AVSpeechSynthesisVoice.speechVoices().map {
                            VoiceChoice(identifier:$0.identifier,name:$0.name,language:$0.language)
                        }.sorted { $0.name < $1.name }
                    }.value
                    if !Task.isCancelled { systemChoices=loaded }
                }
                Picker("Speed", selection: $rate) {
                    ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { speed in Text("\(speed.formatted())x").tag(speed) }
                }.labelsHidden().frame(width: 75).disabled(speech.active)
            }.padding(12)
        }
    }

    private func exportBook(_ url: URL, _ narrator: String, _ speed: Double, _ pages: Range<Int>?) {
        guard let doc = pdf.document, let i = index else { return }
        let chosen = pages == nil ? pdf.currentSelection : nil
        guard pages != nil || chosen != nil else { problem = "Select text before exporting."; return }
        let book = books[i]
        let reader = makeReader(doc, book: book, start: pages?.lowerBound ?? page, selection: chosen,
                                continuous: true, offset: 0, end: pages?.upperBound)
        let dictionary = Pronunciations(words)
        let total = pages?.upperBound ?? doc.pageCount
        if exportTask != nil {
            exportQueue.append { render(reader, url, narrator, speed, dictionary, total, book.id, pages?.lowerBound ?? page) }
        } else { render(reader, url, narrator, speed, dictionary, total, book.id, pages?.lowerBound ?? page) }
    }
    private func render(_ reader: Narration, _ url: URL, _ narrator: String, _ speed: Double,
                        _ dictionary: Pronunciations, _ total: Int, _ bookID: UUID, _ initialPage: Int) {
        exported = nil
        exportStatus = "Preparing audiobook..."
        exportTask = Task {
            defer {
                exportTask = nil
                if !exportQueue.isEmpty { let next = exportQueue.removeFirst(); next() }
            }
            do {
                try ExportCheckpoint(book:bookID,page:initialPage).save(library)
                var last = -1
                try await Audiobook.export(reader, to: url, voice: narrator, rate: speed, dictionary: dictionary) { n in
                    if last != n { last = n; try? ExportCheckpoint(book:bookID,page:n).save(library) }
                    exportStatus = "Exporting · Page \(n + 1) of \(total) · \(exportQueue.count) queued"
                }
                try ExportCheckpoint.clear(library)
                exported = url
                exportStatus = "Audiobook saved"
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    private func pageMenu(_ menu:DocumentMenu,_ target:PageTarget) {
        guard let i=index else { return }
        let b=books[i], n=target.index
        let marker=Project.marker(b,desk.references ?? [],n)
        let selectedText=target.text
        let hasSelection = !selectedText.isEmpty
        let label=hasSelection ? "Selection" : "Page \(n+1)"
        let raw=hasSelection ? selectedText : scans[b.id]?[n] ?? target.page.string ?? ""
        let readable = !raw.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        func activate() {
            if !hasSelection { pdf.clearSelection() }
            if page != n { pdf.go(to:target.page) }
            page=n
            passage=target.page.string?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
            selection=selectedText
        }
        menu.command("Ask About "+label,"bubble.left.and.bubble.right",enabled:readable && task==nil && (!strict || !hasSelection || target.singlePage)) {
            activate()
            chatScope="passage"
            runCommand(.ask)
            DispatchQueue.main.async { asking=true }
        }
        menu.command("Read "+label+" Aloud","speaker.wave.2",enabled:readable) {
            speech.stop()
            activate()
            narrate()
        }
        menu.command("Annotate "+label+"...","highlighter",enabled:readable) { activate(); annotate() }
        if !hasSelection, let text=target.line, text.contains(where: { "=+−×^²³√π".contains($0) }) {
            menu.command("Plot Formula on This Line…","chart.xyaxis.line") { visualize(target,line:true) }
        }
        menu.command("Visualize "+label+"…","function",enabled:readable) { visualize(target) }
        menu.addItem(.separator())
        if target.singlePage {
            let quote=target.quotation(marker)
            menu.command("Add Quote to Notes","note.text.badge.plus") {
                guard let current=books.firstIndex(where:{$0.id==b.id}) else { return }
                books[current].notes+="\n\n"+quote+"\n"
                save()
                runCommand(.notes)
            }
        }
        menu.citations(target,marker:marker)
        menu.command("Bookmark Page \(n+1)","bookmark") {
            storeBookmark(n,offset:0,title:"Page \(n+1)")
            runCommand(.listening)
        }
        menu.command(scans[b.id]?[n]==nil ? "Recognize Page Offline" : "Show Recognized Text","text.viewfinder",enabled:!scanning) {
            activate()
            scanPage()
        }
    }
    private func bookmark() {
        let n = listeningLine?.page ?? page
        let offset = listeningLine?.range.location ?? 0
        let title = listeningLine.map { String($0.text.prefix(90)) } ?? "Page \(n + 1)"
        storeBookmark(n,offset:offset,title:title)
    }
    private func storeBookmark(_ n:Int,offset:Int,title:String) {
        guard let i=index else { return }
        var marks = books[i].bookmarks ?? []
        if !marks.contains(where: { $0.page == n && $0.offset == offset }) {
            marks.insert(ListeningMark(page: n, offset: offset, title: title), at: 0)
            books[i].bookmarks = marks
            save()
        }
        panel = 2
    }
    private func narrate(from mark: ListeningMark? = nil, chapter: Range<Int>? = nil) {
        guard let document = pdf.document, let i = index else { return }
        let book = books[i]
        if let mark, let target = document.page(at: mark.page) {
            pdf.clearSelection()
            pdf.go(to: target)
        }
        let reader = makeReader(document, book: book, start: chapter?.lowerBound ?? mark?.page ?? page,
            selection: chapter != nil || mark != nil || selection.isEmpty ? nil : pdf.currentSelection,
            continuous: chapter != nil || continuous, offset: mark?.offset ?? 0, end:chapter?.upperBound)
        speech.stream(voice: voice, rate: rate, dictionary: Pronunciations(words), next: { try await reader.next() },
                      highlight: { line in
                          listeningLine = line
                          reader.highlight(line, in: pdf)
                          if let i = index, books[i].id == book.id {
                              books[i].resume = ListeningMark(page: line.page, offset: line.range.location, title: String(line.text.prefix(80)))
                              resumeSave?.cancel()
                              resumeSave = Task {
                                  do { try await Task.sleep(for: .seconds(1)) } catch { return }
                                  save()
                              }
                          }
                      },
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
                Text("Ask").tag(0)
                Text("Marks").tag(3)
                Text("Notes").tag(1)
                Text("Listening").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            if panel == 3 {
                AnnotationPanel(books: books, selected: selected, create: annotate,
                    edit: { additionalQuotes = []; editingMark = $0 }, remove: removeMark,
                    jump: reveal, report: { problem = $0 })
            } else if panel == 2 {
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
                ProviderPicker(selection:$preference,appleIssue:$appleIssue)
                    .labelsHidden().disabled(starting || task != nil)
                HStack {
                    Image(systemName:provider == .apple ? "apple.intelligence" : "cpu").foregroundStyle(tint)
                    if provider == .apple {
                        Text(appleIssue ?? "Apple Intelligence · On device").font(.callout)
                    } else if models.isEmpty {
                        Text(status).font(.callout)
                    } else {
                        Picker("Model", selection:modelBinding) {
                            ForEach(models, id: \.self) { Text($0).tag($0) }
                        }.labelsHidden().disabled(task != nil)
                    }
                    Spacer()
                    if provider != .apple {
                        Button { manageModels() } label: { Image(systemName: "slider.horizontal.3") }
                            .disabled(starting || task != nil).help("Manage local models")
                    }
                    Button {
                        appleIssue=AppleGenerator().unavailable
                        rescan += 1
                    } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(starting || task != nil).help("Refresh AI availability")
                }
                if preference == .automatic, let appleIssue {
                    Text(provider.title + " · " + appleIssue).font(.caption).foregroundStyle(.secondary)
                }
                if provider != .apple && !connected && !starting {
                    Button(bundled ? "Open GGUF library" : "Refresh local models") {
                        if bundled { manageModels() } else { rescan += 1 }
                    }
                }
                HStack {
                    Toggle(strict30 ? "Strict Academic Mode 3.0" : strict29 ? "Strict Academic Mode 2.9" : strict28 ? "Strict Academic Mode 2.8" : strict27 ? "Strict Academic Mode 2.7" : "Strict Academic Mode 2.6", isOn: $strict)
                        .disabled(task != nil)
                    Button { reliability = true } label: { Image(systemName: "chart.bar.xaxis") }
                        .help("Evidence reliability")
                        .sheet(isPresented: $reliability) {
                            ReliabilityView(findings: desk.findings + (desk.lab?.run?.findings ?? []))
                        }
                }
                Picker("Sources", selection: $chatScope) {
                    Text("Whole library").tag("library")
                    Text("Current document").tag("document")
                    Text("Current passage").tag("passage")
                    if filter != .all { Text(filter.label(desk)).tag("filtered") }
                    ForEach(desk.shelves) { item in Text(item.title).tag(item.id.uuidString) }
                }.disabled(task != nil)
                .onChange(of: filter) { if chatScope == "filtered" { chatScope = "library" } }
                .onChange(of: desk.shelves) {
                    if let id = UUID(uuidString: chatScope), !desk.shelves.contains(where: { $0.id == id }) { chatScope = "library" }
                }
                Divider()
                if chatScope == "passage" { conversation }
                else {
                    FindingsView(findings: desk.findings, books: books, busy: task != nil, jump: reveal,
                        remove: { id in desk.findings.removeAll { $0.id == id } },
                        speak: { speech.read($0, voice: voice, rate: rate, dictionary: Pronunciations(words)) })
                }
                if !chatError.isEmpty { Text(chatError).foregroundStyle(.red).font(.caption) }
                if chatScope != "passage" {
                    let ids = researchScope.ids
                    Text("\(ids.filter { scans[$0] != nil }.count) of \(ids.count) sources indexed")
                        .font(.caption).foregroundStyle(.secondary)
                } else if count > 0 {
                    Text(source.isEmpty ? "No selectable text on this page" : "\(scope) · \(min(source.count, 6000)) characters")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack(alignment: .bottom) {
                    TextField(chatScope == "passage" ? "Ask about this passage" : "Ask your sources", text: $question, axis: .vertical)
                        .focused($asking)
                        .lineLimit(1...6).textFieldStyle(.roundedBorder).onSubmit(ask)
                        .onChange(of: question.isEmpty) {
                            if !question.isEmpty && bundled && !connected && !starting { Task { await start() } }
                        }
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
            while ProcessInfo.processInfo.thermalState == .critical || task != nil || speech.active {
                progress = "Indexing paused"
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
            if lowImpact && (ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState == .serious) {
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            }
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
        ocrTask = Task {
            defer { scanning = false }
            do {
                let result = try await research.index(book, in: library, rescan: n)
                guard !Task.isCancelled, books.contains(where: { $0.id == book.id }) else { return }
                scans[book.id] = result
                revision += 1
                if selected == book.id && page == n { showOCR = true }
            } catch { if !Task.isCancelled { problem = error.localizedDescription } }
        }
    }
    private func annotate() {
        guard let id = selected, let document = pdf.document else { return }
        let parts = pdf.currentSelection.map { Highlight.capture($0, book: id) } ?? []
        additionalQuotes = Array(parts.dropFirst())
        let text = recognized ?? document.page(at: page)?.string ?? ""
        guard !parts.isEmpty || !text.isEmpty else { problem = "No text yet. Run OCR first."; return }
        let source = parts.first ?? Evidence(book: id, page: page, quote: text, scanned: recognized != nil)
        editingMark = Highlight(source: source)
    }
    private func storeMark(_ item: Highlight) {
        guard let i = books.firstIndex(where: { $0.id == item.source.book }) else { return }
        var marks = books[i].highlights ?? []
        if let n = marks.firstIndex(where: { $0.id == item.id }) { marks[n] = item }
        else {
            marks.insert(item, at: 0)
            for part in additionalQuotes {
                marks.append(Highlight(source: part, ink: item.ink, note: item.note, tags: item.tags))
            }
        }
        additionalQuotes = []
        books[i].highlights = marks
        save()
        redrawMarks()
        pdf.clearSelection()
        comparison = nil
        showPanel = true
        panel = 3
    }
    private func removeMark(_ item: Highlight) {
        guard let i = books.firstIndex(where: { $0.id == item.source.book }) else { return }
        books[i].highlights?.removeAll { $0.id == item.id }
        save()
        redrawMarks()
    }
    private func redrawMarks() {
        for mark in overlays { mark.page?.removeAnnotation(mark) }
        overlays = []
        guard let i = index, let doc = pdf.document else { return }
        overlays = (books[i].highlights ?? []).flatMap { $0.draw(in: doc) }
    }
    private func reveal(_ source: Evidence) {
        guard books.contains(where: { $0.id == source.book }) else { problem = "Source removed."; return }
        if let origin = source.origin, let book = books.first(where: { $0.id == source.book }),
           (try? Maintenance.hash(library.file(book))) != origin.digest {
            problem = "Source changed since indexing. Reindex before following this citation."
            return
        }
        // Studio can open a scanned page before background indexing reaches it.
        if source.scanned, scans[source.book] == nil,
           let book = books.first(where: { $0.id == source.book }) {
            let previous = selected
            ocrTask?.cancel()
            ocrTask = Task {
                do {
                    let result = try await research.index(book, in: library)
                    guard !Task.isCancelled, selected == previous, books.contains(where: { $0.id == book.id }) else { return }
                    scans[book.id] = result
                    revision += 1
                    reveal(source)
                } catch { if !Task.isCancelled { problem = error.localizedDescription } }
            }
            return
        }
        pendingQuote = source
        jump(source.book, source.page)
    }
    private func showSource(_ source: Evidence, in doc: PDFDocument) {
        guard let p = doc.page(at: source.page) else { problem = "Source page unavailable."; return }
        #if P1_VERIFIED_VIEWER
        if !source.scanned, let origin = source.origin, origin.method == "PDFKit",
           source.offset != nil, !origin.boxes.isEmpty {
            guard pdf.document === doc,
                  ViewerCitation.reveal(source,digest:origin.digest,in:pdf) != nil else {
                problem = "The citation could not be verified against this page."
                return
            }
            accessible = false
            citationSession = .init(document:doc,book:source.book,digest:origin.digest)
            return
        }
        #endif
        let resolved = source.scanned ? scans[source.book]?[source.page].flatMap { source.locate(in:$0) } : source.locate(on:p)
        guard let range = resolved else {
            problem = "The saved excerpt could not be verified against this page. Check indexing or OCR."
            return
        }
        if source.scanned {
            ocrQuote = source.quote
            if p.rotation == 0, let boxes=source.origin?.boxes, !boxes.isEmpty {
                let rect=boxes.reduce(CGRect.null) { $0.union($1.rect) }
                if !rect.isEmpty { pdf.go(to:rect,on:p) }
            }
            showOCR = true
        }
        else if let match = source.selection(on:p,range:range) {
            accessible = false
            pdf.setCurrentSelection(match, animate: false)
            pdf.go(to: match.bounds(for: p), on: p)
        } else { problem = "PDF selection does not match this citation." }
    }
    private func jump(_ id: UUID, _ n: Int) {
        guard let i = books.firstIndex(where: { $0.id == id }) else { return }
        query = ""
        if !filter.includes(books[i], in: desk) { filter = .all }
        books[i].page = n
        save()
        #if P1_VERIFIED_VIEWER
        if selected == id, let quote = pendingQuote, quote.book == id, quote.page == n,
           let session = citationSession, session.matches(quote,in:pdf), let doc = pdf.document,
           n >= 0, n < doc.pageCount, let target = doc.page(at:n) {
            pendingQuote = nil
            speech.stop()
            selection = ""
            page = n
            passage = target.string?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
            showSource(quote,in:doc)
            return
        }
        #endif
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
            if let existing = books.first(where: { FileManager.default.contentsEqual(atPath: url.path, andPath: library.file($0).path) }) {
                if case .shelf(let id) = filter, let i = desk.shelves.firstIndex(where: { $0.id == id }) {
                    desk.shelves[i].members.insert(existing.id)
                }
                jump(existing.id, existing.page)
                continue
            }
            var book = Book(name: url.lastPathComponent, ext: url.pathExtension.lowercased())
            do {
                try FileManager.default.copyItem(at: url, to: library.file(book))
                book.pageCount = try library.read(book).pageCount
                try library.save([book] + books)
                books.insert(book, at: 0)
                if case .shelf(let id) = filter, let i = desk.shelves.firstIndex(where: { $0.id == id }) {
                    desk.shelves[i].members.insert(book.id)
                } else { filter = .all }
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
            desk.forget(book.id)
            tabs.removeAll { $0 == book.id }
            if comparison?.book.id == book.id { closeComparison() }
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
        let quote = pendingQuote
        pendingQuote = nil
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
        if !tabs.contains(book.id) { tabs.append(book.id) }
        if comparison?.book.id == book.id { closeComparison() }
        lastBook = book.id.uuidString
        do {
            let doc = try library.read(book)
            let target = max(0, min(book.page, doc.pageCount - 1))
            pdf.document = doc
            count = doc.pageCount
            if books[i].pageCount != count { books[i].pageCount = count; save() }
            redrawMarks()
            if let p = doc.page(at: target) {
                pdf.go(to: p)
                page = target
                passage = p.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            if let quote, quote.book == book.id { showSource(quote, in: doc) }
        } catch { problem = error.localizedDescription }
    }
    private func withAI(_ action: @escaping @MainActor () -> Void) {
        if bundled && process?.isRunning != true {
            Task { await start(); if connected { action() } }
        } else { action() }
    }
    private func manageModels() {
        if provider == .apple { care = true; return }
        if bundled && !starting && process?.isRunning != true {
            withAI { managingModels = true }
            return
        }
        guard !starting, task == nil else { problem = "Wait for the current model request to finish."; return }
        guard connected, !bundled || process?.isRunning == true else {
            problem = "Start the local server in Ask before opening Model manager."
            return
        }
        managingModels = true
    }
    private struct DiscoveryKey: Equatable {
        let ready: Bool, preference: AIProvider, appleReady: Bool, local: Int, studio: Int, rescan: Int
    }
    private var discoveryKey: DiscoveryKey {
        DiscoveryKey(ready:ready,preference:preference,appleReady:appleIssue == nil,
                     local:ownPort,studio:studioPort,rescan:rescan)
    }
    private func discoverModels() async {
        guard ready, !stopping else { return }
        let snapshot = discoveryKey
        models = []
        connected = false
        chatError = ""
        status = "Checking local models..."
        if preference == .automatic && appleIssue != nil {
            guard let result = try? await AIProvider.discover(ollamaPort:ownPort,studioPort:studioPort,
                privateModels:Offline.available && Offline.hasPrivateModels),
                !Task.isCancelled, snapshot == discoveryKey else { return }
            detected = result
        }
        if provider == .apple { return }
        if bundled && process?.isRunning != true {
            status = "Local AI on demand"
            return
        }
        await refresh()
    }
    private func refresh() async {
        let requested = provider
        let port = serverPort
        if requested == .apple { appleIssue = AppleGenerator().unavailable; return }
        do {
            let local = bundled
            let names = try await ollama.models()
            guard !Task.isCancelled, requested == provider, port == serverPort else { return }
            if local && process?.isRunning != true {
                throw LocalError("Private server not ready")
            }
            models = names
            connected = true
            status = local ? "No GGUF models imported" : "No local chat models"
            if !models.contains(model), let first = models.first {
                modelBinding.wrappedValue = first
            }
        } catch {
            guard !Task.isCancelled, requested == provider, port == serverPort else { return }
            models = []
            connected = false
            status = preference == .automatic ? "No local server detected" : provider.title + " offline"
        }
    }
    private func start() async {
        guard ready, !starting, provider != .apple else { return }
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
                problem = "The private GGUF server did not start. Try again."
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
            if process?.isRunning != true { try OwnedWorkers.shared.run(server); process = server }
            for _ in 0..<12 {
                try await Task.sleep(for: .milliseconds(500))
                await refresh()
                if connected { return }
            }
            problem = "Ollama did not start. Check ollama serve in Terminal."
        } catch { problem = error.localizedDescription }
    }
    private var researchScope: (label: String, ids: Set<UUID>) {
        if chatScope == "document" {
            guard let i = index else { return ("Document", []) }
            return (books[i].title, [books[i].id])
        }
        let chosen: LibraryFilter
        if let id = UUID(uuidString: chatScope) { chosen = .shelf(id) }
        else { chosen = chatScope == "filtered" ? filter : .all }
        return (chosen.label(desk), Set(books.filter { chosen.includes($0, in: desk) }.map(\.id)))
    }
    private var canAsk: Bool {
        guard ready, task == nil, activeModel != nil || (strict && Offline.available && !bundled),
              !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if chatScope == "passage" { return index != nil && !source.isEmpty }
        let ids = researchScope.ids
        return !ids.isEmpty && ids.allSatisfy { scans[$0] != nil }
    }
    private func cancel() {
        task?.cancel()
        task = nil
    }
    private func ask() {
        guard canAsk else { return }
        if bundled && process?.isRunning != true { connected = false; models = []; return }
        let prompt = question
        let selectedModel = activeModel ?? ""
        chatError = ""
        if strict && chatScope == "passage", let i = index {
            let chosen = pdf.currentSelection
            guard selection.isEmpty || chosen?.pages.count == 1 else {
                chatError = "Select text from one page to preserve the page citation."
                return
            }
            let targetPage = selection.isEmpty ? page : chosen?.pages.first.flatMap { pdf.document?.index(for: $0) } ?? page
            let evidence = Evidence(book: books[i].id, page: targetPage, quote: source, scanned: selection.isEmpty && recognized != nil)
            task = Task {
                defer { task = nil }
                do {
                    let result = try await ollama.extract(model: selectedModel, question: prompt, scope: scope, candidates: [evidence])
                    try Task.checkCancellation()
                    desk.findings.append(result)
                    chatScope = "document"
                    question = ""
                } catch { if !Task.isCancelled { chatError = error.localizedDescription } }
            }
            return
        }
        if chatScope != "passage" {
            let target = researchScope
            task = Task {
                do {
                    let result = try await ollama.researchAnswer(model: selectedModel, question: prompt, scope: target.label,
                                                                 engine: research, within: target.ids)
                    try Task.checkCancellation()
                    desk.findings.append(result)
                    if question == prompt { question = "" }
                } catch {
                    guard !Task.isCancelled else { return }
                    chatError = error.localizedDescription
                }
                task = nil
            }
            return
        }
        guard let i = index else { return }
        let book = books[i]
        let context = "\(scope):\n\(source)"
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
