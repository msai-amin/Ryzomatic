import SwiftUI
import PDFKit
import AVFoundation

@main struct PaperCheck {
    static func check(_ ok: Bool, _ reason: String) throws {
        if !ok { throw LocalError(reason) }
    }

    static func fixture(_ url: URL, revised: Bool = false) throws {
        var frame = CGRect(x:0,y:0,width:560,height:750)
        let properties = [kCGPDFContextAuthor as String:"Sample author"] as CFDictionary
        guard let c = CGContext(url as CFURL, mediaBox:&frame,properties) else { throw LocalError("Create PDF") }
        func line(_ text: String, _ x: Int, _ y: Int, _ size: CGFloat = 13) {
            let attributed = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:size)])
            c.textPosition = CGPoint(x:x,y:y)
            CTLineDraw(CTLineCreateWithAttributedString(attributed),c)
        }
        c.beginPDFPage(nil)
        line("Chapter 1 Methods",50,680,22)
        line("The population was recruited in Madrid.",50,645)
        line("Table 1. Response rates",50,598)
        for (i,row) in [["Group","Control","Treatment"],["East","10","14"],["West","","14"],["Central","20","31"]].enumerated() {
            for (j,v) in row.enumerated() where !v.isEmpty { line(v,[51,215,375][j],560-i*22) }
        }
        c.endPDFPage()
        c.beginPDFPage(nil)
        line("Chapter 2 Results",50,680,22)
        line(revised ? "The sample was not significant at 0.14." : "The sample was significant at 0.04.",50,635)
        c.setFillColor(red:0.1,green:0.6,blue:0.52,alpha:1)
        for i in 0..<5 { c.fill(CGRect(x:80+i*70,y:320,width:45,height:50+i*36)) }
        line("Figure 1. Response by cohort",60,284)
        c.endPDFPage()
        c.closePDF()
    }

    // This measures whether exported evidence points back to its source,
    // not whether a proposed grid or caption is semantically correct.
    static func corpus(_ directory: URL) throws {
        let urls = try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)
            .filter { $0.pathExtension.lowercased() == "pdf" }.sorted { $0.path < $1.path }
        try check(urls.count == 100,"Expected 100 PDFs")
        var pages = 0, native = 0, grids = 0, inMarkdown = 0, unplaced = 0
        var cells = 0, matched = 0, captions = 0, located = 0
        for (i,url) in urls.enumerated() {
            try autoreleasepool {
                guard let doc = PDFDocument(url:url), doc.pageCount > 0 else { throw LocalError("Unreadable PDF") }
                let digest = try Maintenance.hash(url)
                let id = UUID()
                var section = "Body"
                for n in 0..<doc.pageCount {
                    try autoreleasepool {
                        pages += 1
                        guard let page = doc.page(at:n) else { throw LocalError("Missing page") }
                        let sheet = try PaperPage.read(page,number:n,digest:digest,section:&section)
                        guard !sheet.scanned, let text = page.string else { return }
                        native += 1
                        unplaced += sheet.markdown.components(separatedBy:"> Table candidate: check placement").count-1
                        func trace(_ span: PaperSpan) -> Bool {
                            let evidence = span.evidence(book:id,page:sheet,section:"Probe")
                            return evidence.locate(in:text) == span.range && !span.rect.isEmpty &&
                                page.selection(for:span.range)?.bounds(for:page).intersects(span.rect) == true
                        }
                        for table in sheet.tables {
                            grids += 1
                            if sheet.markdown.contains(table.markdown) { inMarkdown += 1 }
                            for cell in table.rows.joined().compactMap({ $0 }) {
                                cells += 1
                                if trace(cell) { matched += 1 }
                            }
                        }
                        for figure in sheet.figures {
                            captions += 1
                            if trace(figure.caption) { located += 1 }
                        }
                    }
                }
            }
            if (i+1).isMultiple(of:10) {
                print("METRIC papers",i+1,"pages",pages,"native",native,"Markdown",inMarkdown,"of",grids,
                      "review placement",unplaced,"cells",matched,"of",cells,"captions",located,"of",captions)
                fflush(stdout)
            }
        }
        try check(cells > 0 && captions > 0 && matched*100 >= cells*99 && located*100 >= captions*99,
                  "Source location below 99%")
        try check(inMarkdown == grids,"Missing grid in Markdown")
    }

    @MainActor static func main() async throws {
        _ = NSApplication.shared
        if CommandLine.arguments.contains("--corpus") {
            try corpus(URL(fileURLWithPath:".build/927/papers"))
            return
        }
        if CommandLine.arguments.contains("--fixtures") {
            try fixture(URL(fileURLWithPath:".build/930/Example.pdf"))
            try fixture(URL(fileURLWithPath:".build/930/Revision.pdf"),revised:true)
            return
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = Library(root:root)
        _ = try library.load()
        defer { try? FileManager.default.removeItem(at:root) }
        let book = Book(name:"Trial.pdf",ext:"pdf")
        try fixture(library.file(book))
        let doc = try library.read(book)
        let hash = try Maintenance.hash(library.file(book))
        var section = "Body"
        let sheet = try PaperPage.read(doc.page(at:0)!,number:0,digest:hash,section:&section)
        try check(Extraction.csv("West\t\t14") == "\"West\",\"\",\"14\"" &&
                  Extraction.csv("West||14") == "\"West\",\"\",\"14\"" &&
                  Extraction.csv("X\t=2") == "\"X\",\"'=2\"", "Empty cells or spreadsheet escape")
        guard let grid = sheet.tables.first, grid.rows.count == 4, grid.header == ["Group","Control","Treatment"],
              grid.rows[2][1] == nil, let cell = grid.rows[2][2] else { throw LocalError("Table: \(sheet.markdown)") }
        try check(grid.label(for:cell) == "Row: West · Column: Treatment" && cell.text == "14", "Wrong column")
        let rotatedDoc = try library.read(book)
        let rotated = rotatedDoc.page(at:0)!
        rotated.rotation = 90
        let tokens = TableGeometry.tokens(rotated,text:rotated.string!,ocr:nil)
        try check(!TableGeometry.grids(tokens,source:rotated.string!).isEmpty,"Page rotation lost the table")
        let wide = PaperSpan(text:"Combined",start:999,box:.init(grid.rows[0][1]!.rect.union(grid.rows[0][2]!.rect)))
        let bands = grid.rows.map { $0.compactMap { $0 } } + [[grid.rows[3][0]!,wide]]
        let joinedGrid = TableGeometry.detect(bands).first
        try check(joinedGrid?.merged?[999] == 2 && joinedGrid?.label(for:wide) == nil,"Merged column was inferred")
        let ref = cell.evidence(book:book.id,page:sheet,section:"Table")
        let raw = doc.page(at:0)!.string!
        var duplicateHeader = grid.rows
        duplicateHeader[0][1] = duplicateHeader[0][2]
        try check(PaperGrid(rows:duplicateHeader).label(for:cell) == nil,"Duplicate header treated as unique")
        guard let paragraph = sheet.blocks.first(where: { $0.text.contains("Madrid") }) else {
            throw LocalError("Paragraph lost during reconstruction")
        }
        let folded = "😀 ﬁeld  obser-\nvation e\u{301}"
        let mapped = CitationText(folded).unique("field observation é")
        try check(mapped == NSRange(location:3,length:folded.utf16.count-3), "Reversible UTF-16 mapping")
        try check(CitationText("ﬁ ﬁ").unique("fi") == nil && CitationText("ﬁ").unique("i") == nil &&
                  CitationText("aaaa").unique("aaa") == nil, "Ambiguous and partial glyphs")
        try check(CitationText("σII -0").unique("σII σ") == nil, "Scientific symbol mismatch")
        try check(ref.selection(on:doc.page(at:0)!,range:cell.range) != nil, "Cell selection geometry")
        try check(ref.selection(on:doc.page(at:0)!,range:(raw as NSString).range(of:"14")) == nil,
                  "Wrong occurrence must not be highlighted")
        var missingAnswer = paragraph.evidence(book:book.id,page:sheet,section:"Methods")
        missingAnswer.answerSpan = "not present in this document"
        try check(missingAnswer.selection(on:doc.page(at:0)!,range:paragraph.range) == nil,
                  "Missing answer must not highlight the whole paragraph")
        let paragraphRef = paragraph.evidence(book:book.id,page:sheet,section:"Methods")
        try check(paragraphRef.locate(in:raw) == paragraph.range && !paragraph.rect.isEmpty,"Paragraph source")
        try check(ref.locate(in:raw) == cell.range && cell.start != (raw as NSString).range(of:"14").location &&
                  ref.locate(in:"Other 14 and 14") == nil && cell.rect.width > 0, "Repeated cell")
        let second = try PaperPage.read(doc.page(at:1)!,number:1,digest:hash,section:&section)
        try check(sheet.markdown.contains("## Chapter 1") && sheet.markdown.contains("| West |  | 14 |"), "Markdown")
        guard let figure = second.figures.first else { throw LocalError("Caption") }
        let png = try figure.png(doc.page(at:1)!)
        try check(png.count > 1000 && figure.caption.evidence(book:book.id,page:second,section:"Figure")
            .locate(in:doc.page(at:1)!.string!) != nil, "Figure reference")
        print("PASS M1/M2/M4 sparse grid, repeated cell offset, Markdown, paragraph and figure anchors")
        let chapters = try PaperChapters.list(doc)
        try check(chapters.map(\.pages) == [0..<1,1..<2], "Chapter bounds")
        let research = Research()
        _ = try await research.index(book,in:library)
        let passages = await research.passages(book.id)
        guard let row = passages.first(where: { $0.origin?.cells?.contains(where: { $0.span == cell }) == true })
        else { throw LocalError("Cell not indexed") }
        let narrowed = Evidence(book:book.id,page:0,quote:cell.text,scanned:false,offset:cell.start,
                                origin:row.origin,answerSpan:cell.text)
        let ambiguous = Evidence(book:book.id,page:0,quote:raw,scanned:false,offset:0,
                                 origin:row.origin,answerSpan:cell.text)
        try check(narrowed.tableCell?.label == grid.label(for:cell) && ambiguous.tableCell == nil,
                  "Ambiguous cell attributed to a row")
        let query = "Madrid significant"
        let all = await research.search(query,within:[book.id])
        try check(Set(all.map(\.page)) == [0,1],"Unscoped query did not include both chapters")
        for number in [1,0,1] {
            let scoped = await research.search(query,within:[book.id],pages:number..<(number+1))
            try check(scoped.map(\.page) == [number],"Search cache escaped chapter scope")
        }
        for broad in [false,true] {
            let evidence = try await research.expanded("Madrid significant",within:[book.id],broaden:broad,pages:1..<2)
            try check(!evidence.isEmpty && evidence.allSatisfy { $0.page == 1 && !$0.quote.contains("Madrid") }, "Chapter leakage")
        }
        print("PASS chapter retrieval including broad retry")
        let other = Book(name:"Revision.pdf",ext:"pdf")
        try fixture(library.file(other),revised:true)
        if CommandLine.arguments.contains("--ui") {
            let window = NSWindow(contentRect:NSRect(x:0,y:0,width:910,height:598),styleMask:[.borderless],backing:.buffered,defer:false)
            let desk = PaperDesk(library:library,books:[book,other],book:book,count:2,research:research,
                                 client:Ollama(bundled:true),getModel:{ "" },open:{ _ in },jump:{ _,_ in },
                                 speak:{ _ in },save:{ _ in },page:0)
            let host = NSHostingView(rootView:desk)
            window.contentView = host
            window.orderFront(nil)
            defer { window.orderOut(nil) }
            try await Task.sleep(for:.seconds(1))
            host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in:host.bounds) else { throw LocalError("No desk image") }
            host.cacheDisplay(in:host.bounds,to:bitmap)
            try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:".build/PDF-Studio.png"))
        }
        let tools = PaperTools()
        let diff = try await tools.revisions(book,other:other,library:library)
        try check(diff.count == 1 && diff[0].id == 1 && diff[0].runs.contains { $0.change == 1 && $0.text == "not" } &&
                  diff[0].runs.contains { $0.change == -1 && $0.text.contains("0.04") }, "Changes")
        let wraps = try RevisionPage.compare("signifi-\ncant −3", "significant -3", page:0)
        try check(wraps.additions+wraps.deletions == 0,"False diff")
        let narration = Narration(document:doc,page:0,selection:nil,continuous:true,endPage:1,
                                  nearby:{ _ in nil },ocr:{ _ in nil })
        var spoken = 0
        while let sentence = try await narration.next() {
            try check(sentence.page == 0,"Narration leaked")
            spoken += 1
        }
        try check(spoken > 0, "Silent chapter")
        print("PASS M5/M6 scientific differences, wrap normalization, bounded narration")
        let pages = try PaperTools.pages("2, 1",count:2)
        for invalid in ["2-1","1 2","2,2","0","1-3","1,,2"] {
            try check((try? PaperTools.pages(invalid,count:2)) == nil,"Invalid page accepted")
        }
        let result = root.appendingPathComponent("merged.pdf")
        try await tools.rewrite(source:library.file(book),pages:pages,rotation:90,append:library.file(other),
                                strip:true,destination:result)
        let joined = PDFDocument(url:result)
        try check(doc.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String == "Sample author" &&
                  joined?.documentAttributes?[PDFDocumentAttribute.authorAttribute] == nil, "Author not removed")
        try check(joined?.pageCount == 4 && joined?.page(at:0)?.rotation == 90 &&
                  joined?.page(at:0)?.string?.contains("Results") == true, "Merge/reorder/rotate")
        let damaged = root.appendingPathComponent("damaged.pdf")
        let data = try Data(contentsOf:library.file(book))
        if let marker = data.range(of:Data("%%EOF".utf8),options:.backwards) {
            try data.prefix(upTo:marker.lowerBound).write(to:damaged)
            let fixed = root.appendingPathComponent("fixed.pdf")
            try await tools.rewrite(source:damaged,destination:fixed)
            try check(PDFDocument(url:fixed)?.pageCount == 2,"Recover truncated trailer")
        } else { throw LocalError("Fixture has no trailer") }
        print("PASS M9 recovery, selection, reordering, rotation, metadata option, merge")
        let batch = try await tools.prepare(book,library:library,recipe:.init(epub:true,split:true,strip:true),output:root)
        let json = try Data(contentsOf:batch.appendingPathComponent("page-1.json"))
        let decoded = try JSONDecoder().decode(PaperPage.self,from:json)
        try check(decoded.digest == hash && decoded.number == 0 && decoded.tables.first == grid &&
                  decoded.blocks.contains(paragraph),"Export changed source identity, offsets or geometry")
        let markdown = try String(contentsOf:batch.appendingPathComponent("Document.md"),encoding:.utf8)
        try check(markdown.components(separatedBy:grid.markdown).count == 2 && markdown.contains("Chapter 2 Results"),
                  "Grid omitted or duplicated in exported Markdown")
        let csv = try String(contentsOf:batch.appendingPathComponent("page-1.csv"),encoding:.utf8)
        try check(csv == grid.csv && csv.contains("\"West\",\"\",\"14\""),"CSV columns shifted")
        for name in ["page-1.json","page-1.csv","Document.md","figure-1.png","Reading.epub","Pages-2-2.pdf","Without-document-metadata.pdf"] {
            try check(FileManager.default.fileExists(atPath:batch.appendingPathComponent(name).path), "Missing "+name)
        }
        let cleaned = try await tools.prepare(book,library:library,recipe:.init(extract:false,restore:true),output:root)
        let restored = PDFDocument(url:cleaned.appendingPathComponent("Restored.pdf"))
        try check(restored?.pageCount == 2 && restored?.page(at:0)?.string?.localizedCaseInsensitiveContains("Madrid") == true,
                  "OCR output: \(restored?.page(at:0)?.string ?? "empty")")
        print("PASS M3/M8 searchable OCR PDF, batch extraction, EPUB, figures, chapters")
        let movie = try await VisualEngine().renderFigure(png,page:1)
        let asset = AVURLAsset(url:movie.movie)
        let playable = try await asset.load(.isPlayable)
        let frames = AVAssetImageGenerator(asset:asset)
        let a = try await frames.image(at:CMTime(seconds:1,preferredTimescale:600)).image
        let b = try await frames.image(at:CMTime(seconds:4,preferredTimescale:600)).image
        try check(!CFEqual(a.dataProvider?.data,b.dataProvider?.data),"Static figure")
        let size = try await asset.loadTracks(withMediaType:.video).first?.load(.naturalSize)
        try check(playable && size == CGSize(width:1280,height:720), "Figure animation")
        try Data(contentsOf:movie.movie).write(to:URL(fileURLWithPath:".build/Figure.mp4"))
        print("PASS M7 offline figure animation")
        try check(try Maintenance.hash(library.file(book)) == hash,"Original changed")
    }
}
