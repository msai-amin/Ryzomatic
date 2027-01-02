import SwiftUI
import UniformTypeIdentifiers

struct ReferenceManager: View {
    @Binding var desk: Workspace
    let books: [Book]
    let current: UUID?
    let suggest: () -> Paper?
    @Environment(\.dismiss) private var dismiss
    @AppStorage("citationStyle") private var style = "apa"
    @State private var selected: UUID?
    @State private var draft: Paper?
    @State private var filter = ""
    @State private var shelf: UUID?
    @State private var preview: CitationEngine.Output?
    @State private var status = ""
    @State private var failure = ""
    @State private var busy = false
    @State private var removing = false
    @State private var vaultNote: URL?

    private var papers: [Paper] { desk.references ?? [] }
    private var rows: [Paper] {
        let ids = shelf.map { desk.members($0) }
        return papers.filter { p in
            (ids == nil || p.book.map { ids?.contains($0) == true } == true) &&
            (filter.isEmpty || [p.title, p.authors, p.key, p.doi, p.year].contains { $0.localizedCaseInsensitiveContains(filter) })
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    private var paper: Paper? { papers.first { $0.id == selected } }
    private var linked: Book? { books.first { $0.id == paper?.book } }
    private var referenceForCurrent: Paper? {
        guard let current else { return nil }
        return papers.first { $0.book == current }
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label("References", systemImage: "books.vertical").font(.title2.bold())
                Spacer()
                Button(referenceForCurrent == nil ? "From document" : "Current reference") {
                    if let linked = referenceForCurrent { select(linked.id) }
                    else { draft = suggest() }
                }.disabled(current == nil || busy)
                Button { draft = Paper() } label: { Image(systemName: "plus") }.help("New reference").disabled(busy)
                Menu("Import") {
                    Button("BibTeX, RIS or CSL JSON…", action: loadFile)
                    Button("Import local Zotero library") { ingest { try await ZoteroReader().fetch() } }
                }.disabled(busy)
                Menu("Export") {
                    Section("Visible references (\(rows.count))") {
                        Button("Formatted bibliography…") { export(rows, format: style, ext: "txt") }
                        Button("BibTeX…") { export(rows, format: "bib", ext: "bib") }
                        Button("RIS for Zotero…") { export(rows, format: "ris", ext: "ris") }
                        Button("CSL JSON…") { export(rows, format: "json", ext: "json") }
                    }
                }.disabled(busy || rows.isEmpty)
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
            }
            Divider()
            HStack(spacing: 14) {
                VStack(spacing: 10) {
                    TextField("Title, author, year, DOI or key", text: $filter).textFieldStyle(.roundedBorder)
                    Picker("Collection", selection: $shelf) {
                        Text("All references").tag(UUID?.none)
                        ForEach(desk.shelves) { item in Text(item.title).tag(Optional(item.id)) }
                    }.labelsHidden()
                    List(rows, selection: $selected) { p in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.title).lineLimit(2).fontWeight(.medium)
                            Text([p.authors, p.year].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).lineLimit(1).foregroundStyle(.secondary)
                        }.padding(.vertical, 4).tag(p.id)
                    }.listStyle(.bordered)
                    Text("\(rows.count) references").font(.caption).foregroundStyle(.secondary)
                }.frame(width: 290)
                Divider()
                if let paper { detail(paper) }
                else { ContentUnavailableView("No reference selected", systemImage: "text.book.closed") }
            }
            Divider()
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Text(status).lineLimit(2).font(.callout).foregroundStyle(.secondary)
                Spacer()
                if let vaultNote {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([vaultNote]) }
                    Button("Open in Obsidian") {
                        var uri = URLComponents()
                        uri.scheme = "obsidian"
                        uri.host = "open"
                        uri.queryItems = [URLQueryItem(name: "path", value: vaultNote.path)]
                        if let url = uri.url, !NSWorkspace.shared.open(url) { failure = "Obsidian could not open this note." }
                    }
                }
            }.frame(minHeight: 26)
        }.padding(20).frame(width: 870, height: 550)
        .interactiveDismissDisabled(busy)
        .onAppear { selected = referenceForCurrent?.id ?? rows.first?.id }
        .onChange(of: rows.map(\.id)) {
            if !rows.contains(where: { $0.id == selected }) { selected = rows.first?.id }
        }
        .onChange(of: selected) { vaultNote = nil }
        .sheet(item: $draft) { entry in
            PaperEditor(item: entry, records: papers, books: books) { updated in
                var list = papers
                if let i = list.firstIndex(where: { $0.id == updated.id }) { list[i] = updated }
                else { list.append(updated) }
                desk.references = list
                select(updated.id)
            }.themed()
        }
        .confirmationDialog("Delete the reference? Linked documents and vault notes will remain.", isPresented: $removing,
                            titleVisibility: .visible) {
            Button("Delete reference", role: .destructive) { desk.references?.removeAll { $0.id == selected } }
        }
        .alert("References", isPresented: Binding(get: { !failure.isEmpty }, set: { if !$0 { failure = "" } })) {
            Button("OK") { failure = "" }
        } message: { Text(failure) }
    }

    private func detail(_ item: Paper) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("@" + item.key).font(.system(.body, design: .monospaced)).textSelection(.enabled).lineLimit(1)
                Spacer()
                Button("Edit or link") { draft = item }.disabled(busy)
                Button { removing = true } label: { Image(systemName: "trash") }.help("Delete reference").disabled(busy)
            }
            Text(item.title).font(.title3.bold()).lineLimit(2).help(item.title)
            if let linked { Label(linked.title, systemImage: "paperclip").lineLimit(1).foregroundStyle(.secondary) }
            Picker("Style", selection: $style) {
                Text("APA").tag("apa")
                Text("MLA").tag("modern-language-association")
                Text("Chicago").tag("chicago-author-date")
                Text("IEEE").tag("ieee")
            }.pickerStyle(.segmented).labelsHidden()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let preview {
                        Text("In-text citation").font(.caption.bold()).foregroundStyle(.secondary)
                        Text(preview.inline ?? "").textSelection(.enabled)
                        Text("Bibliography").font(.caption.bold()).foregroundStyle(.secondary)
                        Text(preview.text).textSelection(.enabled).lineSpacing(4)
                    } else { ProgressView().controlSize(.small) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Copy citation") { copy(preview?.inline ?? "") }
                Button("Copy reference") { copy(preview?.text ?? "") }
                Spacer()
                Button("Copy key") { copy("@" + item.key) }
            }.disabled(preview == nil)
            Divider()
            HStack {
                Button("Export to Obsidian…") { sendToVault(item) }.disabled(preview == nil || busy)
                if let url = item.zoteroURL { Link("Show in Zotero", destination: url) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
        .task(id: PreviewID(paper: item, style: style)) {
            preview = nil
            do {
                let output = try await CitationEngine.format([item], as: style)
                if !Task.isCancelled { preview = output }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
    private struct PreviewID: Equatable { let paper: Paper; let style: String }
    private func select(_ id: UUID) { shelf = nil; filter = ""; selected = id }
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        status = "Copied to clipboard"
    }
    private func ingest(_ operation: @escaping () async throws -> [Paper]) {
        busy = true
        status = "Reading references…"
        Task {
            defer { busy = false }
            do {
                let items = try await operation()
                let count = desk.importReferences(items)
                if let first = items.first, let match = papers.first(where: { $0.matches(first) }) { select(match.id) }
                status = "\(count) imported · \(items.count - count) already present"
            } catch {
                status = ""
                failure = error is URLError ? "Start Zotero and enable its local API under Settings → Advanced, or import a file." : error.localizedDescription
            }
        }
    }
    private func loadFile() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = ["bib", "ris", "json"].compactMap { UTType(filenameExtension: $0) }
        guard picker.runModal() == .OK, let url = picker.url else { return }
        ingest { try await CitationEngine.parse(String(contentsOf: url, encoding: .utf8), format: url.pathExtension.lowercased()) }
    }
    private func export(_ items: [Paper], format: String, ext: String) {
        let picker = NSSavePanel()
        picker.nameFieldStringValue = "Bibliography." + ext
        guard picker.runModal() == .OK, let url = picker.url else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let output = try await CitationEngine.format(items, as: format)
                try output.text.write(to: url, atomically: true, encoding: .utf8)
                status = "Saved \(items.count) references to \(url.lastPathComponent)"
            } catch { failure = error.localizedDescription }
        }
    }
    private func sendToVault(_ item: Paper) {
        guard let preview else { return }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.prompt = "Choose vault"
        picker.message = "Export the citation, linked notes, annotations and bookmarks. Only the Ryzomatic section is replaced on updates."
        guard picker.runModal() == .OK, let folder = picker.url else { return }
        do {
            vaultNote = try Vault.write(item, book: linked, citation: preview.text, folder: folder)
            status = "Saved in \(folder.lastPathComponent)/Ryzomatic"
        } catch { failure = error.localizedDescription }
    }
}

