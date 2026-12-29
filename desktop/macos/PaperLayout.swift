import PDFKit
import Vision

// Offsets are UTF-16 offsets into the original PDFKit or Vision page, never Markdown.
struct PaperSpan: Codable, Hashable, Sendable {
    let text: String
    let start: Int
    let box: CitationOrigin.Box
    var end: Int { start + text.utf16.count }
    var rect: CGRect { box.rect }
    var range: NSRange { NSRange(location: start, length: text.utf16.count) }

    func evidence(book: UUID, page: PaperPage, section: String, caption: String? = nil) -> Evidence {
        let origin = CitationOrigin(digest: page.digest, label: page.label, section: section,
                                    method: page.scanned ? "OCR" : "PDFKit", confidence: page.confidence,
                                    boxes: [box], caption: caption)
        return Evidence(book: book, page: page.number, quote: text, scanned: page.scanned, offset: start, origin: origin)
    }
}

struct PaperGrid: Codable, Hashable, Sendable {
    struct ColumnGroup: Codable, Hashable, Sendable {
        let title: PaperSpan
        let first, count: Int
    }
    let rows: [[PaperSpan?]]
    var merged: [Int:Int]? = nil // Source offset to column span
    var groups: [ColumnGroup]? = nil
    func visibleColumns(in row: Int) -> [Int] {
        var next = 0
        return rows[row].indices.filter { i in
            guard i >= next else { return false }
            if let cell = rows[row][i] { next = i + (merged?[cell.start] ?? 1) }
            return true
        }
    }
    var header: [String] {
        var names = rows[0].map { $0?.text ?? "" }
        for group in groups ?? [] {
            for i in names.indices where i >= group.first && i - group.first < group.count {
                names[i] = group.title.text + " / " + names[i]
            }
        }
        return names
    }
    private var fields: [[String]] {
        [header] + rows.dropFirst().map { row in row.map { $0?.text ?? "" } }
    }
    var csv: String {
        fields.map(Extraction.csvFields).joined(separator: "\r\n")
    }
    var markdown: String {
        var lines = fields.map { row in
            "| " + row.map { $0.replacingOccurrences(of: "|", with: "\\|")
                    .replacingOccurrences(of: "\n", with: " ") }.joined(separator: " | ") + " |"
        }
        lines.insert("| " + Array(repeating: "---", count: header.count).joined(separator: " | ") + " |", at: 1)
        return lines.joined(separator: "\n")
    }
    func label(for cell: PaperSpan) -> String? {
        guard merged?[cell.start] == nil else { return nil }
        let names = header
        for row in rows.dropFirst() {
            guard let i = row.firstIndex(of: cell), i > 0, let name = row.first ?? nil,
                  !names[i].isEmpty, names.filter({ $0 == names[i] }).count == 1 else { continue }
            return "Row: \(name.text) · Column: \(names[i])"
        }
        return nil
    }
    var indexedCells: [CitationOrigin.Cell] {
        rows.dropFirst().flatMap { row in
            row.compactMap { item -> CitationOrigin.Cell? in
                guard let item, let label = label(for:item) else { return nil }
                return CitationOrigin.Cell(span:item,label:label)
            }
        }
    }

    // Parallel plots can line up like a table. Require repeated vertical
    // titles and identical, vertically printed tick marks in every panel.
    var repeatedVerticalScale: Bool {
        guard groups == nil, merged == nil, rows.count >= 3,
              let headers = rows.first, headers.count >= 2,
              let title = headers[0], title.text.count >= 3,
              headers.allSatisfy({ span in
                  guard let span else { return false }
                  return span.text == title.text && span.rect.height > 2 * span.rect.width
              }) else { return false }
        var values = Set<Double>()
        for row in rows.dropFirst() {
            guard let first = row[0], let value = Double(first.text), value.isFinite,
                  values.insert(value).inserted, row.allSatisfy({ span in
                      guard let span else { return false }
                      return span.text == first.text && span.rect.height > 1.15 * span.rect.width
                  }) else { return false }
        }
        return true
    }
}

