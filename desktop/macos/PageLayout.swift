import PDFKit

struct CitationOrigin: Codable, Hashable {
    struct Box: Codable, Hashable {
        let x, y, width, height: Double
        init(_ rect: CGRect) { x = rect.minX; y = rect.minY; width = rect.width; height = rect.height }
        var rect: CGRect { CGRect(x:x,y:y,width:width,height:height) }
    }
    let digest: String
    let label: String
    let section: String
    let method: String
    var confidence: Float?
    var boxes: [Box]
    var caption: String? = nil
    var column: Int? = nil
    var cells: [Cell]? = nil
    struct Cell: Codable, Hashable {
        let span: PaperSpan
        let label: String
    }
}

enum PageLayout {
    struct Block {
        let range: NSRange
        let section: String
        var column: Int? = nil
    }
    private struct Line {
        let range: NSRange
        let bounds: CGRect
        let text: String
    }
    static func searchText(_ text: String) -> String {
        text.replacingOccurrences(of:#"(\p{L})-\s*\n\s*(\p{Ll})"#,with:"$1$2",options:.regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator:" ")
    }
    // A repeated value is not enough to identify a cell. Require an unambiguous
    // literal match and equal-width, consistently delimited header and value rows.
    static func cell(_ answer: String, in quote: String) -> String? {
        guard !answer.isEmpty, quote.components(separatedBy:answer).count == 2 else { return nil }
        var labels: [String] = []
        for line in quote.components(separatedBy:.newlines) {
            let fields = line.trimmingCharacters(in:.whitespaces).components(separatedBy:"\t")
            let cells = fields.count > 1 ? fields : line.split(separator:#/ {2,}/#).map(String.init)
            let values = cells.map { $0.trimmingCharacters(in:.whitespaces) }
            guard values.count > 1, !values.contains("") else { labels = []; continue }
            if labels.isEmpty {
                if values.allSatisfy({ $0.contains(where:\.isLetter) }) { labels = values }
                continue
            }
            guard labels.count == values.count else { labels = []; continue }
            if let i=values.firstIndex(of:answer), i>0 {
                return "Row: \(values[0]) · Column: \(labels[i])"
            }
        }
        return nil
    }

    static func heading(_ line: String) -> String? {
        let value = line.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if PaperChapters.heading(line) { return line }
        if value.wholeMatch(of: #/[\d.\s]*(references|bibliography|works cited)/#) != nil { return "References" }
        if value.hasPrefix("fig.") || value.hasPrefix("figure ") { return "Figure" }
        if value.hasPrefix("table ") || line.contains("\t") ||
            line.firstMatch(of: #/\S {2,}[-+−]?\d+(?:[.,]\d+)?(?:%| {2,}|$)/#) != nil { return "Table" }
        guard value.count < 80 else { return nil }
        for key in ["abstract","introduction","methods","methodology","results","discussion","limitations","conclusion","appendix"] {
            if value.replacing(#/^[\d.\s]+/#,with:"").hasPrefix(key) { return key.capitalized }
        }
        return nil
    }

    // Sort physical lines, but never join ranges separated in the PDF text stream.
    static func blocks(_ page: PDFPage, text: String, section: inout String) -> [Block] {
        let source = text as NSString
        let frame = page.bounds(for:.cropBox)
        var lines: [Line] = []
        var pos = 0
        while pos < source.length {
            let range = source.lineRange(for:NSRange(location:pos,length:0))
            pos = NSMaxRange(range)
            let line = source.substring(with:range).trimmingCharacters(in:.whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let box = page.selection(for:range)?.bounds(for:page) ?? .zero
            if !box.isEmpty && line.count < 100 &&
                (box.midY > frame.maxY-frame.height*0.045 || box.midY < frame.minY+frame.height*0.045) { continue }
            lines.append(Line(range:range,bounds:box,text:line))
        }
        let left = lines.filter { !$0.bounds.isEmpty && $0.bounds.maxX < frame.midX+5 }
        let right = lines.filter { $0.bounds.minX > frame.midX-5 }
        let split = min(left.count,right.count) >= 5 && left.count+right.count > lines.count*2/3
        func column(_ l: Line) -> Int? {
            guard split, !l.bounds.isEmpty else { return nil }
            if l.bounds.maxX < frame.midX+5 { return 1 }
            if l.bounds.minX > frame.midX-5 { return 2 }
            return nil
        }
        if split {
            // A full-width heading or figure starts a new reading band. Keep
            // PDFKit's original ranges even when the content stream interleaves columns.
            let physical = lines.sorted { (-$0.bounds.midY,$0.range.location) < (-$1.bounds.midY,$1.range.location) }
            var band: [Line] = []
            lines.removeAll(keepingCapacity:true)
            func flush() {
                lines += band.filter { column($0)==1 }
                lines += band.filter { column($0)==2 }
                band.removeAll(keepingCapacity:true)
            }
            for line in physical {
                if column(line) == nil { flush(); lines.append(line) }
                else { band.append(line) }
            }
            flush()
        }
        var blocks: [Block] = []
        for line in lines {
            let note = !line.bounds.isEmpty && line.bounds.maxY < frame.minY + frame.height*0.22
                && line.text.firstMatch(of: #/^(?:[\d]{1,2}[.)]?|[*†‡])\s+\p{L}/#) != nil
            let title = note ? "Footnote" : heading(line.text)
            if let title, !["Table","Figure","Footnote"].contains(title) { section = title }
            let grid = blocks.last?.section == "Table" && line.text.contains("  ")
            let kind = title ?? (grid ? "Table" : section)
            let lane = column(line)
            let caption = line.text.firstMatch(of: #/^(?:Figure|Fig\.|Table)\s+\d+/#) != nil
            if !caption, kind != "Footnote", let last = blocks.last, last.column == lane,
               last.section == kind, NSMaxRange(last.range)==line.range.location {
                blocks[blocks.count-1] = Block(range:NSUnionRange(last.range,line.range),section:kind,column:lane)
            } else { blocks.append(Block(range:line.range,section:kind,column:lane)) }
        }
        if blocks.isEmpty && source.length>0 { return [Block(range:NSRange(location:0,length:source.length),section:section)] }
        return blocks
    }
}
