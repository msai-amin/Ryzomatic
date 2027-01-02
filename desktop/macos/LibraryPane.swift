import SwiftUI

enum LibraryFilter: Hashable {
    case all, favorites, queue, marked, shelf(UUID)

    func includes(_ book: Book, in desk: Workspace) -> Bool {
        switch self {
        case .all: true
        case .favorites: desk.favorites.contains(book.id)
        case .queue: desk.queue.contains(book.id)
        case .marked: book.highlights?.isEmpty == false
        case .shelf(let id): desk.members(id).contains(book.id)
        }
    }
    func label(_ desk: Workspace) -> String {
        switch self {
        case .all: "All documents"
        case .favorites: "Favorites"
        case .queue: "Reading queue"
        case .marked: "Annotated"
        case .shelf(let id): desk.shelves.first { $0.id == id }?.title ?? "Collection"
        }
    }
}

struct LibraryPane: View {
    let books: [Book]
    @Binding var selected: UUID?
    @Binding var desk: Workspace
    @Binding var filter: LibraryFilter
    @Binding var query: String
    let progress: String
    let ready: Bool
    let tools: (DeskCommand) -> Void
    let add: () -> Void
    let explore: (Bool) -> Void
    let compare: (Book) -> Void
    let remove: () -> Void
    @State private var draft: Shelf?
    @State private var deleting: Shelf?

