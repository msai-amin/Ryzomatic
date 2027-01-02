import SwiftUI

private extension NodeKind {
    var tint: Color {
        switch self {
        case .document: .teal
        case .author: .indigo
        case .concept: .orange
        case .annotation: .pink
        case .reference: .blue
        case .cluster: .green
        }
    }
    var symbol: String {
        switch self {
        case .document: "doc.text"
        case .author: "person"
        case .concept: "number"
        case .annotation: "highlighter"
        case .reference: "text.quote"
        case .cluster: "circle.grid.2x2"
        }
    }
}

struct NetworkView: View {
    @Binding var desk: Workspace
    @State private var target = ""
    @State private var relation = ""
    @State private var showLinks = false
    private var links: [Lab.Link] { desk.lab?.links ?? [] }
    let engine: Research
    let books: [Book]
    let papers: [Paper]
    let revision: Int
    let navigate: (UUID, Int) -> Void
    let reveal: (Evidence) -> Void
    @State var center: String
    @State private var graph = Knowledge()
    @State private var similar: [Connection] = []
    @State private var history: [String] = []
    @State private var filter: NodeKind?
    @State private var query = ""
    @State private var global = false
    @State private var scale = 1.0
    @State private var pan = CGSize.zero
    @State private var positions: [String:CGSize] = [:]
    @State private var failure = ""
    @Environment(\.dismiss) private var dismiss

