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
    let confidence: Float?
    var boxes: [Box]
}

enum PageLayout {
    struct Block {
        let range: NSRange
        let section: String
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
    static func heading(_ line: String) -> String? {
        let value = line.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if value.wholeMatch(of: #/[\d.\s]*(references|bibliography|works cited)/#) != nil { return "References" }
        if value.hasPrefix("fig.") || value.hasPrefix("figure ") { return "Figure" }
        if value.hasPrefix("table ") || line.contains("\t") || line.matches(of: #/\d[\d.]*\s{2,}/#).count >= 2 { return "Table" }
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
        if min(left.count,right.count) >= 5 && left.count+right.count > lines.count*2/3 {
            let first = max(left.map(\.bounds.maxY).max() ?? 0,right.map(\.bounds.maxY).max() ?? 0)
            func column(_ l: Line) -> Int {
                if l.bounds.minY > first { return 0 }
                return l.bounds.minX > frame.midX-5 ? 2 : 1
            }
            lines.sort { (column($0),-$0.bounds.midY,$0.range.location) < (column($1),-$1.bounds.midY,$1.range.location) }
        }
        var blocks: [Block] = []
        for line in lines {
            let note = !line.bounds.isEmpty && line.bounds.maxY < frame.minY + frame.height*0.22
                && line.text.firstMatch(of: #/^(?:[\d]{1,2}[.)]?|[*†‡])\s+\p{L}/#) != nil
            let title = note ? "Footnote" : heading(line.text)
            if let title, !["Table","Figure","Footnote"].contains(title) { section = title }
            let kind = title ?? section
            if kind != "Footnote", let last = blocks.last, last.section == kind, NSMaxRange(last.range)==line.range.location {
                blocks[blocks.count-1] = Block(range:NSUnionRange(last.range,line.range),section:kind)
            } else { blocks.append(Block(range:line.range,section:kind)) }
        }
        if blocks.isEmpty && source.length>0 { return [Block(range:NSRange(location:0,length:source.length),section:section)] }
        return blocks
    }
}
