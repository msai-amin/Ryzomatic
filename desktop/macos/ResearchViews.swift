import SwiftUI
import PDFKit

enum DeskCommand: String, CaseIterable {
    case writer = "Writer"
    case paper = "PDF Studio · Evidence, chapters, comparison and export"
    case visualize = "Visualize · Formulas, Manim and word frequencies"
    case lab = "Research Lab · Agent, deep reading, audio and memory"
    case projects = "Projects · Screen, write and verify"
    case reviews = "Review Studio · Synthesis and literature reviews"
    case models = "Model manager"
    case references = "References and bibliography"
    case ask = "Ask sources", search = "Search library", graph = "Knowledge graph"
    case marks = "Annotations", notes = "Document notes", listening = "Listening bookmarks"
    case reading = "Toggle accessible reading", add = "Import documents"

    var name: String { rawValue.components(separatedBy:" · ").first ?? rawValue }
    var icon: String {
        switch self {
        case .writer: "square.and.pencil"
        case .paper: "doc.text.magnifyingglass"
        case .visualize: "function"
        case .lab: "books.vertical"
        case .projects: "folder.badge.plus"
        case .reviews: "text.book.closed"
        case .models: "cpu"
        case .references: "text.quote"
        case .ask: "bubble.left.and.bubble.right"
        case .search: "magnifyingglass"
        case .graph: "point.3.connected.trianglepath.dotted"
        case .marks: "highlighter"
        case .notes: "note.text"
        case .listening: "headphones"
        case .reading: "textformat.size"
        case .add: "plus.circle"
        }
    }
}

struct JumpPalette: View {
    let books: [Book]
    let shelves: [Shelf]
    let run: (DeskCommand) -> Void
    let open: (Book) -> Void
    let browse: (Shelf) -> Void
    @State private var query = ""
    @State private var selected: String?
    @Environment(\.dismiss) private var dismiss
    private struct Entry: Identifiable {
        let id: String
        let title: String
        let icon: String
        let action: () -> Void
    }
    private var entries: [Entry] {
        var result = DeskCommand.allCases.filter {
            $0 == .references ? Offline.available : (!books.isEmpty || [.writer,.add,.models,.paper].contains($0))
        }.map { command in
            Entry(id: command.rawValue, title: command.rawValue, icon: command.icon) { run(command) }
        }
        result += shelves.map { item in
            Entry(id: item.id.uuidString, title: item.title, icon: "folder") { browse(item) }
        }
        result += books.map { item in
            Entry(id: item.id.uuidString, title: item.title, icon: "doc.text") { open(item) }
        }
        return result.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
    }
    private func execute(_ item: Entry?) {
        guard let item else { return }
        dismiss()
        DispatchQueue.main.async { item.action() }
    }
    var body: some View {
        let items = entries
        VStack {
            TextField("Commands, collections and documents", text: $query)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .onSubmit { execute(items.first { $0.id == selected } ?? items.first) }
            List(items, selection: $selected) { item in
                Button { execute(item) } label: {
                    Label(item.title, systemImage: item.icon).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).tag(item.id)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Open") { execute(items.first { $0.id == selected } ?? items.first) }
                    .disabled(items.isEmpty).keyboardShortcut(.defaultAction)
            }
        }.padding().frame(width: 510, height: 400)
    }
}

struct HighlightEditor: View {
    @State var item: Highlight
    let save: (Highlight) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Annotation · Page \(item.source.page + 1)").font(.headline)
                Spacer()
                ForEach(Ink.allCases, id: \.self) { ink in
                    Button { item.ink = ink } label: {
                        Circle().fill(Color(nsColor: ink.color)).frame(width: 22, height: 22)
                            .overlay { if item.ink == ink { Image(systemName: "checkmark").bold().foregroundStyle(.black) } }
                    }.buttonStyle(.plain).help(ink.rawValue.capitalized).accessibilityLabel(ink.rawValue)
                }
            }
            ScrollView {
                Text(item.source.quote).textSelection(.enabled).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 90).padding(10).background(Color(nsColor: item.ink.color).opacity(0.16))
            Text("Comment").font(.callout.bold())
            TextEditor(text: $item.note).font(.body).frame(height: 88)
            TextField("Tags, separated by commas", text: $item.tags).textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(item); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 510)
    }
}

struct AnnotationPanel: View {
    let books: [Book]
    let selected: UUID?
    let create: () -> Void
    let edit: (Highlight) -> Void
    let remove: (Highlight) -> Void
    let jump: (Evidence) -> Void
    let report: (String) -> Void
    @State private var all = false
    @State private var filter: Ink?
    @State private var query = ""