    private var neighbors: [Knowledge.Edge] {
        var values = graph.edges[center] ?? [:]
        if graph.nodes[center]?.kind == .document {
            for item in similar {
                let id = Knowledge.document(item.id)
                guard graph.nodes[id] != nil else { continue }
                values[id] = .init(id: id, label: item.terms.isEmpty ? "Semantic similarity" :
                    "Similar · " + item.terms.joined(separator: ", "), evidence: nil)
            }
        }
        return values.values.filter { filter == nil || graph.nodes[$0.id]?.kind == filter }
            .sorted { a, b in
                guard let x = graph.nodes[a.id], let y = graph.nodes[b.id] else { return a.id < b.id }
                if x.kind == y.kind { return x.title.localizedStandardCompare(y.title) == .orderedAscending }
                return NodeKind.allCases.firstIndex(of: x.kind)! < NodeKind.allCases.firstIndex(of: y.kind)!
            }
    }
    private func focus(_ id: String, remember: Bool = true) {
        guard graph.nodes[id] != nil else { return }
        if remember && center != id { history.append(center) }
        if center != id { similar = [] }
        center = id
        query = ""
        global = false
        filter = nil
        reset()
    }
    private func reset() {
        pan = .zero
        scale = 1
        positions = [:]
    }
    private func open(_ item: Evidence) {
        dismiss()
        DispatchQueue.main.async { reveal(item) }
    }
    private func visible(_ edges: [Knowledge.Edge]) -> [Knowledge.Node] {
        // Round-robin by type so a dense topic cannot crowd out all other relationships.
        var groups = NodeKind.allCases.map { kind in edges.compactMap { graph.nodes[$0.id] }.filter { $0.kind == kind } }
        var result: [Knowledge.Node] = []
        while result.count < min(10, edges.count) {
            let count = result.count
            for i in groups.indices where !groups[i].isEmpty && result.count < 10 { result.append(groups[i].removeFirst()) }
            if result.count == count { break }
        }
        return result
    }
    var body: some View {
        let edges = neighbors
        VStack(spacing: 10) {
            HStack {
                Button { if let last = history.popLast() { focus(last, remember: false) } } label: { Image(systemName: "arrow.left") }
                    .disabled(history.isEmpty).help("Previous node")
                Picker("Document", selection: Binding(get: { graph.nodes[center]?.kind == .document ? graph.nodes[center]?.book : nil },
                    set: { if let id = $0 { focus(Knowledge.document(id)) } })) {
                    Text("Choose document").tag(UUID?.none)
                    ForEach(books) { book in Text(book.title).tag(Optional(book.id)) }
                }.frame(maxWidth: 320)
                Picker("Type", selection: $filter) {
                    Text("All types").tag(NodeKind?.none)
                    ForEach(NodeKind.allCases, id: \.self) { kind in Text(kind.rawValue).tag(Optional(kind)) }
                }.frame(width: 174)
                Spacer()
                Button { scale = max(0.5, scale - 0.15) } label: { Image(systemName: "minus.magnifyingglass") }.help("Zoom out")
                Text("\(Int((scale * 100).rounded()))%").monospacedDigit().frame(width: 46)
                Button { scale = min(2.5, scale + 0.15) } label: { Image(systemName: "plus.magnifyingglass") }.help("Zoom in")
                Menu {
                    Button("Relationships…") { showLinks = true }
                    ForEach(["json","graphml"], id: \.self) { ext in
                        Button("Export " + ext.uppercased()) {
                            let save = NSSavePanel()
                            save.nameFieldStringValue = "Knowledge." + ext
                            if save.runModal() == .OK, let url = save.url {
                                do { try graph.export(xml: ext == "graphml").write(to: url, options: .atomic) }
                                catch { NSAlert(error: error).runModal() }
                            }
                        }
                    }
                } label: { Image(systemName: "link") }.fixedSize().help("Relationships and export")
                Button(action: reset) { Image(systemName: "viewfinder") }.help("Reset layout")
            }
            if !failure.isEmpty { Text(failure) }
            else if let node = graph.nodes[center] {
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        NetworkCanvas(center: node, neighbors: visible(edges), edges: graph.edges,
                                      scale: $scale, pan: $pan, positions: $positions, choose: { focus($0) })
                        HStack {
                            ForEach(NodeKind.allCases, id: \.self) { kind in
                                Button { filter = filter == kind ? nil : kind } label: {
                                    Label(kind.rawValue, systemImage: kind.symbol).foregroundStyle(kind.tint)
                                }.buttonStyle(.plain).opacity(filter == nil || filter == kind ? 1 : 0.5)
                            }
                        }.font(.caption)
                    }
                    Divider()
                    details(node, edges: edges).frame(width: 275)
                }
            } else { Spacer(); ProgressView(); Spacer() }
        }
        .sheet(isPresented: $showLinks) {
            VStack(alignment: .leading) {
                Text(graph.nodes[center]?.title ?? "").font(.headline).lineLimit(2)
                TextField("Relationship", text: $relation)
                Picker("To", selection: $target) {
                    Text("Choose node").tag("")
                    ForEach(graph.nodes.values.filter { !$0.id.hasPrefix("link:") && $0.id != center }.sorted { $0.title < $1.title }) { n in
                        Text(n.title).tag(n.id)
                    }
                }
                Button("Add relationship") {
                    if desk.lab == nil { desk.lab = Lab() }
                    desk.lab?.links.append(.init(from: center, to: target, label: relation))
                    relation = ""
                }.disabled(target.isEmpty || relation.isEmpty || center.hasPrefix("link:"))
                List(links) { link in
                    HStack {
                        let from = graph.nodes[link.from]?.title ?? "?"
                        let to = graph.nodes[link.to]?.title ?? "?"
                        Text("\(from) · \(link.label) · \(to)")
                        Spacer()
                        Button { desk.lab?.links.removeAll { $0.id == link.id } } label: { Image(systemName: "trash") }
                    }
                }
                Button("Done") { showLinks = false }
            }.padding().frame(width: 460, height: 350).themed()
        }
        .task(id: "\(revision)-\(links.map(\.id))") {
            do {
                // Coalesce rapid index updates during batch imports.
                try await Task.sleep(for: .milliseconds(300))
                var result = try await engine.knowledge(books, papers: papers)
                result.enrich(links, reviews: desk.reviews ?? [], papers: papers)
                try Task.checkCancellation()
                failure = ""
                graph = result
                if graph.nodes[center] == nil, let first = books.first { focus(Knowledge.document(first.id)) }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
        .task(id: "\(center)-\(revision)") {
            guard let book = books.first(where: { Knowledge.document($0.id) == center }) else { return }
            let result = await engine.links(book.id)
            if !Task.isCancelled { similar = result }
        }
    }
    private func details(_ node: Knowledge.Node, edges: [Knowledge.Edge]) -> some View {
        let items = global || !query.isEmpty ? graph.nodes.values.filter {
            (filter == nil || filter == $0.kind) && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query))
        }.sorted { $0.title < $1.title }.map { Knowledge.Edge(id: $0.id, label: $0.kind.rawValue, evidence: $0.source) } : edges
        return VStack(alignment: .leading, spacing: 8) {
            Label(node.title, systemImage: node.kind.symbol).font(.headline).lineLimit(2).help(node.title)
            if !node.detail.isEmpty { Text(node.detail).font(.caption).lineLimit(3).textSelection(.enabled) }
            if let source = node.source { Button("Open passage") { open(source) } }
            else if let id = node.book { Button("Open document") { dismiss(); navigate(id, 0) } }
            Picker("Browse", selection: $global) {
                Text("Related (\(edges.count))").tag(false)
                Text("All (\(graph.nodes.count))").tag(true)
            }.pickerStyle(.segmented).labelsHidden().onChange(of: global) { query = "" }
            TextField("Search all nodes", text: $query).textFieldStyle(.roundedBorder)
            List(items) { link in
                if let target = graph.nodes[link.id] {
                    HStack {
                        Button { focus(link.id) } label: {
                            HStack {
                                Image(systemName: target.kind.symbol).foregroundStyle(target.kind.tint).frame(width: 18)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(target.title).lineLimit(2).multilineTextAlignment(.leading)
                                    Text(link.label).font(.caption).lineLimit(2).foregroundStyle(.secondary)
                                }
                            }
                        }.buttonStyle(.plain)
                        Spacer()
                        if let source = link.evidence {
                            Button { open(source) } label: { Image(systemName: "text.viewfinder") }
                                .buttonStyle(.borderless).help("Open evidence on page \(source.page + 1)")
                        }
                    }.padding(.vertical, 4)
                }
            }.listStyle(.plain)
        }
    }
}