enum TableGeometry {
    // Vision produces boxes in page coordinates. PDFKit may combine a row into one
    // line or return each cell as its own line. Regroup words by physical baseline.
    static func ocrTokens(_ line: PaperSpan, bounds: (Range<String.Index>) -> CGRect?) -> [PaperSpan] {
        let words = line.text.matches(of:#/\S+/#)
        guard words.count > 1 else { return [line] }
        var spans: [PaperSpan] = []
        for word in words {
            // Some Vision observations only expose a line box. Never divide
            // that box evenly or manufacture cell positions from whitespace.
            guard let rect = bounds(word.range), !rect.isEmpty, !rect.isInfinite,
                  rect.intersects(line.rect), rect.minX >= (spans.last?.rect.maxX ?? -.infinity)
            else { return [line] }
            let offset = NSRange(word.range,in:line.text).location
            spans.append(PaperSpan(text:String(word.output),start:line.start+offset,box:.init(rect)))
        }
        return spans
    }

    static func tokens(_ page: PDFPage, text: String, ocr: [PaperSpan]?) -> [PaperSpan] {
        if let ocr { return ocr }
        let source = text as NSString
        // PDFKit returns selections in unrotated page space, even with a /Rotate entry.
        guard source.length <= 120_000 else { return [] }
        var words: [PaperSpan] = []
        for match in text.matches(of: #/\S+/#) {
            if Task.isCancelled { return [] }
            let range = NSRange(match.range, in: text)
            guard let selection = page.selection(for:range), selection.string == String(match.output) else { continue }
            let bounds = selection.bounds(for:page)
            guard !bounds.isEmpty, bounds.width.isFinite, bounds.height.isFinite else { continue }
            words.append(PaperSpan(text: String(match.output), start: range.location, box: .init(bounds)))
        }
        return words
    }

    static func layout(_ tokens: [PaperSpan], source: String)
        -> (tables: [PaperGrid], axisLabels: [PaperSpan], bands: [[PaperSpan]]) {
        let ordered = tokens.sorted { $0.rect.midY > $1.rect.midY }
        var bands: [[PaperSpan]] = []
        for token in ordered {
            if let first = bands.last?.first,
               abs(first.rect.midY - token.rect.midY) < 0.42 * min(first.rect.height,token.rect.height) {
                bands[bands.count-1].append(token)
            } else { bands.append([token]) }
        }
        let raw = source as NSString
        let rows = bands.map { band -> [PaperSpan] in
            var row: [PaperSpan] = []
            for item in band.sorted(by: { $0.rect.minX < $1.rect.minX }) {
                if let last = row.last, item.start >= last.end, item.start - last.end < 5,
                   item.rect.minX - last.rect.maxX < max(6, last.rect.height * 0.85),
                   raw.substring(with: NSRange(location:last.end,length:item.start-last.end)).allSatisfy({ $0 == " " }) {
                    let text = raw.substring(with: NSRange(location:last.start,length:item.end-last.start))
                    row[row.count-1] = PaperSpan(text:text,start:last.start,box:.init(last.rect.union(item.rect)))
                } else { row.append(item) }
            }
            return row
        }
        var tables: [PaperGrid] = [], axes: [PaperSpan] = []
        for grid in detect(rows) {
            if grid.repeatedVerticalScale {
                axes += grid.rows.joined().compactMap { $0 }
            } else { tables.append(grid) }
        }
        return (tables,axes,rows)
    }

    // A repeated first metric anchors groups of potentially different widths.
    // A nearby caption alone cannot disambiguate duplicate labels.
    static func groupedHeader(_ top: [PaperSpan], _ bottom: [PaperSpan])
        -> (header: [PaperSpan], groups: [PaperGrid.ColumnGroup])? {
        guard (2...9).contains(top.count), (4...18).contains(bottom.count),
              let upper = top.first, let lower = bottom.first,
              upper.rect.midY > lower.rect.midY,
              upper.rect.midY - lower.rect.midY <= max(28,lower.rect.height * 2.8),
              top.allSatisfy({ $0.text.count < 70 }),
              zip(top,top.dropFirst()).allSatisfy({ $0.rect.maxX < $1.rect.minX }) else { return nil }
        // The stub (e.g. "Cohort") may be printed on either header line.
        let stubOnTop = upper.rect.maxX < lower.rect.minX
        let parents = Array(top.dropFirst(stubOnTop ? 1 : 0))
        let metrics = Array(bottom.dropFirst(stubOnTop ? 0 : 1))
        guard parents.count >= 2, let first = metrics.first,
              Set(parents.map { $0.text.lowercased() }).count == parents.count else { return nil }
        let starts = metrics.indices.filter { metrics[$0].text == first.text } + [metrics.count]
        guard starts.count == parents.count+1, metrics.allSatisfy({ $0.text.contains(where:\.isLetter) })
        else { return nil }
        var groups: [PaperGrid.ColumnGroup] = []
        for (index,parent) in parents.enumerated() {
            let start = starts[index], end = starts[index+1]
            let run = metrics[start..<end]
            guard run.count >= 2, Set(run.map(\.text)).count == run.count else { return nil }
            let area = metrics[start].rect.union(metrics[end-1].rect)
            guard abs(area.midX-parent.rect.midX) <= max(area.width*0.18,lower.rect.height),
                  parent.rect.minX >= area.minX-lower.rect.height,
                  parent.rect.maxX <= area.maxX+lower.rect.height else { return nil }
            groups.append(.init(title:parent,first:start+1,count:run.count))
        }
        return ([stubOnTop ? upper : lower] + metrics,groups)
    }

    static func detect(_ rows: [[PaperSpan]]) -> [PaperGrid] {
        var result: [PaperGrid] = []
        var i = 0
        while i + 1 < rows.count {
            let grouped = groupedHeader(rows[i],rows[i+1])
            let header = grouped?.header ?? rows[i]
            defer { i += 1 }
            guard (2...18).contains(header.count), header.allSatisfy({ $0.text.count < 70 }),
                  header.contains(where: { $0.text.contains(where: \.isLetter) }),
                  zip(header,header.dropFirst()).allSatisfy({ $0.rect.maxX < $1.rect.minX }) else { continue }
            let cuts = zip(header, header.dropFirst()).map { ($0.rect.maxX + $1.rect.minX) / 2 }
            var aligned: [[PaperSpan?]] = [header.map(Optional.some)]
            var merged: [Int:Int] = [:]
            var j = i + (grouped == nil ? 1 : 2)
            var previous = rows[j-1][0]
            while j < rows.count, let anchor = rows[j].first,
                  previous.rect.midY - anchor.rect.midY <= max(28,previous.rect.height * 2.8),
                  rows[j].count <= header.count {
                var cells = [PaperSpan?](repeating:nil,count:header.count)
                var uncertain = false
                var spans: [Int:Int] = [:]
                var used = Set<Int>()
                for item in rows[j] {
                    let col = cuts.filter { $0 < item.rect.midX }.count
                    let covered = header.indices.filter { header[$0].rect.midX >= item.rect.minX &&
                        header[$0].rect.midX <= item.rect.maxX }
                    if let first = covered.first, let last = covered.last, first > 0, last > first,
                       abs(header[first].rect.minX-item.rect.minX) < 16,
                       abs(header[last].rect.maxX-item.rect.maxX) < 16 {
                        guard used.isDisjoint(with: covered) else { uncertain = true; break }
                        used.formUnion(covered)
                        spans[item.start] = covered.count
                        cells[first] = item
                        continue
                    }
                    guard used.insert(col).inserted else { uncertain = true; break }
                    let target = header[col].rect
                    let delta = min(abs(target.midX-item.rect.midX),abs(target.minX-item.rect.minX),
                                    abs(target.maxX-item.rect.maxX))
                    guard cells[col] == nil, delta < max(16,target.height * 2.2),
                          !cuts.contains(where:{ item.rect.minX + 2 < $0 && $0 < item.rect.maxX - 2 })
                    else { uncertain = true; break }
                    cells[col] = item
                }
                if uncertain || rows[j].count < 2 { break }
                merged.merge(spans) { first, _ in first }
                aligned.append(cells)
                previous = anchor
                j += 1
            }
            let numeric = aligned.dropFirst().contains { row in
                row.dropFirst().contains { $0?.text.contains(where: \.isNumber) == true }
            }
            let body = aligned.dropFirst()
            // A sparse panel may have no complete row. Only trust it if
            // independently grouped columns each have multiple observations.
            let supported = body.contains { !$0.contains(nil) } ||
                (grouped != nil && merged.isEmpty && body.count >= 3 &&
                 body.allSatisfy { $0[0] != nil } &&
                 header.indices.allSatisfy { i in body.lazy.filter { $0[i] != nil }.prefix(2).count == 2 })
            guard aligned.count >= 3, numeric, supported,
                  header.count > 2 || aligned.dropFirst().allSatisfy({ ($0[1]?.text.count ?? 0) <= 26 })
            else { continue }
            result.append(PaperGrid(rows:aligned,merged:merged.isEmpty ? nil : merged,groups:grouped?.groups))
            i = j-1
        }
        return result
    }
}

struct PaperFigure: Codable, Sendable {
    let caption: PaperSpan
    let region: CitationOrigin.Box

