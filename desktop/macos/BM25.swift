import Foundation

// Index pages instead of whole books so a short relevant section in a long book can win.
struct BM25 {
    struct Page: Hashable {
        let book: UUID
        let number: Int
    }
    private var postings: [String:[Page:Int]] = [:]
    private var lengths: [Page:Int] = [:]
    private var vocabulary: [UUID:[Int:Set<String>]] = [:]
    private func tokenize(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    mutating func remove(_ id: UUID) {
        for (n, terms) in vocabulary.removeValue(forKey: id) ?? [:] {
            let page = Page(book: id, number: n)
            lengths[page] = nil
            for term in terms {
                postings[term]?[page] = nil
                if postings[term]?.isEmpty == true { postings[term] = nil }
            }
        }
    }

    mutating func replace(_ id: UUID, rows: [Passage]) {
        remove(id)
        for row in rows {
            let page = Page(book: id, number: row.page)
            for token in tokenize(PageLayout.searchText(row.text)) {
                postings[token, default: [:]][page, default: 0] += 1
                vocabulary[id, default: [:]][row.page, default: []].insert(token)
                lengths[page, default: 0] += 1
            }
        }
    }

    func rank(_ question: String, within ids: Set<UUID>) throws -> [(Page,Double)] {
        let selected = lengths.filter { ids.contains($0.key.book) }
        let size = Double(selected.count)
        guard size > 0 else { return [] }
        let mean = Double(selected.values.reduce(0,+)) / size
        var scores: [Page:Double] = [:]
        for term in Set(tokenize(question)).sorted() {
            try Task.checkCancellation()
            guard let postings = postings[term] else { continue }
            let hits = postings.filter { selected[$0.key] != nil }
            let frequency = Double(hits.count)
            let idf = log(1 + (size - frequency + 0.5) / (frequency + 0.5))
            for (page, tf) in hits {
                let weight = 1.2 * (0.25 + 0.75 * Double(selected[page]!) / mean)
                scores[page, default: 0] += idf * (Double(tf) * 2.2) / (Double(tf) + weight)
            }
        }
        return scores.sorted { a, b in
            if a.value != b.value { return a.value > b.value }
            if a.key.book == b.key.book { return a.key.number < b.key.number }
            return a.key.book.uuidString < b.key.book.uuidString
        }.map { ($0.key,$0.value) }
    }
}
