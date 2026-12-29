import PDFKit

// Keep page-local evidence intact. A printed continuation can refer to a new
// subtable, so linking captions and combining rows are separate decisions.
struct PaperTableSeries: Encodable {
    struct Part: Encodable {
        let page: Int
        let label: String
        let caption: PaperTableCaption
        let grid: PaperGrid?

        init?(_ sheet: PaperPage) {
            guard let titles = sheet.tableCaptions, titles.count == 1 else { return nil }
            page = sheet.number+1
            label = sheet.label
            caption = titles[0]
            if sheet.tables.count == 1, let table = sheet.tables.first,
               let top = table.rows.first?.first ?? nil,
               top.rect.midY < titles[0].source.rect.midY,
               titles[0].source.rect.midY-top.rect.midY < max(95,top.rect.height*6) {
                grid = table
            } else { grid = nil }
        }
    }

    let digest: String
    var parts: [Part]
    var canCombine: Bool {
        guard parts.count >= 2, let first = parts.first?.grid,
              Set(first.header).count == first.header.count else { return false }
        let centers = first.rows[0].compactMap { $0?.rect.midX }
        guard let left = centers.first, let right = centers.last, right > left else { return false }
        for part in parts {
            guard let grid = part.grid, grid.header == first.header,
                  grid.numericOnly != true, grid.merged == nil,
                  grid.rows.dropFirst().allSatisfy({ $0[0] != nil }) else { return false }
            let positions = grid.rows[0].compactMap { $0?.rect.midX }
            guard let start = positions.first, let end = positions.last, end > start,
                  centers.count == positions.count,
                  zip(centers,positions).allSatisfy({ abs(($0-left)/(right-left)-($1-start)/(end-start)) < 0.04 })
            else { return false }
        }
        return true
    }

    mutating func append(_ part: Part, digest: String) -> Bool {
        guard let previous = parts.last, self.digest == digest, part.page == previous.page+1,
              part.caption.key == previous.caption.key, part.caption.continuation != nil else { return false }
        parts.append(part)
        return true
    }

    func write(in folder: URL) throws -> String? {
        guard parts.count > 1, let first = parts.first, let last = parts.last else { return nil }
        let name = "table-pages-\(first.page)-\(last.page)"
        let base = folder.appendingPathComponent(name)
        try JSONEncoder().encode(self).write(to:base.appendingPathExtension("json"),options:.atomic)
        var md = "# Table \(first.caption.key) · file pages \(first.page)-\(last.page)\n\n"
        if canCombine, let grid = first.grid {
            let header = ["File page","UTF-16 offset"] + grid.header
            var csv = [Extraction.csvFields(header)]
            func row(_ fields: [String]) -> String {
                "| " + fields.map { $0.replacingOccurrences(of:"|",with:"\\|").replacingOccurrences(of:"\n",with:" ") }
                    .joined(separator:" | ") + " |\n"
            }
            md += row(header) + row(header.map { _ in "---" })
            for part in parts {
                guard let grid = part.grid else { continue }
                for cells in grid.rows.dropFirst() {
                    guard let stub = cells[0] else { continue }
                    let fields = [String(part.page),String(stub.start)] + cells.map { $0?.text ?? "" }
                    csv.append(Extraction.csvFields(fields))
                    md += row(fields)
                }
            }
            try csv.joined(separator:"\r\n").write(to:base.appendingPathExtension("csv"),atomically:true,encoding:.utf8)
        } else {
            md += "Column alignment unverified. Source pages kept separate.\n\n"
            for part in parts {
                md += "- [File page \(part.page)](page-\(part.page).json): \(part.caption.source.text)\n"
            }
        }
        try md.write(to:base.appendingPathExtension("md"),atomically:true,encoding:.utf8)
        return "[Table \(first.caption.key), file pages \(first.page)-\(last.page)](\(name).md)"
    }
}

enum Extraction {
    struct Anchor: Codable {
        let id, kind: String
        let start, length: Int
        let box: CitationOrigin.Box

        // start belongs to the saved original.txt, never to a reopened PDF.
        // The caller hashes the current document once, outside the page loop.
        func resolve(original: NSString, on page: PDFPage, digest: String, book: UUID) -> NSRange? {
            guard let doc = page.document, length > 0, start >= 0, start <= original.length - length else { return nil }
            let source = original.substring(with:NSRange(location:start,length:length))
            let origin = CitationOrigin(digest:digest,label:page.label ?? "",section:kind,
                                        method:"PDFKit",boxes:[box])
            let evidence = Evidence(book:book,page:doc.index(for:page),quote:source,scanned:false,
                                    offset:start,origin:origin)
            guard evidence.anchorID == id, let offset = evidence.reanchored(on:page,digest:digest)?.offset
            else { return nil }
            return NSRange(location:offset,length:length)
        }
    }

    static func anchors(_ sheet: PaperPage, book: UUID) -> [Anchor] {
        var output: [Anchor] = []
        func add(_ span: PaperSpan, _ kind: String) {
            guard let id = span.evidence(book:book,page:sheet,section:kind).anchorID else { return }
            output.append(Anchor(id:id,kind:kind,start:span.start,length:span.range.length,box:span.box))
        }
        for span in sheet.blocks { add(span,"passage") }
        for table in sheet.tables {
            for group in table.groups ?? [] { add(group.title,"group") }
            for span in table.rows.joined().compactMap({$0}) { add(span,"cell") }
        }
        for item in sheet.figures { add(item.caption,"figure") }
        for label in sheet.axisLabels ?? [] { add(label,"axis") }
        for eq in sheet.equations ?? [] {
            add(eq.source,eq.imageOnly ? "number" : "equation")
            if let tag = eq.marker { add(tag,"number") }
        }
        return output
    }

