import PDFKit

enum Extraction {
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
    static func process(_ book: Book, library: Library, output: URL) throws -> String {
        let doc = try library.read(book)
        let digest = try Maintenance.hash(library.file(book))
        let folder = output.appendingPathComponent(book.id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var kind = "Unclassified", scans = 0, figures = 0, tables = 0
        var section = "Body"
        var markdown = "# " + book.title + "\n"
        for n in 0..<doc.pageCount {
            try autoreleasepool {
                guard let page = doc.page(at:n) else { throw LocalError("Unreadable page \(n+1).") }
                let base = folder.appendingPathComponent("page-\(n+1)")
                let sheet = try PaperPage.read(page,number:n,digest:digest,section:&section)
                if sheet.scanned { scans += 1 }
                else { try (page.string ?? "").write(to:base.appendingPathExtension("original.txt"),atomically:true,encoding:.utf8) }
                if kind == "Unclassified" { kind = classify(sheet.markdown) }
                try JSONEncoder().encode(sheet).write(to:base.appendingPathExtension("json"),options:.atomic)
                markdown += "\n\n" + sheet.markdown
                var csv = sheet.tables.map(\.csv)
                var body = sheet.blocks.map(\.text)
                if csv.isEmpty { csv = body.filter { $0.contains("\t") || $0.contains("|") }.compactMap { Self.csv($0) } }
                if !csv.isEmpty {
                    tables += csv.count
                    try csv.joined(separator:"\r\n").write(to:base.appendingPathExtension("csv"),atomically:true,encoding:.utf8)
                }
                for grid in sheet.tables { body.append(grid.markdown) }
                for fig in sheet.figures {
                    figures += 1
                    let path = folder.appendingPathComponent("figure-\(figures)")
                    try fig.caption.text.write(to:path.appendingPathExtension("txt"),atomically:true,encoding:.utf8)
                    try fig.png(page).write(to:path.appendingPathExtension("png"),options:.atomic)
                }
                try body.joined(separator:"\n").write(to:base.appendingPathExtension("txt"),atomically:true,encoding:.utf8)
            }
        }
        try markdown.write(to:folder.appendingPathComponent("Document.md"),atomically:true,encoding:.utf8)
        let summary = "\(book.title) · \(kind) · \(doc.pageCount) pages · \(scans) OCR · \(figures) figure candidates · \(tables) table candidates"
        try summary.write(to: folder.appendingPathComponent("Summary.txt"), atomically: true, encoding: .utf8)
        return summary
    }
}

extension Research {
    func extract(_ book: Book, library: Library, output: URL) throws -> String {
        try Extraction.process(book, library: library, output: output)
    }
}