    private var visible: [Book] {
        books.filter { filter.includes($0, in: desk) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }
    }
    private func row(_ option: LibraryFilter, _ icon: String, _ count: Int) -> some View {
        Button {
            filter = option
            query = ""
        } label: {
            HStack {
                Label(option.label(desk), systemImage: icon).lineLimit(1)
                Spacer()
                Text("\(count)").monospacedDigit().font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 8).frame(height: 27)
                .background(filter == option ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func folders(_ parent: UUID?, depth: Int) -> AnyView {
        guard depth <= desk.shelves.count else { return AnyView(EmptyView()) }
        return AnyView(ForEach(desk.shelves.filter { $0.parent == parent }) { shelf in
            row(.shelf(shelf.id), "folder", desk.members(shelf.id).count)
                .padding(.leading, CGFloat(min(depth, 4)) * 10)
                .contextMenu {
                    Button("New subcollection") { draft = Shelf(title: "", parent: shelf.id) }
                    Button("Rename or edit members") { draft = shelf }
                    Button("Delete collection", role: .destructive) { deleting = shelf }
                }
            if desk.shelves.contains(where: { $0.parent == shelf.id }) { folders(shelf.id, depth: depth + 1) }
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("Ryzomatic", systemImage: "point.3.connected.trianglepath.dotted").font(.title3.bold())
                Spacer()
                Button(action: add) { Image(systemName: "plus.circle.fill").font(.title2) }
                    .buttonStyle(.plain).foregroundStyle(.tint).keyboardShortcut("o").help("Import documents").disabled(!ready)
            }.padding(.horizontal, 12)
            HStack {
                Button { explore(false) } label: { Label("Search", systemImage: "magnifyingglass") }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button { explore(true) } label: { Label("Graph", systemImage: "point.3.connected.trianglepath.dotted") }
            }.controlSize(.small).disabled(books.isEmpty).padding(.horizontal, 12)
            Menu {
                Section("Write and research") {
                    ForEach([DeskCommand.writer,.projects,.lab,.reviews,.references],id:\.self) { command in
                        Button(command.name,systemImage:command.icon) { tools(command) }
                    }
                }
                Section("Document") {
                    ForEach([DeskCommand.visualize,.paper,.ask,.notes,.marks,.listening],id:\.self) { command in
                        Button(command.name,systemImage:command.icon) { tools(command) }
                    }
                }.disabled(selected == nil)
                Button(DeskCommand.models.name,systemImage:DeskCommand.models.icon) { tools(.models) }
            } label: { Label("Workspace", systemImage: "rectangle.3.group") }
            .disabled(!ready).padding(.horizontal, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    row(.all, "books.vertical", books.count)
                    row(.favorites, "star", desk.favorites.count)
                    row(.queue, "text.badge.clock", desk.queue.count)
                    row(.marked, "highlighter", books.filter { $0.highlights?.isEmpty == false }.count)
                    HStack {
                        Text("Collections").font(.callout.bold()).foregroundStyle(.secondary)
                        Spacer()
                        Button { draft = Shelf(title: "") } label: { Image(systemName: "folder.badge.plus") }
                            .help("New collection").disabled(!ready)
                    }.padding(8).buttonStyle(.borderless)
                    folders(nil, depth: 0)
                }.padding(.horizontal, 6)
            }.frame(maxHeight: 228)
            Divider()
            TextField("Filter titles", text: $query).textFieldStyle(.roundedBorder).padding(.horizontal, 10)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(visible) { book in
                            Button { selected = book.id } label: {
                                HStack(alignment: .top) {
                                    Image(systemName: book.ext == "pdf" ? "doc.richtext" : "doc.text")
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(book.title).fontWeight(.medium).lineLimit(2)
                                        Text("\(book.ext.uppercased())  ·  p. \(book.page + 1)" + (book.pageCount.map { " / \($0)" } ?? ""))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if desk.favorites.contains(book.id) { Image(systemName: "star.fill").foregroundStyle(.orange) }
                                }.padding(.vertical, 3).help(book.name).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).padding(6)
                            .background(selected == book.id ? Color.accentColor.opacity(0.2) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                            .accessibilityAddTraits(selected == book.id ? .isSelected : [])
                            .id(book.id)
                            .contextMenu { bookActions(book) }
                        }
                    }.padding(6)
                }
                .focusable()
                .onMoveCommand { direction in
                    let rows = visible
                    guard !rows.isEmpty, direction == .up || direction == .down else { return }
                    let index = rows.firstIndex { $0.id == selected } ?? -1
                    selected = rows[max(0, min(rows.count - 1, index + (direction == .down ? 1 : -1)))].id
                }
                .onChange(of: selected) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }.overlay {
                if visible.isEmpty {
                    if books.isEmpty { Button("Import document", action: add).disabled(!ready) }
                    else { Text("No matching documents").foregroundStyle(.secondary) }
                }
            }
            HStack {
                Text(progress.isEmpty ? "\(visible.count) documents" : progress).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let current = books.first(where: { $0.id == selected }) {
                    Menu { bookActions(current) } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton).fixedSize().help("Document actions")
                }
            }.padding(.horizontal, 12).padding(.bottom, 10)
        }.padding(.top, 10)
        .sheet(item: $draft) { item in
            ShelfEditor(item: item, books: books, existing: desk.shelves) { value in
                if let i = desk.shelves.firstIndex(where: { $0.id == value.id }) { desk.shelves[i] = value }
                else { desk.shelves.append(value) }
                filter = .shelf(value.id)
                query = ""
            }.themed()
        }
        .confirmationDialog("Delete this collection? Documents and subcollections will be kept.",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting) { shelf in
            Button("Delete collection", role: .destructive) {
                if filter == .shelf(shelf.id) { filter = .all }
                desk.deleteShelf(shelf.id)
            }
        }
    }
    @ViewBuilder private func bookActions(_ book: Book) -> some View {
        Button(desk.favorites.contains(book.id) ? "Remove favorite" : "Add to favorites") {
            desk.favorites.formSymmetricDifference([book.id])
        }
        Button(desk.queue.contains(book.id) ? "Remove from queue" : "Add to reading queue") {
            desk.queue.formSymmetricDifference([book.id])
        }
        Menu("Collections") {
            Button("New collection…") { draft = Shelf(title: "", members: [book.id]) }
            ForEach(desk.shelves) { item in
                Toggle(item.title, isOn: Binding(get: { item.members.contains(book.id) }, set: { _ in
                    if let i = desk.shelves.firstIndex(where: { $0.id == item.id }) {
                        desk.shelves[i].members.formSymmetricDifference([book.id])
                    }
                }))
            }
        }
        Button("Compare alongside") { compare(book) }.disabled(book.id == selected || selected == nil)
        Divider()
        Button("Remove from library", role: .destructive) { selected = book.id; remove() }
    }
}

private struct ShelfEditor: View {
    @State var item: Shelf
    let books: [Book]
    let existing: [Shelf]
    let save: (Shelf) -> Void
    @Environment(\.dismiss) private var dismiss
    private var clean: String { item.title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { existing.contains { $0.id != item.id && $0.title.localizedCaseInsensitiveCompare(clean) == .orderedSame } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Research collection").font(.title2.bold())
            TextField("Collection name", text: $item.title).textFieldStyle(.roundedBorder)
            if duplicate { Text("Name already in use").foregroundStyle(.orange) }
            List(books) { book in
                Toggle(book.title, isOn: Binding(get: { item.members.contains(book.id) },
                    set: { _ in item.members.formSymmetricDifference([book.id]) }))
            }
            HStack {
                Text("\(item.members.count) selected").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { item.title = clean; save(item); dismiss() }
                    .keyboardShortcut(.defaultAction).disabled(clean.isEmpty || duplicate)
            }
        }.padding(20).frame(width: 440, height: 410)
    }
}
