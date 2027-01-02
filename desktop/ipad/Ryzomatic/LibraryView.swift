import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    private enum Filter: Hashable {
        case all, favorites, queue, marked, shelf(UUID)
    }
    @ObservedObject var model: ReaderModel
    @State private var filter = Filter.all
    @State private var query = ""
    @State private var picking = false
    @State private var naming = false
    @State private var shelfName = ""
    @State private var removing: Book?

    private var visible: [Book] {
        model.books.filter { book in
            let included = switch filter {
            case .all: true
            case .favorites: model.desk.favorites.contains(book.id)
            case .queue: model.desk.queue.contains(book.id)
            case .marked: book.highlights?.isEmpty == false
            case .shelf(let id): model.desk.members(id).contains(book.id)
            }
            return included && (query.isEmpty || book.name.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        List(selection: $model.selected) {
            ForEach(visible) { book in
                HStack(alignment: .top) {
                    Image(systemName: book.ext == "pdf" ? "doc.richtext" : "doc.text").foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title).lineLimit(2)
                        Text("Page \(book.page + 1)" + (book.pageCount.map { " of \($0)" } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.desk.favorites.contains(book.id) {
                        Image(systemName: "star.fill").foregroundStyle(.orange).accessibilityLabel("Favorite")
                    }
                }
                .tag(book.id)
                .contextMenu { actions(book) }
                .swipeActions { Button("Remove", role: .destructive) { removing = book } }
            }
        }
        .searchable(text: $query, prompt: "Filter titles")
        .overlay { empty }
        .navigationTitle("Library")
        .safeAreaInset(edge: .bottom) {
            if !model.indexing.isEmpty {
                Text(model.indexing).font(.caption).foregroundStyle(.secondary).padding(8)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                filterMenu
                Button { picking = true } label: { Label("Import documents", systemImage: "plus") }
                    .disabled(model.phase != .ready || model.importing).keyboardShortcut("o")
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await model.add(urls) }
            case .failure(let error): model.problem = error.localizedDescription
            }
        }
        .alert("New collection", isPresented: $naming) {
            TextField("Name", text: $shelfName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let title = shelfName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty { model.desk.shelves.append(Shelf(title: title)) }
            }
        }
        .confirmationDialog("Remove this copy with its handwriting, highlights and notes? The original file will not change.",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { book in
            Button("Remove from library", role: .destructive) { model.remove(book.id) }
        }
    }

    @ViewBuilder private var empty: some View {
        if model.phase == .ready && visible.isEmpty {
            if model.books.isEmpty {
                VStack(spacing: 14) {
                    Text("No documents yet").font(.headline)
                    Button("Import a PDF") { picking = true }.buttonStyle(.borderedProminent)
                    Button("Try a sample document") { Task { await model.addSample() } }
                }.disabled(model.importing)
            } else { Text("No matching documents").foregroundStyle(.secondary) }
        }
    }
    private var filterMenu: some View {
        Menu {
            Picker("Show", selection: $filter) {
                Text("All documents").tag(Filter.all)
                Text("Favorites").tag(Filter.favorites)
                Text("Reading queue").tag(Filter.queue)
                Text("Highlighted").tag(Filter.marked)
                ForEach(model.desk.shelves) { Text($0.title).tag(Filter.shelf($0.id)) }
            }
            Divider()
            Button("New collection…") { shelfName = ""; naming = true }
            if case .shelf(let id) = filter {
                Button("Delete this collection", role: .destructive) {
                    filter = .all
                    model.desk.deleteShelf(id)
                }
            }
        } label: { Label("Filter library", systemImage: "line.3.horizontal.decrease.circle") }
    }
    @ViewBuilder private func actions(_ book: Book) -> some View {
        Button(model.desk.favorites.contains(book.id) ? "Remove favorite" : "Add to favorites") {
            model.desk.favorites.formSymmetricDifference([book.id])
        }
        Button(model.desk.queue.contains(book.id) ? "Remove from reading queue" : "Add to reading queue") {
            model.desk.queue.formSymmetricDifference([book.id])
        }
        Menu("Collections") {
            ForEach(model.desk.shelves) { shelf in
                Toggle(shelf.title, isOn: Binding(get: { shelf.members.contains(book.id) }, set: { _ in
                    if let i = model.desk.shelves.firstIndex(where: { $0.id == shelf.id }) {
                        model.desk.shelves[i].members.formSymmetricDifference([book.id])
                    }
                }))
            }
            Button("New collection…") { shelfName = ""; naming = true }
        }
        Button("Remove from library", role: .destructive) { removing = book }
    }
}