private struct PaperEditor: View {
    @State var item: Paper
    let records: [Paper]
    let books: [Book]
    let save: (Paper) -> Void
    @Environment(\.dismiss) private var dismiss
    private var clean: Paper { var p = item; p.normalize(); return p }
    private var issue: String {
        let value = clean
        if value.title.isEmpty { return "Title required" }
        if !value.year.isEmpty && value.year.range(of: #"^[0-9]{4}$"#, options: .regularExpression) == nil { return "Enter a four-digit year" }
        let others = records.filter { $0.id != value.id }
        if others.contains(where: { $0.key.lowercased() == value.key.lowercased() }) { return "Citation key already used" }
        if value.book != nil && others.contains(where: { $0.book == value.book }) { return "Document already linked" }
        if !value.doi.isEmpty && others.contains(where: { $0.doi.lowercased() == value.doi.lowercased() }) { return "DOI already in library" }
        return ""
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Reference details").font(.title2.bold())
            Form {
                Picker("Document", selection: $item.book) {
                    Text("Unlinked").tag(UUID?.none)
                    ForEach(books) { book in Text(book.title).tag(Optional(book.id)) }
                }
                Picker("Type", selection: $item.kind) {
                    Text("Journal article").tag("article-journal")
                    Text("Book").tag("book")
                    Text("Book chapter").tag("chapter")
                    Text("Conference paper").tag("paper-conference")
                    Text("Thesis").tag("thesis")
                    Text("Report").tag("report")
                    Text("Web page").tag("webpage")
                }
                TextField("Title", text: $item.title, axis: .vertical).lineLimit(1...3)
                TextField("Authors", text: $item.authors, prompt: Text("Family, Given; Family, Given"))
                TextField("Year", text: $item.year)
                TextField("Journal or book", text: $item.container)
                TextField("Publisher", text: $item.publisher)
                TextField("Volume", text: $item.volume)
                TextField("Issue", text: $item.issue)
                TextField("Pages", text: $item.pages)
                TextField("DOI", text: $item.doi)
                TextField("URL", text: $item.url)
                TextField("Citation key", text: $item.key, prompt: Text(clean.key))
            }.textFieldStyle(.roundedBorder)
            HStack {
                Text(issue).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(clean); dismiss() }.disabled(!issue.isEmpty).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 550)
    }
}
