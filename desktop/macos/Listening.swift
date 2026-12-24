import SwiftUI

struct BookmarkList: View {
    let marks: [ListeningMark]
    let play: (ListeningMark) -> Void
    let update: ([ListeningMark]) -> Void
    @State private var editing: UUID?
    @State private var title = ""

    var body: some View {
        List(marks) { mark in
            HStack {
                Button { play(mark) } label: {
                    HStack {
                        Image(systemName: "play.circle.fill").foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(mark.title).lineLimit(2).multilineTextAlignment(.leading)
                            Text("Page \(mark.page + 1)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.buttonStyle(.plain).help("Play from bookmark")
                Spacer()
                Menu {
                    Button("Rename") { title = mark.title; editing = mark.id }
                    Button("Delete", role: .destructive) { update(marks.filter { $0.id != mark.id }) }
                } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Bookmark options")
            }.padding(.vertical, 4)
        }.listStyle(.plain)
        .overlay { if marks.isEmpty { Text("No bookmarks yet").foregroundStyle(.secondary) } }
        .alert("Rename bookmark", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Name", text: $title)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                var copy = marks
                guard let i = copy.firstIndex(where: { $0.id == editing }) else { return }
                copy[i].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                update(copy)
            }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

struct DictionaryEditor: View {
    @State var entries: [String:String]
    let save: ([String:String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var filter = ""
    @State private var term = ""
    @State private var reading = ""
    @State private var editing: String?
    private var key: String { term.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var value: String { reading.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { entries[key] != nil && key != editing }

    private func reset() { term = ""; reading = ""; editing = nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pronunciation dictionary").font(.title2.bold())
            HStack {
                TextField("Term or phrase", text: $term)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                TextField("Pronounce as", text: $reading)
                Button(editing == nil ? "Add" : "Update") {
                    if let editing { entries.removeValue(forKey: editing) }
                    entries[key] = value
                    reset()
                }.disabled(duplicate || key.isEmpty || value.isEmpty || key.count > 120 || value.count > 160)
                if editing != nil || !term.isEmpty || !reading.isEmpty {
                    Button(action: reset) { Image(systemName: "xmark") }.help("Clear entry")
                }
            }.textFieldStyle(.roundedBorder)
            if duplicate { Text("This term already exists.").foregroundStyle(.orange) }
            TextField("Filter pronunciations", text: $filter).textFieldStyle(.roundedBorder)
            List(entries.keys.sorted().filter { filter.isEmpty || $0.localizedCaseInsensitiveContains(filter) || entries[$0]?.localizedCaseInsensitiveContains(filter) == true }, id: \.self) { word in
                HStack {
                    Text(word).frame(maxWidth: .infinity, alignment: .leading)
                    Text(entries[word] ?? "").frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.secondary)
                    Button {
                        editing = word
                        term = word
                        reading = entries[word] ?? ""
                    } label: { Image(systemName: "pencil") }.help("Edit pronunciation")
                    Button {
                        entries.removeValue(forKey: word)
                        if editing == word { reset() }
                    } label: { Image(systemName: "trash") }.help("Delete pronunciation")
                }.buttonStyle(.borderless).padding(.vertical, 4)
            }
            HStack {
                Text("Case-sensitive · All documents").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(entries); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(!term.isEmpty || !reading.isEmpty || editing != nil)
            }
        }.padding(20).frame(width: 570, height: 420)
    }
}
