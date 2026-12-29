import Foundation

extension Knowledge {
    mutating func enrich(_ links: [Lab.Link], reviews: [Review], papers: [Paper]) {
        for p in papers {
            guard let book = p.book, Int(p.year) != nil else { continue }
            let year = "year:" + p.year
            add(.init(id: year, kind: .cluster, title: p.year, detail: "Publication year"))
            let doc = Self.document(book)
            let topics = Array(edges[doc]?.keys ?? [:].keys)
            connect(doc, year, "Published", "Publication")
            for topic in topics where nodes[topic]?.kind == .concept {
                connect(topic, year, "Attested in", "Topic")
            }
        }
        for review in reviews {
            var prior: [(String,Evidence)] = []
            for s in review.included {
                guard let e = s.finding else { continue }
                let id = "claim:" + review.id.uuidString + s.id.uuidString
                add(.init(id: id, kind: .annotation, title: String(e.quote.prefix(75)), detail: e.quote, book: s.id, source: e))
                connect(Self.document(s.id), id, "Review evidence", "Study", e)
                if let method = s.method {
                    let key = id + ":method"
                    add(.init(id: key, kind: .concept, title: "Method · " + String(method.quote.prefix(50)), detail: method.quote, book: s.id, source: method))
                    connect(id, key, "Method", "Claim", method)
                }
                for (other, quote) in prior.suffix(30) {
                    let sign = Project.direction(e.quote) * Project.direction(quote.quote)
                    guard sign != 0, Finding.keywords(e.quote).intersection(Finding.keywords(quote.quote)).count >= 2 else { continue }
                    let label = sign > 0 ? "Possible support" : "Possible contradiction"
                    connect(id, other, label, label, e)
                }
                prior.append((id, e))
            }
        }
        for link in links where nodes[link.from] != nil && nodes[link.to] != nil {
            let key = "link:" + link.id.uuidString
            add(.init(id: key, kind: .annotation, title: link.label, detail: "User relationship"))
            connect(link.from, key, link.label, "From")
            connect(key, link.to, "To", link.label)
        }
    }
    func export(xml: Bool) throws -> Data {
        let ids = nodes.keys.sorted()
        let names = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.element, "n\($0.offset)") })
        let vertices = ids.compactMap { nodes[$0] }.map { n in
            ["id": names[n.id]!, "key": n.id, "title": n.title, "type": n.kind.rawValue, "detail": n.detail]
        }
        var pairs = [[String:String]]()
        for a in ids {
            for edge in (edges[a] ?? [:]).values.sorted(by: { $0.id < $1.id }) {
                pairs.append(["source": names[a]!, "target": names[edge.id]!, "label": edge.label,
                    "evidence": edge.evidence.map { "\($0.book) p. \($0.page+1): \($0.quote)" } ?? ""])
            }
        }
        if !xml { return try JSONSerialization.data(withJSONObject: ["nodes": vertices, "edges": pairs], options: [.sortedKeys]) }
        func escaped(_ text: String) -> String {
            text.filter { !$0.isNewline && !$0.isWhitespace || $0 == " " }.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        var lines = [#"<graphml xmlns="http://graphml.graphdrawing.org/xmlns">"#]
        for key in ["key","title","type","detail","label","evidence"] {
            lines.append("<key id=\"\(key)\" for=\"all\" attr.name=\"\(key)\" attr.type=\"string\"/>")
        }
        lines.append("<graph edgedefault=\"directed\">")
        func fields(_ row: [String:String], _ keys: [String]) -> String {
            keys.map { "<data key=\"\($0)\">\(escaped(row[$0]!))</data>" }.joined()
        }
        for n in vertices {
            lines.append("<node id=\"\(n["id"]!)\">" + fields(n, ["key","title","type","detail"]) + "</node>")
        }
        for e in pairs {
            lines.append("<edge source=\"\(e["source"]!)\" target=\"\(e["target"]!)\">" + fields(e, ["label","evidence"]) + "</edge>")
        }
        lines.append("</graph></graphml>")
        return Data(lines.joined(separator: "\n").utf8)
    }
}