    func raster(_ page: PDFPage, scale: CGFloat = 3) throws -> CGImage {
        let area = region.rect.intersection(page.bounds(for:.cropBox))
        guard !area.isEmpty else { throw LocalError("Empty figure region.") }
        let factor = min(scale, 2100/max(area.width,area.height))
        guard let ctx = CGContext(data:nil,width:max(1,Int(area.width*factor)),height:max(1,Int(area.height*factor)),
                                  bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else { throw LocalError("Cannot render figure.") }
        ctx.scaleBy(x: factor, y: factor)
        ctx.translateBy(x: -area.minX, y: -area.minY)
        ctx.setFillColor(gray:1,alpha:1)
        ctx.fill(area)
        page.draw(with:.cropBox,to:ctx)
        guard let image = ctx.makeImage() else { throw LocalError("Cannot render figure.") }
        return image
    }

    func png(_ page: PDFPage) throws -> Data {
        guard let png = NSBitmapImageRep(cgImage:try raster(page)).representation(using:.png,properties:[:])
        else { throw LocalError("Cannot encode figure.") }
        return png
    }
}

struct PaperEquation: Codable, Sendable {
    let source: PaperSpan
    let number: String?
    let marker: PaperSpan?
    let region: CitationOrigin.Box
    let imageOnly: Bool
    var alternate: String?
    var crop: PaperFigure { PaperFigure(caption:source,region:region) }

