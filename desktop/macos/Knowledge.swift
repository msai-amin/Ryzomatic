import Foundation

enum NodeKind: String, CaseIterable, Sendable {
    case document = "Documents", cluster = "Clusters", author = "Authors"
    case reference = "References", annotation = "Annotations", concept = "Concepts"
}

struct Knowledge: Sendable {
    struct Node: Identifiable, Sendable {
        let id: String
        let kind: NodeKind
        let title: String
        var detail: String = ""
        var book: UUID?
        var source: Evidence?
    }
    struct Edge: Identifiable, Sendable {
        let id: String
        let label: String
        let evidence: Evidence?
    }
    private(set) var nodes: [String:Node] = [:]
    private(set) var edges: [String:[String:Edge]] = [:]
    static func document(_ id: UUID) -> String { "doc:" + id.uuidString }
    static func reference(_ id: UUID) -> String { "ref:" + id.uuidString }
    static func concept(_ text: String) -> String { "term:" + text.lowercased() }

    mutating func add(_ node: Node) {
        if nodes[node.id] == nil { nodes[node.id] = node }
    }
    mutating func connect(_ a: String, _ b: String, _ label: String, _ inverse: String, _ evidence: Evidence? = nil) {
        guard a != b, nodes[a] != nil, nodes[b] != nil, edges[a]?[b] == nil else { return }
        edges[a, default: [:]][b] = Edge(id: b, label: label, evidence: evidence)
        edges[b, default: [:]][a] = Edge(id: a, label: inverse, evidence: evidence)
    }
    mutating func addMetadata(_ books: [Book], papers: [Paper]) {
        for book in books {
            let doc = Self.document(book.id)
            add(Node(id: doc, kind: .document, title: book.title, detail: book.name, book: book.id))
            for mark in book.highlights ?? [] {
                let id = "mark:" + mark.id.uuidString
                let caption = mark.note.isEmpty ? mark.source.quote : mark.note
                add(Node(id: id, kind: .annotation, title: String(caption.prefix(90)),
                         detail: mark.tags, book: book.id, source: mark.source))
                connect(doc, id, "Annotated", "In document", mark.source)
                for tag in mark.tags.split(separator: ",") {
                    let term = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !term.isEmpty else { continue }
                    let key = Self.concept(term)
                    add(Node(id: key, kind: .concept, title: term))
                    connect(id, key, "Tagged", "Annotation", mark.source)
                    connect(doc, key, "Tagged", "Tagged document", mark.source)
                }
            }
        }
        for paper in papers {
            let ref = Self.reference(paper.id)
            add(Node(id: ref, kind: .reference, title: paper.title,
                     detail: [paper.authors, paper.year, paper.doi].filter { !$0.isEmpty }.joined(separator: " · "),
                     book: paper.book))
            if let id = paper.book { connect(Self.document(id), ref, "Bibliographic record", "Linked document") }
            for part in paper.authors.split(separator: ";") {
                let author = part.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !author.isEmpty else { continue }
                let key = "author:" + author.lowercased()
                add(Node(id: key, kind: .author, title: author))
                connect(ref, key, "Author", "Wrote")
                if let id = paper.book { connect(Self.document(id), key, "Author", "Wrote") }
            }
        }
    }

    // Group concepts by the exact set of documents sharing them, not by presumed citation.
    mutating func cluster() {
        var groups: [[String]:[String]] = [:]
        for node in nodes.values where node.kind == .concept {
            let docs = (edges[node.id] ?? [:]).keys.filter { nodes[$0]?.kind == .document }.sorted()
            if docs.count >= 2 { groups[docs, default: []].append(node.id) }
        }
        for (docs, terms) in groups {
            let names = terms.sorted().compactMap { nodes[$0]?.title }
            let id = "group:" + docs.joined(separator: "|")
            add(Node(id: id, kind: .cluster, title: names.prefix(3).joined(separator: " · "),
                     detail: "\(docs.count) documents · \(terms.count) shared concepts"))
            for doc in docs { connect(id, doc, "Member", "Topic cluster") }
            for term in terms { connect(id, term, "Shared term", "Topic cluster") }
        }
    }
}
