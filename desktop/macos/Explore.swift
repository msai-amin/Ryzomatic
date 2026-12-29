import SwiftUI

struct Explore: View {
    @Binding var desk: Workspace
    let engine: Research
    let books: [Book]
    let progress: String
    let revision: Int
    let navigate: (UUID, Int) -> Void
    let papers: [Paper]
    let reveal: (Evidence) -> Void
    @State var graph: Bool
    @State var focus: UUID
    @State private var query = ""
    @State private var hits: [Hit] = []
    @State private var semantic = true
    @State private var pending = false
    @Environment(\.dismiss) private var dismiss

    private func title(_ id: UUID) -> String { books.first { $0.id == id }?.title ?? "Document" }
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Picker("Explore", selection: $graph) {
                    Text("Library search").tag(false)
                    Text("Knowledge graph").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 310)
                Spacer()
                if !progress.isEmpty { Text(progress).foregroundStyle(.secondary).lineLimit(1) }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if !semantic { Text("English embeddings unavailable. Using keyword matching.").foregroundStyle(.orange) }
            if graph {
                NetworkView(desk: $desk, engine: engine, books: books, papers: papers, revision: revision,
                            navigate: navigate, reveal: reveal, center: Knowledge.document(focus))
            } else { results }
        }
        .padding(18).frame(width: 950, height: 570)
        .task { semantic = await engine.semantic }
        .task(id: "\(graph):\(focus):\(revision):\(query)") {
            guard !graph else { return }
            pending = true
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                let value = await engine.search(query)
                guard !Task.isCancelled else { return }
                hits = value
            pending = false
        }
    }
    private var results: some View {
        VStack {
            TextField("Search ideas or phrases across all documents", text: $query)
                .textFieldStyle(.roundedBorder).controlSize(.large)
            if pending {
                Spacer(); ProgressView(); Spacer()
            } else if hits.isEmpty {
                ContentUnavailableView(query.isEmpty ? "Search \(books.count) documents" : "No matching passages", systemImage: "text.magnifyingglass")
            } else {
                List(hits) { hit in
                    Button { navigate(hit.book, hit.page); dismiss() } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(title(hit.book)).bold().lineLimit(1)
                                Spacer()
                                if hit.scanned { Text("OCR").foregroundStyle(.tint) }
                                Text("Page \(hit.page + 1)").monospacedDigit()
                            }
                            Text(hit.excerpt).lineLimit(3).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }.padding(.vertical, 6).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.listStyle(.plain)
            }
        }
    }
}