    private var visible: [Highlight] {
        books.filter { all || $0.id == selected }.flatMap { book in
            (book.highlights ?? []).filter { mark in
                (filter == nil || filter == mark.ink) && (query.isEmpty ||
                    [book.title, mark.source.quote, mark.note, mark.tags].contains { $0.localizedCaseInsensitiveContains(query) })
            }
        }
    }
    private func title(_ item: Highlight) -> String {
        books.first { $0.id == item.source.book }?.title ?? "Document"
    }
    var body: some View {
        let items = visible
        HStack {
            Picker("Annotations", selection: $all) {
                Text("Document").tag(false)
                Text("Library").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            Button(action: create) { Image(systemName: "highlighter") }
                .disabled(selected == nil).help("Annotate selection or page")
            Button { export(items) } label: { Image(systemName: "square.and.arrow.up") }
                .disabled(items.isEmpty).help("Export visible annotations as Markdown")
        }
        HStack {
            TextField("Search quotes, notes or tags", text: $query).textFieldStyle(.roundedBorder)
            Menu {
                Button("All colors") { filter = nil }
                ForEach(Ink.allCases, id: \.self) { ink in
                    Button(ink.rawValue.capitalized) { filter = ink }
                }
            } label: {
                Image(systemName: "circle.fill").foregroundStyle(filter.map { Color(nsColor: $0.color) } ?? .secondary)
            }.menuStyle(.borderlessButton).fixedSize().help("Filter by color")
        }
        List(items) { item in
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Circle().fill(Color(nsColor: item.ink.color)).frame(width: 10, height: 10)
                    Text(title(item)).lineLimit(1).font(.callout.bold())
                    Spacer()
                    Text("p. \(item.source.page + 1)").foregroundStyle(.secondary)
                    Menu {
                        Button("Edit") { edit(item) }
                        Button("Copy quote") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(item.source.quote, forType: .string)
                        }
                        Button("Delete annotation", role: .destructive) { remove(item) }
                    } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).fixedSize().help("Annotation options")
                }
                Button { jump(item.source) } label: {
                    Text(item.source.quote).lineLimit(4).multilineTextAlignment(.leading)
                        .padding(.leading, 8).overlay(alignment: .leading) {
                            Rectangle().fill(Color(nsColor: item.ink.color)).frame(width: 3)
                        }
                }.buttonStyle(.plain).help("Open highlighted passage")
                if !item.note.isEmpty { Text(item.note).textSelection(.enabled).foregroundStyle(.secondary) }
                if !item.tags.isEmpty { Label(item.tags, systemImage: "tag").font(.caption).foregroundStyle(.tint) }
            }.padding(.vertical, 6)
        }.listStyle(.plain).overlay {
            if items.isEmpty { Text("No annotations").foregroundStyle(.secondary) }
        }
    }
    private func export(_ items: [Highlight]) {
        let picker = NSSavePanel()
        picker.nameFieldStringValue = "Annotations.md"
        guard picker.runModal() == .OK, let url = picker.url else { return }
        let text = items.map { $0.markdown(title: title($0)) }.joined(separator: "\n")
        do { try text.write(to: url, atomically: true, encoding: .utf8) }
        catch { report(error.localizedDescription) }
    }
}

