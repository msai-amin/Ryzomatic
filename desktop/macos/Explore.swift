import SwiftUI

struct Explore: View {
    let engine: Research
    let books: [Book]
    let progress: String
    let revision: Int
    let navigate: (UUID, Int) -> Void
    @State var graph: Bool
    @State var focus: UUID
    @State private var query = ""
    @State private var hits: [Hit] = []
    @State private var edges: [Connection] = []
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
            if graph { network } else { results }
        }
        .padding(22).frame(width: 825, height: 545)
        .task { semantic = await engine.semantic }
        .task(id: "\(graph):\(focus):\(revision):\(query)") {
            pending = true
            if graph {
                let value = await engine.links(focus)
                guard !Task.isCancelled else { return }
                edges = value
            } else {
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                let value = await engine.search(query)
                guard !Task.isCancelled else { return }
                hits = value
            }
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
    private var network: some View {
        VStack {
            HStack {
                Picker("Focus", selection: $focus) {
                    ForEach(books) { book in Text(book.title).tag(book.id) }
                }
                Button("Open document") { navigate(focus, 0); dismiss() }
            }
            if pending { Spacer(); ProgressView(); Spacer() }
            else if edges.isEmpty { ContentUnavailableView("No related documents yet", systemImage: "point.3.connected.trianglepath.dotted") }
            else {
                HStack {
                    GeometryReader { geo in
                        let cx = geo.size.width / 2, cy = geo.size.height / 2
                        let neighbors = Array(edges.prefix(8))
                        ZStack {
                            ForEach(Array(neighbors.enumerated()), id: \.element.id) { n, edge in
                                let angle = Double(n) * 2 * .pi / Double(neighbors.count)
                                let x = cx + (cx - 60) * cos(angle)
                                let y = cy + (cy - 36) * sin(angle)
                                Path { path in
                                    path.move(to: CGPoint(x: cx, y: cy))
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }.stroke(.secondary.opacity(0.5), lineWidth: CGFloat(max(1, edge.score * 3)))
                                Button { focus = edge.id } label: {
                                    Text(title(edge.id)).lineLimit(2).frame(width: 94, height: 38)
                                }.buttonStyle(.bordered).position(x: x, y: y).help(title(edge.id))
                            }
                            Text(title(focus)).bold().lineLimit(3).multilineTextAlignment(.center)
                                .frame(width: 110).padding(10).background(.tint, in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(.white).position(x: cx, y: cy)
                        }
                    }
                    Divider()
                    List(edges) { edge in
                        Button { focus = edge.id } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title(edge.id)).bold().lineLimit(2)
                                Text(edge.terms.isEmpty ? "Semantic similarity" : edge.terms.joined(separator: " · "))
                                    .foregroundStyle(.secondary).font(.caption)
                            }.multilineTextAlignment(.leading).padding(.vertical, 6)
                        }.buttonStyle(.plain)
                    }.frame(width: 235).listStyle(.plain)
                }
            }
        }
    }
}
