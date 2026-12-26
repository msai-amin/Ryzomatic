import SwiftUI

struct PanelView: View {
    @ObservedObject var model: ReaderModel
    @State private var query = ""
    @State private var everywhere = false
    @State private var hits: [Hit]?
    @State private var editing: Highlight?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Panel", selection: $model.panel) {
                ForEach(ReaderModel.Panel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).padding()
            switch model.panel {
            case .marks: marks
            case .notes: notes
            case .search: search
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .sheet(item: $editing) { HighlightNote(mark: $0, save: model.update) }
    }

    private var marks: some View {
        List(model.book?.highlights ?? []) { mark in
            Button { model.reveal(mark.source) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(mark.source.quote).lineLimit(4)
                        .padding(.leading, 9)
                        .overlay(alignment: .leading) { Rectangle().fill(Color(uiColor: mark.ink.color)).frame(width: 3) }
                    if !mark.note.isEmpty { Text(mark.note).foregroundStyle(.secondary) }
                    Text("Page \(mark.source.page + 1)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(.primary)
            .swipeActions {
                Button("Delete", role: .destructive) { model.removeMark(mark.id) }
                Button("Note") { editing = mark }
            }
            .contextMenu {
                Button("Edit note") { editing = mark }
                Button("Copy quote") { UIPasteboard.general.string = mark.source.quote }
                Button("Delete highlight", role: .destructive) { model.removeMark(mark.id) }
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.book?.highlights?.isEmpty != false {
                ContentUnavailableView("No highlights", systemImage: "highlighter",
                                       description: Text("Select text, then tap the highlighter."))
            }
        }
    }

    @ViewBuilder private var notes: some View {
        if let book = model.book {
            TextEditor(text: Binding(get: { model.book?.notes ?? "" }, set: model.setNotes))
                .scrollContentBackground(.hidden).padding(.horizontal)
                .accessibilityLabel("Notes for \(book.title)").id(book.id)
        } else { ContentUnavailableView("Open a document to take notes", systemImage: "note.text") }
    }

    private var search: some View {
        VStack {
            TextField("Search text", text: $query).textFieldStyle(.roundedBorder).submitLabel(.search)
            Toggle("Whole library", isOn: $everywhere)
            List(hits ?? []) { hit in
                Button {
                    model.reveal(Evidence(book: hit.book, page: hit.page, quote: hit.excerpt, scanned: hit.scanned))
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hit.excerpt).lineLimit(4)
                        Text((model.books.first { $0.id == hit.book }?.title ?? "") + " · page \(hit.page + 1)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.foregroundStyle(.primary)
            }
            .listStyle(.plain)
            .overlay {
                if hits?.isEmpty == true {
                    ContentUnavailableView("No results", systemImage: "magnifyingglass",
                                           description: Text(model.indexing.isEmpty ? "Try other words." : "Some documents are still being indexed."))
                }
            }
        }
        .padding(.horizontal)
        .task(id: "\(query)|\(everywhere)|\(model.selected?.uuidString ?? "")|\(model.indexing)") {
            guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { hits = nil; return }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            let found = await model.search(query, everywhere: everywhere)
            if !Task.isCancelled { hits = found }
        }
    }
}

private struct HighlightNote: View {
    @State var mark: Highlight
    let save: (Highlight) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Highlighted text") { Text(mark.source.quote).textSelection(.enabled) }
                Picker("Color", selection: $mark.ink) {
                    ForEach(Ink.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                TextField("Note", text: $mark.note, axis: .vertical).lineLimit(3...)
                TextField("Tags, separated by commas", text: $mark.tags)
            }
            .navigationTitle("Page \(mark.source.page + 1)").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(mark); dismiss() } }
            }
        }
    }
}