struct FindingsView: View {
    let findings: [Finding]
    let books: [Book]
    let busy: Bool
    let jump: (Evidence) -> Void
    let remove: (UUID) -> Void
    let speak: (String) -> Void
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(findings) { finding in
                        HStack {
                            Text(finding.scope).lineLimit(1).font(.caption.bold()).foregroundStyle(.tint)
                            Spacer()
                            Button { speak(finding.displayedAnswer) } label: { Image(systemName: "speaker.wave.2") }.help("Read answer")
                            Button { remove(finding.id) } label: { Image(systemName: "trash") }.help("Remove answer")
                        }.buttonStyle(.borderless)
                        Text(finding.question).font(.headline).textSelection(.enabled)
                        Text(finding.indicator).font(.caption.bold()).foregroundStyle(.secondary)
                        if let checks = finding.checks {
                            ForEach(checks.indices,id: \.self) { i in
                                let check = checks[i]
                                if let category = check.category {
                                    Text(category + " · " + check.reason)
                                        .font(.callout).foregroundStyle(check.accepted ? Color.secondary : .orange)
                                        .textSelection(.enabled)
                                    if let supporting=check.corroboratingSources {
                                        ForEach(supporting.indices,id: \.self) { n in
                                            let source=supporting[n]
                                            let title=books.first { $0.id==source.book }?.title ?? "Unavailable"
                                            Button("Also supported by \(title) · p. \(source.page+1)") { jump(source) }
                                                .buttonStyle(.link)
                                        }
                                    }
                                    if let links=check.comparisonLinks {
                                        ForEach(links.indices,id:\.self) { n in
                                            let link=links[n]
                                            let title=books.first { $0.id==link.result.book }?.title ?? "Unavailable"
                                            DisclosureGroup("\(check.comparison == nil ? "Review" : "Evidence"): \(title) · p. \(link.result.page+1)") {
                                                Button("Result · p. \(link.result.page+1)") { jump(link.result) }
                                                ForEach(link.definitions.indices,id:\.self) { j in
                                                    let source=link.definitions[j]
                                                    Button("Definition · p. \(source.page+1)") { jump(source) }
                                                }
                                            }.buttonStyle(.link)
                                        }
                                    }
                                    ForEach([check.reconstruction,check.cohort,check.statistics,check.studyScope].compactMap { $0 },id:\.kind) { record in
                                        let label=record.kind == check.studyScope?.kind ? "Study scope" :
                                            record.kind == .statistics ? "Reported estimates" :
                                            record.kind == .cohort || record.kind == .collective ? "Study comparison" : "Evidence for review"
                                        DisclosureGroup("\(label): \(record.endpoint)") {
                                            VStack(alignment:.leading,spacing:6) {
                                                Text(record.kind.limitation).foregroundStyle(.secondary)
                                                ForEach(record.fields.indices,id:\.self) { j in
                                                    let field=record.fields[j]
                                                    Text("\(field.label): \(field.value)").textSelection(.enabled)
                                                }
                                                ForEach(record.anchors.indices,id:\.self) { j in
                                                    let anchor=record.anchors[j]
                                                    let title=books.first { $0.id==anchor.source.book }?.title ?? "Unavailable"
                                                    Button("\(anchor.role): \(title) · p. \(anchor.source.page+1)") {
                                                        jump(anchor.source)
                                                    }.buttonStyle(.link)
                                                }
                                            }
                                        }
                                    }
                                    if let review = check.reviewSources {
                                        ForEach(review.indices, id: \.self) { n in
                                            let passage = review[n]
                                            let title = books.first { $0.id == passage.book }?.title ?? "Unavailable"
                                            Button("Review \(title) · p. \(passage.page + 1)") { jump(passage) }
                                                .buttonStyle(.link)
                                        }
                                    }
                                }
                            }
                        }
                        Text(finding.displayedAnswer).lineSpacing(3).textSelection(.enabled)
                        if let checks = finding.checks, checks.contains(where: { $0.accepted }) {
                            DisclosureGroup("Extended evidence") {
                                ForEach(Array(finding.sources.enumerated()), id: \.offset) { n, source in
                                    Text("[\(n+1)] " + Integrity.section(source.quote) + " · p. \(source.page+1)").bold()
                                    Text(source.quote).textSelection(.enabled)
                                }
                            }
                        }
                        ForEach(Array(finding.sources.enumerated()), id: \.offset) { n, source in
                            let title = books.first { $0.id == source.book }?.title ?? "Unavailable"
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(source.quote).textSelection(.enabled).font(.callout).lineSpacing(2)
                                    Button("Open passage") { jump(source) }
                                }.padding(.vertical, 5)
                            } label: {
                                Button { jump(source) } label: {
                                    Text("[\(n + 1)] \(title) · p. \(source.page + 1)" + (source.scanned ? " · OCR" : ""))
                                        .lineLimit(2).multilineTextAlignment(.leading)
                                }.buttonStyle(.link)
                            }
                        }
                        Divider().id(finding.id)
                    }
                    if busy { ProgressView().controlSize(.small) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.onChange(of: findings.last?.id, initial: true) {
                if let id = findings.last?.id { proxy.scrollTo(id, anchor: .bottom) }
            }.overlay {
                if findings.isEmpty && !busy {
                    VStack(spacing: 8) {
                        Image(systemName: "text.book.closed").font(.title)
                        Text("Library research").font(.headline)
                        Text("\(books.count) local documents").font(.callout)
                    }.foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct ReferencePane: View {
    let title: String
    let document: PDFDocument
    let citation: (Int) -> String
    let close: () -> Void
    @State private var pdf = PDFView()
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).lineLimit(1).font(.headline)
                Spacer()
                Button { pdf.zoomOut(nil) } label: { Image(systemName: "minus.magnifyingglass") }.help("Zoom out")
                Button { pdf.zoomIn(nil) } label: { Image(systemName: "plus.magnifyingglass") }.help("Zoom in")
                Button(action: close) { Image(systemName: "xmark") }.help("Close comparison")
            }.buttonStyle(.borderless).padding(12)
            Divider()
            Pages(view:pdf) { menu,target in
                menu.citations(target,marker:citation(target.index))
                menu.command("Close Comparison","xmark",action:close)
            }.onAppear { pdf.document = document }
        }.frame(minWidth: 260)
    }
}