    // Independent character recognition can disagree about case or signs.
    // Never substitute the alternate for the page's literal evidence.
    func secondReading(_ page: PDFPage) throws -> String? {
        guard !imageOnly, Self.relation(source.text) else { return nil }
        let area = source.rect.insetBy(dx:-8,dy:-8)
        let image = try PaperFigure(caption:source,region:.init(area)).raster(page,scale:5)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage:image).perform([request])
        guard let lines = request.results, lines.count == 1,
              let candidate = lines[0].topCandidates(1).first?.string,
              Self.relation(candidate),
              candidate.filter({ !$0.isWhitespace }) != source.text.filter({ !$0.isWhitespace })
        else { return nil }
        return candidate
    }

    // Recognize displayed relations, not prose mentioning a measurement.
    // Never synthesize LaTeX, restore missing symbols or evaluate PDF text.
    static func relation(_ value: String) -> Bool {
        guard (3...220).contains(value.count),
              let op = value.firstIndex(where:{ "=≈≃≡≤≥∝≠".contains($0) }),
              !value[..<op].trimmingCharacters(in:.whitespaces).isEmpty,
              !value[value.index(after:op)...].trimmingCharacters(in:.whitespaces).isEmpty,
              value.contains(where:\.isLetter) else { return false }
        for word in value.matches(of:#/[a-zA-Z]{4,}/#) {
            if !["sqrt","sinh","cosh","tanh","cosec","arcsin","arccos","arctan","frac","limsup","liminf"]
                .contains(word.output.lowercased()) { return false }
        }
        return value.contains { "+-−*/·×^∑∫√∂∇Δπ²³()[]".contains($0) } ||
            value[value.index(after:op)...].filter(\.isLetter).count >= 2
    }