    static func classify(_ text: String) -> String {
        let sample = text.prefix(6000).lowercased()
        if sample.contains("systematic review") || sample.contains("meta-analysis") { return "Evidence synthesis" }
        if sample.contains("methods") && sample.contains("results") { return "Empirical study" }
        if sample.contains("chapter") { return "Book or chapter" }
        if sample.contains("abstract") { return "Article" }
        return "Unclassified"
    }
    static func csv(_ line: String) -> String? {
        let fields: [String]
        if line.contains("\t") { fields = line.components(separatedBy:"\t") }
        else if line.contains("|") { fields = line.components(separatedBy:"|") }
        else { fields = line.components(separatedBy:"  ").filter { !$0.isEmpty } }
        guard fields.count > 1 else { return nil }
        return csvFields(fields)
    }
    static func csvFields(_ cells: [String]) -> String {
        cells.map { field in
            let value = field.trimmingCharacters(in: .whitespacesAndNewlines)
            let prefix = value.first.map { "=+-@".contains($0) } == true ? "'" : ""
            return "\"" + prefix + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",")
    }
    static func process(_ book: Book, library: Library, output: URL, restored: Bool = false) async throws -> String {
        let doc = try library.read(book)
        let digest = try Maintenance.hash(library.file(book))
        let folder = output.appendingPathComponent(book.id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var kind = "Unclassified", scans = 0, figures = 0, tables = 0
        var series: PaperTableSeries?, links: [String] = [], equations = 0
        var section = "Body"
        var markdown = "# " + book.title + "\n"
        for n in 0..<doc.pageCount {
            guard let page = doc.page(at:n) else { throw LocalError("Unreadable page \(n+1).") }
            let hints = await TableGeometry.hints(page)
            try autoreleasepool {
                let base = folder.appendingPathComponent("page-\(n+1)")
                let sheet = try PaperPage.read(page,number:n,digest:digest,section:&section,hints:hints)
                let part = PaperTableSeries.Part(sheet)
                let appended = part.map { series?.append($0,digest:digest) == true } ?? false
                if !appended {
                    if let link = try series?.write(in:folder) { links.append(link) }
                    series = part.map { PaperTableSeries(digest:digest,parts:[$0]) }
                }
                if sheet.scanned { scans += 1 }
                else { try (page.string ?? "").write(to:base.appendingPathExtension("original.txt"),atomically:true,encoding:.utf8) }
                if kind == "Unclassified" { kind = classify(sheet.markdown) }
                try JSONEncoder().encode(sheet).write(to:base.appendingPathExtension("json"),options:.atomic)
                try JSONEncoder().encode(anchors(sheet,book:book.id))
                    .write(to:base.appendingPathExtension("anchors.json"),options:.atomic)
                markdown += "\n\n" + sheet.markdown
                var csv = sheet.tables.map(\.csv)
                var body = sheet.blocks.map(\.text)
                if csv.isEmpty { csv = body.filter { $0.contains("\t") || $0.contains("|") }.compactMap { Self.csv($0) } }
                if !csv.isEmpty {
                    tables += csv.count
                    try csv.joined(separator:"\r\n").write(to:base.appendingPathExtension("csv"),atomically:true,encoding:.utf8)
                }
                for grid in sheet.tables { body.append(grid.markdown) }
                for (i,equation) in (sheet.equations ?? []).enumerated() {
                    try Task.checkCancellation()
                    let path = folder.appendingPathComponent("page-\(n+1)-equation-\(i+1).png")
                    try equation.crop.png(page).write(to:path,options:.atomic)
                    if !sheet.scanned && !restored, let draft = equation.latex {
                        try draft.write(to:path.deletingPathExtension().appendingPathExtension("tex"),
                                        atomically:true,encoding:.utf8)
                    }
                    equations += 1
                }
                for fig in sheet.figures {
                    figures += 1
                    let path = folder.appendingPathComponent("figure-\(figures)")
                    try fig.caption.text.write(to:path.appendingPathExtension("txt"),atomically:true,encoding:.utf8)
                    try fig.png(page).write(to:path.appendingPathExtension("png"),options:.atomic)
                }
                try body.joined(separator:"\n").write(to:base.appendingPathExtension("txt"),atomically:true,encoding:.utf8)
            }
        }
        if let link = try series?.write(in:folder) { links.append(link) }
        if !links.isEmpty { markdown += "\n\n## Continued tables\n\n" + links.joined(separator:"\n\n") }
        try markdown.write(to:folder.appendingPathComponent("Document.md"),atomically:true,encoding:.utf8)
        let summary = "\(book.title) · \(kind) · \(doc.pageCount) pages · \(scans) OCR · \(figures) figure candidates · \(tables) table candidates · \(links.count) continued tables · \(equations) equation candidates"
        try summary.write(to: folder.appendingPathComponent("Summary.txt"), atomically: true, encoding: .utf8)
        return summary
    }
}

extension Research {
    func extract(_ book: Book, library: Library, output: URL) async throws -> String {
        try await Extraction.process(book, library: library, output: output)
    }
}