private struct NetworkCanvas: View {
    let center: Knowledge.Node
    let neighbors: [Knowledge.Node]
    let edges: [String:[String:Knowledge.Edge]]
    @Binding var scale: Double
    @Binding var pan: CGSize
    @Binding var positions: [String:CGSize]
    let choose: (String) -> Void
    @GestureState private var moving = CGSize.zero
    @GestureState private var magnify = 1.0
    @State private var origin: CGSize?
    var body: some View {
        GeometryReader { geo in
            let nodes = [center] + neighbors
            let zoom = min(2.5, max(0.5, scale * magnify))
            let points = nodes.enumerated().map { i, node in
                point(i, node.id, geo.size, zoom)
            }
            ZStack {
                Color(nsColor: .textBackgroundColor)
                    .gesture(DragGesture().updating($moving) { v, state, _ in state = v.translation }
                        .onEnded { pan.width += $0.translation.width; pan.height += $0.translation.height })
                Canvas { context, _ in
                    for i in nodes.indices {
                        for j in nodes.indices where j > i && (i == 0 || edges[nodes[i].id]?[nodes[j].id] != nil) {
                            var line = Path()
                            line.move(to: points[i]); line.addLine(to: points[j])
                            context.stroke(line, with: .color(nodes[j].kind.tint.opacity(i == 0 ? 0.53 : 0.24)),
                                           style: StrokeStyle(lineWidth: i == 0 ? 1.6 : 1, dash: i == 0 ? [] : [4, 4]))
                        }
                    }
                }.allowsHitTesting(false)
                ForEach(Array(nodes.enumerated()), id: \.element.id) { i, node in
                    VStack(spacing: 3) {
                        Image(systemName: node.kind.symbol).font(.headline).foregroundStyle(.white)
                            .frame(width: i == 0 ? 40 : 29, height: i == 0 ? 40 : 29)
                            .background(node.kind.tint.gradient, in: Circle())
                        Text(node.title).font(i == 0 ? .headline : .caption).lineLimit(2)
                            .multilineTextAlignment(.center).padding(.horizontal, 3).background(.background)
                    }.frame(width: i == 0 ? 134 : 100).scaleEffect(min(zoom, 1.2))
                    .position(points[i]).help(node.title)
                    .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("map")).onChanged { v in
                        let base = origin ?? positions[node.id] ?? .zero
                        origin = base
                        positions[node.id] = CGSize(width: base.width + v.translation.width / zoom,
                                                    height: base.height + v.translation.height / zoom)
                    }.onEnded { _ in origin = nil })
                    .onTapGesture { if i != 0 { choose(node.id) } }
                    .accessibilityElement(children: .ignore).accessibilityLabel(node.title)
                    .accessibilityAddTraits(.isButton).accessibilityAction { choose(node.id) }
                }
            }.coordinateSpace(name: "map").clipped()
            .simultaneousGesture(MagnifyGesture().updating($magnify) { v, state, _ in state = v.magnification }
                .onEnded { scale = min(2.5, max(0.5, scale * $0.magnification)) })
        }.clipShape(RoundedRectangle(cornerRadius: 6))
    }
    private func point(_ index: Int, _ id: String, _ size: CGSize, _ zoom: Double) -> CGPoint {
        let angle = Double(index - 1) * 2 * .pi / Double(max(1, neighbors.count))
        let x = index == 0 ? 0 : (size.width / 2 - 60) * cos(angle)
        let y = index == 0 ? 0 : (size.height / 2 - 45) * sin(angle)
        let offset = positions[id] ?? .zero
        return CGPoint(x: size.width / 2 + pan.width + moving.width + (x + offset.width) * zoom,
                       y: size.height / 2 + pan.height + moving.height + (y + offset.height) * zoom)
    }
}