    static func find(_ lines: [PaperSpan], frame: CGRect) -> [PaperEquation] {
        let tag = #/\(\s*([0-9]{1,3}(?:\.[0-9]{1,3})?[a-z]?)\s*\)$/#
        let markers = lines.filter { $0.rect.minX > frame.midX && $0.text.wholeMatch(of:tag) != nil }
        var results: [PaperEquation] = []
        for line in lines where !line.rect.isEmpty && line.text.count <= 240 {
            let suffix = line.text.firstMatch(of:tag)
            let body = suffix.map { String(line.text[..<$0.range.lowerBound]) } ?? line.text
            guard !body.isEmpty else { continue }
            let nearby = markers.filter { mark in
                mark.rect.minX > line.rect.maxX + line.rect.height &&
                abs(mark.rect.midY-line.rect.midY) < max(mark.rect.height,line.rect.height)*0.65
            }
            let marker = nearby.count == 1 ? nearby.first : nil
            // Distinguish a separated equation number from a function call.
            let inline = suffix != nil && body.last?.isWhitespace == true &&
                line.rect.maxX > frame.minX + frame.width*0.78
            let number = inline ? suffix.map { String($0.1) } :
                marker?.text.wholeMatch(of:tag).map { String($0.1) }
            let expression = inline ? body : line.text
            let math = relation(expression)
            let numbered = number != nil && expression.count <= 112 &&
                expression.contains(where:\.isLetter) &&
                expression.contains { "=≈±*/−+∑∫√∂∇".contains($0) } &&
                expression.firstMatch(of:#/[A-Za-z]{6,}/#) == nil
            guard math || numbered else { continue }
            let rect = marker.map { line.rect.union($0.rect) } ?? line.rect
            let region = rect.insetBy(dx:-6,dy:-max(6,line.rect.height*0.85)).intersection(frame)
            guard !region.isEmpty else { continue }
            results.append(PaperEquation(source:line,number:number,marker:marker,region:.init(region),imageOnly:false))
        }
        // Fraction bars and stacked scripts sometimes disappear entirely
        // from OCR. Keep only a source-image lead near a confirmed sequence,
        // never the equation number masquerading as a transcription.
        let confirmed = results.compactMap(\.marker)
        for mark in markers where mark.rect.minX > frame.minX+frame.width*0.78 && !confirmed.contains(mark) {
            guard let n = mark.text.wholeMatch(of:tag).flatMap({ Int($0.1) }),
                  confirmed.contains(where:{ peer in
                      guard let other = peer.text.wholeMatch(of:tag).flatMap({ Int($0.1) }) else { return false }
                      let dy = peer.rect.midY-mark.rect.midY
                      return abs(other-n) <= 2 && Double(n-other)*dy > 0 && abs(dy)<frame.height*0.35 &&
                          abs(peer.rect.midX-mark.rect.midX) < mark.rect.height
                  }),
                  !lines.contains(where:{ other in
                      other.text.count > 55 && abs(other.rect.midY-mark.rect.midY) < mark.rect.height*0.6
                  }) else { continue }
            let height = mark.rect.height*3.4
            let area = CGRect(x:frame.minX,y:mark.rect.midY-height/2,width:frame.width,height:height)
            results.append(.init(source:mark,number:String(n),marker:nil,region:.init(area.intersection(frame)),imageOnly:true))
        }
        return results.sorted { $0.source.rect.midY > $1.source.rect.midY }
    }
}

struct PaperTableCaption: Codable, Sendable {
    let key: String
    let source: PaperSpan
    let continuation: PaperSpan?

    static func find(_ lines: [PaperSpan]) -> [PaperTableCaption] {
        var captions: [PaperTableCaption] = []
        for (i,line) in lines.enumerated() {
            var titleLine = line
            var value = line.text
            if value.lowercased() == "table", i+1 < lines.count {
                let next = lines[i+1]
                guard abs(next.rect.midY-line.rect.midY) < line.rect.height*0.8,
                      abs(next.rect.minX-line.rect.maxX) < line.rect.height*2 else { continue }
                titleLine = next
                value += " " + next.text.replacing(#/^[•·]\s*/#,with:"")
            }
            guard let title = value.prefixMatch(of:#/(?i)^table\s+([a-z]?\d+(?:\.\d+)*[a-z]?|[ivxlcdm]+)\b(?=\s*(?:[.:\-–—(]|continued\b|$))/#)
            else { continue }
            let tail = lines[i...].prefix(3).first { next in
                next.rect.midY <= line.rect.midY && line.rect.midY-next.rect.midY <= line.rect.height*3.4 &&
                next.text.firstMatch(of:#/(?i)\b(?:continued|cont['’]?d)\.?\s*\)?\s*$/#) != nil
            }
            captions.append(.init(key:title.1.lowercased(),source:titleLine,continuation:tail))
        }
        return captions
    }
}

struct PaperPage: Codable, Sendable {
    let number: Int
    let label, digest: String
    let scanned: Bool
    let confidence: Float?
    let blocks: [PaperSpan]
    let sections: [String]
    let tables: [PaperGrid]
    let figures: [PaperFigure]
    let markdown: String
    var ocrText: String? = nil
    var axisLabels: [PaperSpan]? = nil
    var equations: [PaperEquation]? = nil
    var tableCaptions: [PaperTableCaption]? = nil

    static func read(_ page: PDFPage, number: Int, digest: String, section: inout String,
                     forceOCR: Bool = false) throws -> PaperPage {
        try Task.checkCancellation()
        let raw = page.string ?? ""
        let scan = forceOCR || raw.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        let ocr = scan ? try Research.scan(page) : nil
        let text = ocr?.text ?? raw
        let source = text as NSString
        let frame = page.bounds(for:.cropBox)
        let tokens = TableGeometry.tokens(page,text:text,ocr:ocr?.tokens)
        let (tables,axes,bands) = TableGeometry.layout(tokens,source:text)
        var occupied: [Int:Int] = [:]
        for (index, grid) in tables.enumerated() {
            for group in grid.groups ?? [] { occupied[group.title.start] = index }
            for cell in grid.rows.flatMap({$0}).compactMap({$0}) {
                occupied[cell.start] = index
            }
        }
        let entries = scan ? (ocr?.lines ?? []).map { PageLayout.Block(range:$0.0,section:section) }
            : PageLayout.blocks(page,text:text,section:&section)
        let median = tokens.map { $0.rect.height }.sorted()
        let body = median.isEmpty ? 0 : median[median.count/2]
        var blocks: [PaperSpan] = [], sections: [String] = [], figures: [PaperFigure] = []
        var lines = ["<!-- File page \(number+1) -->"]
        var emitted = Set<Int>()
        var displayLines: [PaperSpan] = []
        var current = ""
        for (k,entry) in entries.enumerated() {
            var cursor = entry.range.location
            var merge = false
            while cursor < NSMaxRange(entry.range) {
                let range = NSIntersectionRange(source.lineRange(for:NSRange(location:cursor,length:0)),entry.range)
                guard range.length > 0 else { break }
                cursor = NSMaxRange(range)
                let line = source.substring(with:range).trimmingCharacters(in:.whitespacesAndNewlines)
                guard !line.isEmpty else { continue }
                let exact = source.range(of:line,options:.literal,range:range)
                guard exact.location != NSNotFound else { continue }
                let rect = ocr?.lines[k].1.rect ?? page.selection(for:exact)?.bounds(for:page) ?? .zero
                let span = PaperSpan(text:line,start:exact.location,box:.init(rect))
                let heading = PaperChapters.heading(line)
                let large = body > 0 && rect.height >= body*1.35 && rect.height < body*3 &&
                    line.count < 86 && !".?!".contains(line.last ?? ".")
                let structural = PageLayout.heading(line)
                let isFigure = structural == "Figure"
                let isHeading = heading || large || (structural != nil && !isFigure && structural != "Table" && line.count < 65)
                if let grid = occupied[span.start] {
                    if emitted.insert(grid).inserted { lines.append("\n"+tables[grid].markdown+"\n") }
                    merge = false
                    continue
                }
                if !isFigure && !rect.isEmpty { displayLines.append(span) }
                if isFigure, !rect.isEmpty, page.rotation == 0 {
                    let width = entry.column == nil ? frame.width : frame.width / 2
                    let x = entry.column == 2 ? frame.midX : frame.minX
                    let ceiling = min(frame.maxY,rect.maxY+frame.height*0.43)
                    let top = blocks.reversed().first { block in
                        block.text.count > 72 && block.rect.minY > rect.maxY+frame.height*0.12 &&
                        block.rect.minY < ceiling && block.rect.midX >= x && block.rect.midX <= x+width
                    }?.rect.minY ?? ceiling
                    figures.append(.init(caption:span,region:.init(CGRect(x:x,y:rect.minY,width:width,height:top-rect.minY))))
                }
                if isHeading && !isFigure { current = line }
                let kind = isFigure ? "Figure" : (current.isEmpty ? entry.section : current)
                // Keep the literal separator and range even when the displayed
                // paragraph spans several physical lines.
                if merge, !isHeading, !isFigure, let prior = blocks.last,
                   prior.end <= span.start, span.start - prior.end <= 2, span.end-prior.start <= 900,
                   prior.rect.minY - rect.maxY < rect.height*0.75, !rect.isEmpty,
                   source.substring(with:NSRange(location:prior.end,length:span.start-prior.end))
                    .allSatisfy(\.isWhitespace) {
                    let full = NSRange(location:prior.start,length:span.end-prior.start)
                    blocks[blocks.count-1] = PaperSpan(text:source.substring(with:full),start:prior.start,
                                                        box:.init(prior.rect.union(rect)))
                } else {
                    blocks.append(span)
                    sections.append(kind)
                }
                merge = !isHeading && !isFigure && structural != "Table"
                let prefix = isFigure ? "\n> " : (isHeading ? (heading ? "\n## " : "\n### ") : "")
                lines.append(prefix + line + (isHeading || isFigure ? "\n" : ""))
            }
        }
        // Running-header filtering and PDFKit line boundaries can remove a
        // grid's anchor. Retain it on this page without guessing its position.
        for i in tables.indices where !emitted.contains(i) {
            lines.append("\n> Table candidate: check placement on file page \(number+1).\n")
            lines.append(tables[i].markdown+"\n")
        }
        if scan && !current.isEmpty { section = current }
        // PDFKit can flatten a formula and the next paragraph onto one line.
        // Use physical runs for native pages and intact observations for OCR.
        let runs = scan ? displayLines : bands.joined().filter { occupied[$0.start] == nil }
        var equations = page.rotation == 0 ? PaperEquation.find(runs,frame:frame) : []
        if scan {
            for i in equations.indices.prefix(16) {
                try Task.checkCancellation()
                equations[i].alternate = try? equations[i].secondReading(page)
            }
        }
        let captions = PaperTableCaption.find(displayLines)
        return PaperPage(number:number,label:page.label ?? String(number+1),digest:digest,scanned:scan,
                         confidence:ocr?.confidence,blocks:blocks,sections:sections,tables:tables,figures:figures,
                         markdown:lines.joined(separator:"\n"),ocrText:ocr?.text,
                         axisLabels:axes.isEmpty ? nil : axes,equations:equations.isEmpty ? nil : equations,
                         tableCaptions:captions.isEmpty ? nil : captions)
    }
}

struct PaperChapter: Identifiable, Sendable {
    let title: String
    let pages: Range<Int>
    var id: Int { pages.lowerBound }
}

enum PaperChapters {
    static func heading(_ text: String) -> Bool {
        text.count <= 96 && text.firstMatch(of: #/(?i)^(chapter|part|book|appendix|section)\s+(?:\d+|[ivxlcdm]+|[a-z])\b/#) != nil
    }
    static func list(_ doc: PDFDocument) throws -> [PaperChapter] {
        var starts: [Int:String] = [:]
        if let outline = doc.outlineRoot {
            func collect(_ node: PDFOutline, depth: Int) throws {
                guard depth < 12 else { return }
                for i in 0..<node.numberOfChildren {
                    try Task.checkCancellation()
                    guard let child = node.child(at:i) else { continue }
                    if let p = child.destination?.page, let title = child.label, !title.isEmpty {
                        let n = doc.index(for:p)
                        if n < doc.pageCount && starts[n] == nil { starts[n] = title }
                    }
                    try collect(child,depth:depth+1)
                }
            }
            try collect(outline,depth:0)
        }
        if starts.isEmpty {
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                let first = (doc.page(at:i)?.string ?? "").split(separator:"\n").prefix(4)
                if let h = first.first(where:{ heading(String($0)) }) { starts[i] = String(h) }
            }
        }
        if doc.pageCount > 0 && starts[0] == nil { starts[0] = starts.isEmpty ? "Entire document" : "Front matter" }
        let points = starts.keys.sorted()
        return points.enumerated().map { i,n in
            PaperChapter(title:starts[n]!,pages:n..<(i+1 < points.count ? points[i+1] : doc.pageCount))
        }
    }
}
