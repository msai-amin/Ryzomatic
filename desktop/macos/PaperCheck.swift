import SwiftUI
import PDFKit
import AVFoundation
import Vision
import CryptoKit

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
        let source = try VerifiedStream.requested()
        let urls = try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)
            .filter { $0.pathExtension.lowercased() == "pdf" }.sorted { $0.path < $1.path }
        try check(urls.count == 100,"Expected 100 PDFs")
        let baseline = URL(fileURLWithPath:".build/930/p1-anchors.json")
        let expected = CommandLine.arguments.contains("--verify-anchors")
            ? try JSONDecoder().decode(Set<String>.self,from:Data(contentsOf:baseline)) : nil
        var moved: [(URL,Evidence)] = []
        var equationSpans = 0
        var pages = 0, native = 0, grids = 0, inMarkdown = 0, unplaced = 0
        var cells = 0, matched = 0, captions = 0, located = 0, axes = 0
        var anchors = Set<String>()
        var isolated = Set<String>()
        let worker = CommandLine.arguments.contains("--raw-reader")
        try check(!worker || source != nil,"Raw reader requires source archive")
        var foundArchive = false
        for (i,url) in urls.enumerated() {
            try autoreleasepool {
                guard let doc = PDFDocument(url:url), doc.pageCount > 0 else { throw LocalError("Unreadable PDF") }
                let digest = try Maintenance.hash(url)
                if source?.digest == digest { foundArchive = true }
                var requests = [Int:[RawAudit.Quote]]()
                let id = UUID()
                var section = "Body"
                for n in 0..<doc.pageCount {
                    try autoreleasepool {
                        pages += 1
                        guard let original = doc.page(at:n) else { throw LocalError("Missing page") }
                        let replacement = try source?.recover(original,digest:digest,url:url)
                        defer { withExtendedLifetime(replacement) {} }
                        let page = replacement?.page(at:n) ?? original
                        let sheet = try PaperPage.read(page,number:n,digest:digest,section:&section)
                        guard !sheet.scanned, let text = page.string else { return }
                        native += 1
                        let warnings = sheet.markdown.components(separatedBy:"> Table candidate: check placement")
                        unplaced += warnings.count-1
                        for warning in warnings.dropFirst() {
                            print("PLACEMENT",url.lastPathComponent,n+1,warning.prefix(350))
                        }
                        func trace(_ span: PaperSpan, original: Bool = true) -> Bool {
                            let evidence = span.evidence(book:id,page:sheet,section:"Probe")
                            if original {
                                let key = "\(digest):\(n):\(span.start):\(span.end)"
                                anchors.insert(key)
                                if worker && source?.digest == digest {
                                    requests[n,default:[]].append(.init(text:span.text,rect:span.rect))
                                } else if worker { isolated.insert(key) }
                                if expected?.contains(key) == false { moved.append((url,evidence)) }
                            }
                            return evidence.locate(in:text) == span.range && !span.rect.isEmpty &&
                                page.selection(for:span.range)?.bounds(for:page).intersects(span.rect) == true
                        }
                        for eq in sheet.equations ?? [] {
                            for span in [eq.source,eq.marker].compactMap({$0}) {
                                try check(trace(span,original:false),"Untraceable equation in \(url.lastPathComponent) page \(n+1)")
                                equationSpans += 1
                            }
                        }
                        for label in sheet.axisLabels ?? [] {
                            try check(trace(label),"Lost vertical axis evidence")
                            axes += 1
                        }
                        for table in sheet.tables {
                            grids += 1
                            if sheet.markdown.contains(table.markdown) { inMarkdown += 1 }
                            for group in table.groups ?? [] {
                                cells += 1
                                if trace(group.title) { matched += 1 }
                            }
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
                if worker, let source, source.digest == digest {
                    let fresh = try RawAudit.read(url,source:source,quotes:requests,
                                                  order:requests.keys.sorted(),count:doc.pageCount)
                    isolated.formUnion(fresh)
                }
            }
            if (i+1).isMultiple(of:10) {
                print("METRIC papers",i+1,"pages",pages,"native",native,"Markdown",inMarkdown,"of",grids,
                      "review placement",unplaced,"cells",matched,"of",cells,"axes",axes,"captions",located,"of",captions)
                fflush(stdout)
            }
        }
        try check(source == nil || foundArchive,"No corpus PDF matched the source archive")
        try check(cells > 0 && captions > 0 && matched*100 >= cells*99 && located*100 >= captions*99,
                  "Source location below 99%")
        try check(inMarkdown == grids,"Missing grid in Markdown")
        try check(unplaced == 0,"Unresolved table placement warnings")
        print("METRIC located equation spans",equationSpans)
        if CommandLine.arguments.contains("--record-anchors") {
            try JSONEncoder().encode(anchors.sorted()).write(to:baseline,options:.withoutOverwriting)
        } else if let expected {
            let missing = expected.subtracting(anchors)
            print("METRIC source anchors",expected.count-missing.count,"of",expected.count,"new",anchors.subtracting(expected).count)
            if worker {
                print("METRIC isolated anchors",expected.intersection(isolated).count,"of",expected.count,
                      "new",isolated.subtracting(expected).count)
                fflush(stdout)
                try check(isolated == expected,"Changed isolated raw keys")
            }
            // Report independently relocated quotes separately. A successful
            // reopening does not turn a changed raw offset into an exact hit.
            var recovered = Set<String>()
            for (url,evidence) in moved {
                guard let reopened = PDFDocument(url:url), let page = reopened.page(at:evidence.page),
                      let text = page.string, let range = evidence.locate(on:page),
                      (text as NSString).substring(with:range).utf16.elementsEqual(evidence.quote.utf16),
                      let origin = evidence.origin,
                      let bounds = evidence.selection(on:page,range:range)?.bounds(for:page),
                      origin.boxes.contains(where:{ $0.rect.intersects(bounds) }) else { continue }
                let key = "\(origin.digest):\(evidence.page):\(range.location):\(NSMaxRange(range))"
                if missing.contains(key) { recovered.insert(key) }
            }
            print("METRIC verified relocations",recovered.count,"of",missing.count)
            for key in missing.sorted() { print("RAW MISMATCH",key) }
            fflush(stdout)
            try check(missing.isEmpty,"Lost source anchors: \(missing.sorted().prefix(3))")
        }
    }

    // Some PDFKit text streams change with page access order. Check physical
    // identity independently of the stricter raw-offset corpus checkpoint.
    @MainActor static func orderCheck(_ url: URL) throws {
        let digest = try Maintenance.hash(url)
        let source = try VerifiedStream.requested()
        let prepare = CommandLine.arguments.contains("--prepare-viewer")
        let opening = prepare ? try source.map { try VerifiedStream.ViewerReader(url,source:$0) } : nil
        defer { opening?.close() }
        let first = try opening?.document()
        if prepare { _ = NSApplication.shared }
        let viewer = CommandLine.arguments.contains("--viewer") ? PDFView(frame:NSRect(x:0,y:0,width:768,height:900)) : nil
        let isolated = CommandLine.arguments.contains("--raw-reader")
        try check(!isolated || viewer != nil,"Use --viewer for paired raw checks")
        let reuse = CommandLine.arguments.contains("--reuse-document")
        try check(!reuse || viewer != nil,"Document reuse requires PDFView")
        try check(!prepare || (viewer != nil && source != nil && !isolated),
                  "Viewer preflight requires the ordinary viewer and archive")
        func open(_ index: Int? = nil) throws -> PDFDocument? {
            if let opening { return try opening.document(only:index) }
            return PDFDocument(url:url)
        }
        let session = reuse ? try first ?? open() : nil
        try check(!reuse || session != nil,"Failed to open viewer document")
        try check(viewer == nil || source != nil,"Viewer test requires the saved archive")
        try check(source == nil || source?.digest == digest,"Mismatched source archive")
        var reference: [String:Int]?
        let book = UUID()
        var saved: [Int:(NSString,[Extraction.Anchor])] = [:]
        var baseline = Set<String>()
        let audit = CommandLine.arguments.contains("--verify-anchors")
        if audit {
            let file = URL(fileURLWithPath:".build/930/p1-anchors.json")
            baseline = try JSONDecoder().decode(Set<String>.self,from:Data(contentsOf:file))
                .filter { $0.hasPrefix(digest+":") }
            try check(!baseline.isEmpty,"Missing raw baseline for this document")
        }
        var historical = [String:String]()
        var identities = [String:String]()
        var rawFailures = [String]()
        var bindingFailures = [String]()
        for order in ["sequential","reverse","direct"] {
            let initial = order == "sequential" ? first : nil
            guard let doc = try session ?? initial ?? (order == "direct" ? PDFDocument(url:url) : open())
            else { throw LocalError("Missing PDF") }
            var anchors: [String:Int] = [:]
            var rawHits = 0, moved = 0
            var bindings = Set<String>()
            var requests = [Int:[RawAudit.Quote]]()
            var displayed = 0, redirected = 0
            var section = "Body"
            let pages = Array(0..<doc.pageCount)
            for n in order == "reverse" ? pages.reversed() : pages {
                try autoreleasepool {
                    guard let input = order == "direct" && !reuse ? try open(n) : doc,
                          let originalPage = input.page(at:n) else {
                        throw LocalError("Missing native page")
                    }
                    let replacement = prepare || reuse || CommandLine.arguments.contains("--no-stream-retry") ? nil :
                        try source?.recover(originalPage,digest:digest,url:url)
                    defer { withExtendedLifetime(replacement) {} }
                    let page = replacement?.page(at:n) ?? originalPage
                    if let viewer, viewer.document !== page.document { viewer.document = page.document }
                    guard let raw = page.string as NSString? else { throw LocalError("Missing native text") }
                    let sheet = try PaperPage.read(page,number:n,digest:digest,section:&section)
                    var spans = sheet.figures.map(\.caption) + (sheet.axisLabels ?? [])
                    for table in sheet.tables {
                        spans += table.rows.joined().compactMap { $0 }
                        spans += (table.groups ?? []).map(\.title)
                    }
                    if let (original,entries) = saved[n] {
                        for entry in entries {
                            guard let range = entry.resolve(original:original,on:page,digest:digest,book:book)
                            else { throw LocalError("Cannot verify saved \(entry.kind) on page \(n+1)") }
                            if range.location != entry.start { moved += 1 }
                            try check(spans.contains { span in
                                span.range == range && span.evidence(book:book,page:sheet,section:"Order").anchorID == entry.id
                            },"Reopened anchor changed identity")
                        }
                    } else {
                        let entries = Extraction.anchors(sheet,book:book).filter {
                            ["group","cell","axis","figure"].contains($0.kind)
                        }
                        try check(entries.count == spans.count,"Incomplete export")
                        saved[n] = (raw,entries)
                    }
                    for span in spans {
                        if isolated { requests[n,default:[]].append(.init(text:span.text,rect:span.rect)) }
                        try check(raw.substring(with:span.range).utf16.elementsEqual(span.text.utf16) &&
                                  page.selection(for:span.range)?.bounds(for:page).intersects(span.rect)==true,
                                  "Invalid source after reopening")
                        var evidence = span.evidence(book:UUID(),page:sheet,section:"Order check")
                        guard let key = evidence.anchorID else { throw LocalError("Missing stable ID") }
                        anchors[key,default:0] += 1
                        let offsetKey = "\(digest):\(n):\(span.start):\(span.end)"
                        if let source {
                            if let range = source.savedRange(span,on:page,digest:digest) {
                                let address = "\(digest):\(n):\(range.location):\(NSMaxRange(range))"
                                bindings.insert(address)
                                if let viewer {
                                    try check(identities[address] == nil || identities[address] == key,
                                              "Viewer address changed identity")
                                    identities[address] = key
                                    evidence.offset = range.location
                                    guard let target = ViewerCitation.reveal(evidence,digest:digest,in:viewer),
                                          target.saved.offset == range.location, target.liveRange == span.range,
                                          target.selection.bounds(for:page).intersects(span.rect) else {
                                        throw LocalError("Invalid viewer selection on page \(n+1) at \(span.start)")
                                    }
                                    displayed += 1
                                    if range != target.liveRange { redirected += 1 }
                                }
                            } else {
                                print("UNBOUND",n,span.start,span.end)
                            }
                        }
                        if baseline.contains(offsetKey) {
                            rawHits += 1
                            try check(historical[offsetKey] == nil || historical[offsetKey] == key,
                                      "Historical offset maps to conflicting anchors")
                            historical[offsetKey] = key
                        }
                        evidence.offset = nil
                        try check(evidence.locate(on:page) == span.range,"Unable to relocate \(span.start) on page \(n+1)")
                    }
                }
            }
            if reference == nil { reference = anchors }
            try check(!anchors.isEmpty && anchors == reference,"Changed text or geometry: \(order)")
            print("PASS",order,anchors.values.reduce(0,+),"literal anchors with matching bounds")
            print("METRIC moved saved anchors",moved)
            if viewer != nil {
                print("METRIC PDFView",order,displayed,"verified selections",redirected,"live changes")
                try check(displayed == baseline.count,"Unverified viewer selections")
                if prepare { try check(redirected == 0 && moved == 0,"Prepared viewer changed raw ranges") }
                if reuse { try check(moved == 0 && viewer?.document === session,"In-session viewer drift") }
            }
            if audit {
                print("METRIC raw",order,rawHits,"of",baseline.count)
                if isolated, let source {
                    let indices = requests.keys.sorted()
                    let route = order == "direct" ? indices.filter { $0.isMultiple(of:2) } + indices.filter { !$0.isMultiple(of:2) }
                        : (order == "reverse" ? indices.reversed() : indices)
                    let keys = try RawAudit.read(url,source:source,quotes:requests,order:route,count:doc.pageCount)
                    print("METRIC isolated",order,keys.intersection(baseline).count,"of",baseline.count)
                    for key in baseline.subtracting(keys).sorted() { print("ISOLATED MISS",key.dropFirst(digest.count)) }
                    if keys != baseline { rawFailures.append("isolated "+order) }
                }
                if source != nil {
                    print("METRIC archive",order,bindings.intersection(baseline).count,"of",baseline.count)
                    if bindings != baseline { bindingFailures.append(order) }
                    if rawHits != baseline.count { rawFailures.append(order) }
                    fflush(stdout)
                }
            }
        }
        if audit {
            print("METRIC observed historical keys across orders",historical.count,"of",baseline.count)
            for key in baseline.subtracting(historical.keys).sorted() { print("UNOBSERVED",key) }
            try check(bindingFailures.isEmpty,"Unverified archive positions: \(bindingFailures)")
            try check(rawFailures.isEmpty,"Lost raw offsets: \(rawFailures)")
        }
    }

    // Compare the reopened PDF text, not Vision's internal transcript. The
    // references are never passed to the recognizer or the cleanup filters.
    static func scanChecks(_ root: URL, development: Bool) throws {
        let fresh = CommandLine.arguments.contains("--fresh-scans")
        try check(!fresh || !development,"Fresh and development scans must be scored separately")
        var dir = URL(fileURLWithPath:fresh ? ".build/930/p1-eval/unseen-books" : ".build/930/scans")
        var ids = fresh ? "a006 b013 c015 d011 e009 f012 g006 h011 i012 j006" : development
            ? "a014 a018 a087 b017 b028 b030 c017 c020 c053 d015 d018 d054"
            : "e011 e022 e066 f014 f021 f055 g008 g017 g041 h017 h020 h050 i014 i020 i037 j008 j012 j074"
        var suffix = ".tiff"
        #if SCAN_TRACE
        let external = CommandLine.arguments.contains("--external-scans")
        if external {
            try check(!fresh && !development,"Run external scans separately")
            dir = URL(fileURLWithPath:".build/930/p1-eval/external")
            ids = "nbsreport4274 mp240p9 nbsspecialpublication305supp1"
            suffix = ".tif"
            var hash = SHA256()
            for id in ids.split(separator:" ") {
                hash.update(data:try Data(contentsOf:dir.appendingPathComponent(String(id)+suffix)))
            }
            try check(hash.finalize().map { String(format:"%02x",$0) }.joined() ==
                      "b2cb0570113fe9714299de785240b61371dac8e6c7e5389c08e4336c6b956098","External scans changed")
        }
        #endif
        if fresh {
            var hash = SHA256()
            for id in ids.split(separator:" ") {
                for ext in [".tiff",".txt"] {
                    hash.update(data:try Data(contentsOf:dir.appendingPathComponent(String(id)+ext)))
                }
            }
            let key = hash.finalize().map { String(format:"%02x",$0) }.joined()
            try check(key == "3176a2237000495359d0ecc73950c5cdffae59f5c72368d98eca1cabfbbc1d64",
                      "Changed fresh scan cohort")
        }
        func words(_ text: String) -> [String] {
            PageLayout.searchText(text).lowercased().precomposedStringWithCompatibilityMapping
                .split(whereSeparator:{ !$0.isLetter && !$0.isNumber }).map(String.init)
        }
        func edits(_ a: [String], _ b: [String]) -> Int {
            var row = Array(0...b.count)
            for (i,x) in a.enumerated() {
                var next = [i+1]
                for (j,y) in b.enumerated() {
                    next.append(min(next[j]+1,row[j+1]+1,row[j]+(x == y ? 0 : 1)))
                }
                row = next
            }
            return row[b.count]
        }
        var errors = 0, count = 0, pages = 0
        for id in ids.split(separator:" ").map(String.init) {
            try autoreleasepool {
                let url = dir.appendingPathComponent(id+suffix)
                guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
                      let image = CGImageSourceCreateImageAtIndex(src,0,nil) else { throw LocalError("Missing scan \(id)") }
                let pdf = root.appendingPathComponent(id+".pdf")
                var rect = CGRect(x:0,y:0,width:CGFloat(image.width)*72/300,height:CGFloat(image.height)*72/300)
                guard let context = CGContext(pdf as CFURL,mediaBox:&rect,nil) else { throw LocalError("Create scan PDF") }
                context.beginPDFPage(nil)
                context.draw(image,in:rect)
                context.endPDFPage()
                context.closePDF()
                let digest = try Maintenance.hash(pdf)
                guard let doc = PDFDocument(url:pdf), let page = doc.page(at:0),
                      (page.string ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
                else { throw LocalError("Not an image-only PDF: \(id)") }
                let target = root.appendingPathComponent(id+"-restored.pdf")
                try ScanRestore.restore(doc,pages:[0],rotation:0,contrast:PaperRecipe().contrast,
                                        levelShadows:CommandLine.arguments.contains("--shadows"),destination:target)
                guard let restored = PDFDocument(url:target), restored.pageCount==1,
                      let result = restored.page(at:0), let text = result.string, !text.isEmpty,
                      let selection = result.selection(for:NSRange(location:0,length:1)),
                      selection.bounds(for:result).intersects(result.bounds(for:.cropBox))
                else { throw LocalError("Not searchable: \(id)") }
                try check(try Maintenance.hash(pdf)==digest,"Changed original \(id)")
                let output = words(text)
                try check(!output.isEmpty,"No words: \(id)")
                #if SCAN_TRACE
                print("REOPEN",id,SHA256.hash(data:Data(output.joined(separator:" ").utf8)))
                if external {
                    print("EXTERNAL",id,output.count)
                    pages += 1
                    return
                }
                #endif
                let reference = try String(contentsOf:dir.appendingPathComponent(id+".txt"),encoding:.utf8)
                let truth = words(reference)
                try check(!truth.isEmpty,"No reference: \(id)")
                let n = edits(truth,output)
                print("SCAN",id,"errors",n,"of",truth.count,"output",output.count)
                fflush(stdout)
                errors += n
                count += truth.count
                pages += 1
            }
        }
        #if SCAN_TRACE
        if external { try check(pages==3,"Incomplete external scans"); return }
        #endif
        print("METRIC scans",pages,"errors",errors,"of",count,"WER",Double(errors)/Double(count))
        try check(count > 0 && errors*10 < count,"Restored PDF word error rate reached 10%")
    }

    static func groupedFixture(_ url: URL) throws {
        var frame = CGRect(x:0,y:0,width:620,height:780)
        guard let c = CGContext(url as CFURL,mediaBox:&frame,nil) else { throw LocalError("Create grouped PDF") }
        func line(_ value: String, _ x: Int, _ y: Int, _ size: CGFloat = 16) {
            let attr = NSAttributedString(string:value,attributes:[.font:NSFont.systemFont(ofSize:size)])
            c.textPosition = CGPoint(x:x,y:y)
            CTLineDraw(CTLineCreateWithAttributedString(attr),c)
        }
        for upperStub in [true,false] {
            c.beginPDFPage(nil)
            line("Chapter 1 Results",38,714,24)
            line("Table 1. Values by cohort",38,660)
            line("Cohort",38,upperStub ? 610 : 584)
            line("Control",187,610)
            line("Exposed",408,610)
            for (i,row) in [["Mean","SD","Mean","SD"],["14","1.2","14","1.8"],
                            ["18","","20","2.4"],["30","2.1","35","4.8"]].enumerated() {
                let y = 584-26*i
                if i>0 { line(["North","West","South"][i-1],38,y) }
                for (j,value) in row.enumerated() where !value.isEmpty {
                    line(value,[148,261,373,486][j],y)
                }
            }
            line("Observations were recorded at baseline.",38,441)
            c.endPDFPage()
        }
        c.closePDF()
    }

    // Separate, offline diagnostic against the verified olmOCR-Bench labels.
    // Compare case-sensitive full expressions, not substrings or image locations.
    static func independentChecks() async throws {
        struct Reference: Decodable {
            let pdf, checked, type: String
            let math, cell, up, down, left, right: String?
        }
        let base = URL(fileURLWithPath:".build/930/independent")
        func references(_ name: String) throws -> [Reference] {
            let data = try Data(contentsOf:base.appendingPathComponent(name+".jsonl"))
            return try data.split(separator:10).map { try JSONDecoder().decode(Reference.self,from:Data($0)) }
                .filter { $0.checked == "verified" }
        }
        let math = try references("old_scans_math").filter { $0.type=="math" && $0.math != nil }
        let numeric = try references("table_tests").filter { r in
            r.cell?.wholeMatch(of:#/[+-]?[0-9]+(?:\.[0-9]+)?/#) != nil &&
                [r.up,r.down,r.left,r.right].contains(where:{ $0 != nil })
        }
        let groups = Dictionary(grouping:numeric,by:\.pdf)
        let reserve = CommandLine.arguments.contains("--reserve")
        let selected = groups.keys.sorted {
            (-(groups[$0]?.count ?? 0),$0) < (-(groups[$1]?.count ?? 0),$1)
        }.dropFirst(reserve ? 12 : 0).prefix(12)
        let tableRefs = selected.flatMap { groups[$0] ?? [] }
        let samples = Dictionary(grouping:reserve ? tableRefs : math+tableRefs,by:\.pdf)
        try check(math.count==458 && tableRefs.count==(reserve ? 40 : 60) &&
                  samples.count==(reserve ? 12 : 48),"Unexpected reference revision")
        var drafts = 0, exact = 0, adjacent = 0, cells = 0, found = 0, grids = 0, scanned = 0
        func norm(_ s: String) -> String { s.filter { !$0.isWhitespace } }
        for path in samples.keys.sorted() {
            let url = base.appendingPathComponent(path)
            guard url.standardizedFileURL.path.hasPrefix(base.standardizedFileURL.path+"/"),
                  url.pathExtension=="pdf", let doc = PDFDocument(url:url), doc.pageCount == 1,
                  let page = doc.page(at:0) else { throw LocalError("Missing reference page: \(path)") }
            let hints = await TableGeometry.hints(page,forceOCR:true)
            try autoreleasepool {
                var section = "Body"
                let sheet = try PaperPage.read(page,number:0,digest:Maintenance.hash(url),section:&section,forceOCR:true,hints:hints)
                guard let raw = sheet.ocrText as NSString? else { throw LocalError("Missing OCR") }
                var latex = (sheet.equations ?? []).compactMap(\.latex).map(norm)
                if path.hasPrefix("old_scans_math/") { drafts += latex.count }
                else {
                    grids += sheet.tables.count
                    if sheet.tables.contains(where:{ $0.numericOnly == true }) { scanned += 1 }
                }
                for grid in sheet.tables {
                    for span in grid.rows.joined().compactMap({$0}) {
                        try check(raw.substring(with:span.range).utf16.elementsEqual(span.text.utf16) &&
                                  !span.rect.isEmpty,"Invalid independent table evidence")
                    }
                }
                for ref in samples[path] ?? [] {
                    if let expected = ref.math {
                        if let i = latex.firstIndex(of:norm(expected)) {
                            exact += 1
                            latex.remove(at:i)
                        }
                        continue
                    }
                    guard let cell = ref.cell else { throw LocalError("Missing table reference") }
                    if (raw as String).matches(of:#/[+−-]?\d+(?:\.\d+)?/#).contains(where:{ $0.output==cell }) { found += 1 }
                    var hit = false, pair = false
                    for grid in sheet.tables {
                        let rows = grid.rows
                        for (r,row) in rows.enumerated() {
                            for c in row.indices where row[c]?.text == cell {
                                hit = true
                                let neighbors = [(r-1,c,ref.up),(r+1,c,ref.down),(r,c-1,ref.left),(r,c+1,ref.right)]
                                if neighbors.allSatisfy({ y,x,value in
                                    value == nil || (rows.indices.contains(y) && rows[y].indices.contains(x) &&
                                                     rows[y][x]?.text == value)
                                }) { pair = true }
                            }
                        }
                    }
                    if hit { cells += 1 }
                    if pair { adjacent += 1 }
                }
            }
            print("INDEPENDENT",path,"exact",exact,"pairs",adjacent)
            fflush(stdout)
        }
        if !reserve { print("METRIC math",exact,"of",math.count,"drafts",drafts) }
        print("METRIC table raw",found,"grid cells",cells,
              "verified pairs",adjacent,"of",tableRefs.count,"grids",grids,"dense pages",scanned)
    }

    // A review value is not a source span. Accept a single grouping space
    // only in a numeric panel with matching row and column conventions.
    static func groupedValue(_ raw: String, row: [String], column: [String], readings: [String]) -> String? {
        guard let match = raw.wholeMatch(of: #/([1-9][0-9]{0,2}), ([0-9]{3})/#),
              readings == [raw,raw] else { return nil }
        for peers in [row,column] {
            guard peers.contains(where: { $0.wholeMatch(of: #/[1-9][0-9]{0,2},[0-9]{3}/#) != nil }),
                  peers.allSatisfy({ !$0.contains(",") ||
                      $0.wholeMatch(of: #/[1-9][0-9]{0,2}, ?[0-9]{3}(\.[0-9]+)?/#) != nil }) else { return nil }
        }
        return "\(match.1),\(match.2)"
    }

    static func groupedReadings(_ page: PDFPage, grid: PaperGrid) throws -> [Int:String] {
        guard grid.numericOnly == true, grid.indexedCells.isEmpty, page.rotation == 0 else { return [:] }
        let frame = page.bounds(for:.cropBox)
        var values: [Int:String] = [:]
        for (i,row) in grid.rows.enumerated() {
            for (j,cell) in row.enumerated() {
                guard let cell, cell.text.contains(", ") else { continue }
                var readings: [String] = []
                for side: CGFloat in [3000,3900] {
                    let thumb = page.thumbnail(of:CGSize(width:side,height:side),for:.cropBox)
                    guard let image = thumb.cgImage(forProposedRect:nil,context:nil,hints:nil) else { break }
                    let sx = CGFloat(image.width)/frame.width, sy = CGFloat(image.height)/frame.height
                    let area = CGRect(x:(cell.rect.minX-frame.minX)*sx,y:(frame.maxY-cell.rect.maxY)*sy,
                                      width:cell.rect.width*sx,height:cell.rect.height*sy)
                    let rect = area.insetBy(dx:-4,dy:-2).integral
                    guard CGRect(x:0,y:0,width:image.width,height:image.height).contains(rect),
                          let crop = image.cropping(to:rect) else { break }
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.usesLanguageCorrection = false
                    try VNImageRequestHandler(cgImage:crop).perform([request])
                    guard let results = request.results, results.count == 1,
                          let word = results[0].topCandidates(1).first, word.confidence >= 0.9 else { break }
                    readings.append(word.string)
                }
                let across = row.indices.filter { $0 != j }.compactMap { row[$0]?.text }
                let down = grid.rows.indices.filter { $0 != i }.compactMap { grid.rows[$0][j]?.text }
                if let value = groupedValue(cell.text,row:across,column:down,readings:readings) {
                    values[cell.start] = value
                    print("SCIENCE verified grouping",cell.start,cell.text,"value",value)
                }
            }
        }
        return values
    }

    // Visually transcribed before running Vision. Y coordinates are measured
    // down from the top on a 940-point preview, not from the hidden PDF text.
    static func scienceChecks(_ root: URL, development: Bool) async throws {
        struct Sample {
            let page: Int
            let anchors: [String]
            let tags: [Int:Int]
            init(_ page: Int, _ a: String, _ b: String, _ tags: [Int:Int] = [:]) {
                self.page = page; anchors = [a,b]; self.tags = tags
            }
        }
        let papers: [(String,[Sample])] = [
            ("5/jresv5n2p481_A2b",[.init(1,"calorimetric","481"),.init(3,"analysis","483"),
                .init(5,"mercury","485",[2:422,3:476,4:627,5:662,6:709,7:762,8:818]),
                .init(21,"observer","501")]),
            ("11/jresv11n5p691_A2b",[.init(1,"specific volumes","691"),.init(4,"deviation charts","694"),
                .init(9,"carbon dioxide","699"),.init(10,"saturation line","700",[5:370,6:453,7:514,8:590])]),
            ("14/jresv14n4p393_A1b",[.init(1,"refractometry","393"),.init(2,"tolerances","394"),
                .init(3,"elasticity","395"),.init(13,"pressure","405",[23:208])]),
            ("32/jresv32n1p39_A1b",[.init(1,"optical glass","39"),.init(3,"auxiliary table","41",[1:345,2:693,3:754]),
                .init(4,"linear interpolation","42",[4:114]),.init(5,"coefficients","remarks")])
        ]
        var anchors = 0, pages = 0, hits = 0, seen = 0, expected = 0, spans = 0, crops = 0
        var denseMismatches: [String] = []
        let verifyGroups = CommandLine.arguments.contains("--verified-groups")
        let stableMarkers = CommandLine.arguments.contains("--stable-markers")
        let reviewMarkers = stableMarkers || CommandLine.arguments.contains("--review-markers")
        if stableMarkers { try MarkerReview.checks() }
        var addedHits = 0, addedSeen = 0
        var standaloneHits = 0, standaloneSeen = 0
        if verifyGroups {
            let peers = ["12,345"]
            for (raw,across,down,reads,expected) in [
                ("21, 450",peers,peers,["21, 450","21, 450"],"21,450" as String?),
                ("21, 450",[],peers,["21, 450","21, 450"],nil),
                ("21, 450",peers,["2,50"],["21, 450","21, 450"],nil),
                ("21, 450",peers,peers,["21, 450","21, 451"],nil),
                ("21, 450",peers,peers,["21, 450"],nil),
                ("21, 45",peers,peers,["21, 45","21, 45"],nil),
                ("21,  450",peers,peers,["21,  450","21,  450"],nil)
            ] {
                try check(groupedValue(raw,row:across,column:down,readings:reads)==expected,
                          "Invalid grouped number decision")
            }
        }
        for (name,samples) in (development ? papers.prefix(2) : papers.suffix(2)) {
            let url = URL(fileURLWithPath:".build/930/science/"+name+".pdf")
            let digest = try Maintenance.hash(url)
            guard let doc = PDFDocument(url:url) else { throw LocalError("Missing \(name)") }
            let input = root.appendingPathComponent("image-only.pdf")
            var box = CGRect(x:0,y:0,width:612,height:792)
            guard let writer = CGContext(input as CFURL,mediaBox:&box,nil) else { throw LocalError("Scan writer") }
            for sample in samples {
                try autoreleasepool {
                    guard let page = doc.page(at:sample.page-1),
                          let image = page.thumbnail(of:CGSize(width:3000,height:3000),for:.cropBox)
                            .cgImage(forProposedRect:nil,context:nil,hints:nil) else { throw LocalError("Science page") }
                    box = CGRect(origin:.zero,size:page.bounds(for:.cropBox).size)
                    let data = Data(bytes:&box,count:MemoryLayout<CGRect>.size)
                    writer.beginPDFPage([kCGPDFContextMediaBox as String:data] as CFDictionary)
                    writer.draw(image,in:box)
                    writer.endPDFPage()
                }
            }
            writer.closePDF()
            let inputHash = try Maintenance.hash(input)
            guard let scan = PDFDocument(url:input), scan.pageCount==samples.count else { throw LocalError("Raster PDF") }
            let target = root.appendingPathComponent("searchable.pdf")
            try ScanRestore.restore(scan,pages:Array(samples.indices),rotation:0,contrast:PaperRecipe().contrast,destination:target)
            guard let result = PDFDocument(url:target),result.pageCount==scan.pageCount else { throw LocalError("Restore science PDF") }
            var section = "Body"
            var previous: PaperTableSeries?
            for (i,sample) in samples.enumerated() {
                guard let page = scan.page(at:i) else { throw LocalError("Missing page") }
                let hints = await TableGeometry.hints(page)
                try autoreleasepool {
                    guard (page.string ?? "").isEmpty,
                          let restored = result.page(at:i), let text = restored.string, !text.isEmpty
                    else { throw LocalError("Invalid scan or empty restored page") }
                    let words = " " + PageLayout.searchText(text).lowercased()
                        .split(whereSeparator:{ !$0.isLetter && !$0.isNumber }).joined(separator:" ") + " "
                    let missing = sample.anchors.filter { !words.contains(" "+$0+" ") }
                    anchors += sample.anchors.count-missing.count
                    pages += 1
                    let sheet = try PaperPage.read(page,number:i,digest:inputHash,section:&section,hints:hints)
                    guard sheet.scanned, let raw = sheet.ocrText as NSString? else { throw LocalError("No Vision transcript") }
                    let frame = page.bounds(for:.cropBox)
                    var found = Set<Int>()
                    for eq in sheet.equations ?? [] {
                        for span in [eq.source,eq.marker].compactMap({$0}) {
                            try check(raw.substring(with:span.range)==span.text && span.rect.intersects(frame),
                                      "Untraceable scientific evidence")
                            spans += 1
                        }
                        guard let number = eq.number.flatMap(Int.init) else { continue }
                        seen += 1
                        if eq.imageOnly { crops += 1 }
                        let png = try eq.crop.png(page)
                        try check(NSImage(data:png) != nil,"Missing equation crop")
                        let y = (frame.maxY-eq.source.rect.midY)/frame.height*940
                        if let printed = sample.tags[number], abs(y-Double(printed)) <= 17 { found.insert(number) }
                    }
                    expected += sample.tags.count
                    hits += found.count
                    if reviewMarkers {
                        let a = try MarkerReview.observe(page,size:3000)
                        let b = try MarkerReview.observe(page,size:2200)
                        let proposals: [PaperEquation]
                        if stableMarkers {
                            let c = try MarkerReview.observe(page,size:2600)
                            proposals = MarkerReview.consensus([a,b,c],excluding:sheet.equations ?? [],frame:frame)
                            for eq in MarkerReview.consensus([a,b,c],excluding:[],frame:frame) {
                                standaloneSeen += 1
                                let y = (frame.maxY-eq.source.rect.midY)/frame.height*940
                                if let number = eq.number.flatMap(Int.init), let printed = sample.tags[number],
                                   abs(y-Double(printed)) <= 17 { standaloneHits += 1 }
                            }
                        } else {
                            proposals = MarkerReview.corroborate(a,b,excluding:sheet.equations ?? [],frame:frame)
                        }
                        for eq in proposals {
                            guard eq.imageOnly, eq.latex == nil, let number = eq.number.flatMap(Int.init),
                                  NSImage(data:try eq.crop.png(page)) != nil else {
                                throw LocalError("Untraceable image-only marker")
                            }
                            addedSeen += 1
                            let y = (frame.maxY-eq.source.rect.midY)/frame.height*940
                            if let printed = sample.tags[number], abs(y-Double(printed)) <= 17 { addedHits += 1 }
                        }
                        if !proposals.isEmpty {
                            print("REVIEW",name,sample.page,"image-only tags",proposals.compactMap(\.number))
                        }
                    }
                    print("SCIENCE",name,sample.page,"missing",missing,"located",found.sorted(),
                          "of",sample.tags.keys.sorted(),"tables",sheet.tables.count,
                          "captions",sheet.tableCaptions?.map { $0.key + ($0.continuation == nil ? "" : "+") } ?? [])
                    if let part = PaperTableSeries.Part(sheet) {
                        if development && sample.page==10 {
                            guard let dense = sheet.tables.first(where:{ $0.numericOnly == true }) else {
                                throw LocalError("Missed dense scan")
                            }
                            try check(dense.header.count == 8 && dense.rows.count == 6 &&
                                      dense.rows[1][2]==nil && dense.rows[2][6]==nil &&
                                      dense.indexedCells.isEmpty,"Dense scan alignment")
                            let verified = verifyGroups ? try groupedReadings(page,grid:dense) : [:]
                            for (row, col, expectedText) in [(1,1,"206,400"),(1,3,"206,360"),(1,7,"50.10"),(2,7,"21.69")] {
                                let actual = dense.rows[row][col].map { verified[$0.start] ?? $0.text }
                                if actual != expectedText {
                                    denseMismatches.append("Dense scan [\(row),\(col)] expected \(expectedText), got \(actual ?? "<empty>")")
                                }
                            }
                            for span in dense.rows.joined().compactMap({$0}) {
                                try check(raw.substring(with:span.range).utf16.elementsEqual(span.text.utf16) &&
                                          frame.intersects(span.rect),"Missing dense evidence")
                            }
                            try check(previous?.append(part,digest:inputHash)==true && previous?.canCombine==false,
                                      "Changed columns on continued scan must not combine")
                        }
                        previous = PaperTableSeries(digest:inputHash,parts:[part])
                    } else {
                        try check(!development || sample.page != 10,"Missing scan continuation")
                        previous = nil
                    }
                    fflush(stdout)
                }
            }
            try check(try Maintenance.hash(input)==inputHash && Maintenance.hash(url)==digest,"Changed science document")
        }
        print("SCIENCE pages",pages,"anchors",anchors,"of",pages*2,"numbered",hits,"of",expected,"proposals",seen,"image only",crops,"spans",spans)
        if reviewMarkers {
            print(stableMarkers ? "REVIEW with consensus" : "REVIEW with two-scale markers",
                  hits+addedHits,"of",expected,"proposals",seen+addedSeen)
            try check(addedHits == addedSeen,"Unverified supplemental marker")
            if stableMarkers {
                print("REVIEW no base detections",standaloneHits,"of",expected,"proposals",standaloneSeen)
                fflush(stdout)
                try check(standaloneHits == standaloneSeen && standaloneHits == expected,
                          "Incomplete or erroneous standalone equation detections")
            }
        }
        fflush(stdout)
        try check(pages==8 && anchors*10>=pages*2*9 && (hits+addedHits)*5>=expected*4 &&
                  hits*10>=seen*9 && (!reviewMarkers || hits+addedHits == expected),
                  "Scientific page anchors, number location or precision below gate")
        try check(denseMismatches.isEmpty,denseMismatches.joined(separator:"; "))
    }

    static func continuedChecks(_ library: Library) async throws -> Book {
        for (input,expected) in [("E = mc²","E=mc^{2}"),("x₁ = √(a²+b²)","x_{1}=\\sqrt{a^{2}+b^{2}}"),
                                 ("ΔG = ΔH − TΔS","\\Delta G=\\Delta H-T\\Delta S"),
                                 ("y=(a+b)/(c-d)","y=\\frac{a+b}{c-d}"),
                                 ("f(t) = sin(t) + t^12","f(t)=\\sin (t)+t^{12}")] {
            try check(PaperMath.latex(input)==expected,"Unexpected conversion: \(input) -> \(PaperMath.latex(input) ?? "none")")
        }
        for value in ["a = x + \\input{file}","y = x + (8","y = x% + b","E = x^","x = a & b"] {
            try check(PaperMath.latex(value)==nil,"Invalid formula accepted")
        }
        let book = Book(name:"Measurements.pdf",ext:"pdf")
        let url = library.file(book)
        var frame = CGRect(x:0,y:0,width:600,height:760)
        guard let writer = CGContext(url as CFURL,mediaBox:&frame,nil) else { throw LocalError("Create series") }
        func draw(_ text: String, _ x: Int, _ y: Int) {
            writer.textPosition = CGPoint(x:x,y:y)
            let attr = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:16)])
            CTLineDraw(CTLineCreateWithAttributedString(attr),writer)
        }
        let formulas = ["y = x + 5","E = mc²","ΔG = ΔH − TΔS"]
        for i in 0..<6 {
            writer.beginPDFPage(nil)
            let id = [12,12,12,13,13,14][i]
            let suffix = [0,3].contains(i) ? "" : " (continued)"
            draw("Table \(id). Experimental measurements"+suffix,44,680)
            let rows = [["Sample","Mean",i==4 ? "Median" : "SD"],["Batch \(i+1)","23","1.2"],
                        ["Blank \(i+1)","","0.7"]]
            for (r,row) in rows.enumerated() {
                for (j,item) in row.enumerated() where !item.isEmpty {
                    draw(item,[44,238,411][j],630-r*26)
                }
            }
            if i < formulas.count {
                draw(formulas[i],222,480)
                draw("(\(i+1))",525,480)
            }
            draw("The reported mean = 23 for all batches.",44,400)
            writer.endPDFPage()
        }
        writer.closePDF()
        let digest = try Maintenance.hash(url)
        guard let doc = PDFDocument(url:url) else { throw LocalError("Read series") }
        let folder = library.root.appendingPathComponent(book.id.uuidString)
        _ = try await Extraction.process(book,library:library,output:library.root)
        func text(_ name: String) throws -> String {
            try String(contentsOf:folder.appendingPathComponent(name),encoding:.utf8)
        }
        let csv = try text("table-pages-1-3.csv").components(separatedBy:"\r\n")
        let markdown = try text("table-pages-1-3.md")
        try check(try text("page-2-equation-1.tex")=="E=mc^{2}","Native superscript draft export")
        try check(csv.count == 7 && csv[0]==Extraction.csvFields(["File page","UTF-16 offset","Sample","Mean","SD"]) &&
                  markdown.components(separatedBy:"| Sample |").count==2 &&
                  markdown.contains("Blank 3 |  | 0.7") && (try text("Document.md")).contains("table-pages-1-3.md"),
                  "Duplicate headers, broken link or shifted empty field")
        try check(try text("table-pages-4-5.md").contains("kept separate") &&
                  !FileManager.default.fileExists(atPath:folder.appendingPathComponent("table-pages-4-5.csv").path) &&
                  !FileManager.default.fileExists(atPath:folder.appendingPathComponent("table-pages-4-6.json").path),
                  "Joined conflicting schema or number")
        var items: [PaperTableSeries.Part] = []
        for i in formulas.indices {
            let sheet = try JSONDecoder().decode(PaperPage.self,from:Data(contentsOf:folder.appendingPathComponent("page-\(i+1).json")))
            guard let page = doc.page(at:i), let raw = page.string as NSString?,
                  let eq = sheet.equations?.first, sheet.equations?.count==1,
                  !eq.imageOnly, eq.source.text==formulas[i], eq.number==String(i+1),
                  let part = PaperTableSeries.Part(sheet), let grid = part.grid else {
                throw LocalError("Scientific fixture \(i): \(sheet.equations ?? [])")
            }
            try check(raw.substring(with:eq.source.range)==eq.source.text && eq.region.rect.contains(eq.source.rect) &&
                      NSImage(contentsOf:folder.appendingPathComponent("page-\(i+1)-equation-1.png")) != nil,
                      "Untraceable equation")
            items.append(part)
            let anchor = eq.source.evidence(book:book.id,page:sheet,section:"Equation")
            let anchors = try JSONDecoder().decode([Extraction.Anchor].self,from:Data(contentsOf:folder.appendingPathComponent("page-\(i+1).anchors.json")))
            try check(anchors.contains { $0.id == anchor.anchorID && $0.start == eq.source.start &&
                $0.kind=="equation" },"Missing equation anchor")
            for (r,row) in grid.rows.dropFirst().enumerated() {
                let fields = [String(i+1),String(row[0]!.start)] + row.map { $0?.text ?? "" }
                try check(csv[1+2*i+r]==Extraction.csvFields(fields) &&
                          raw.substring(with:row[0]!.range)==row[0]!.text,"Invalid continued row")
            }
        }
        var series = PaperTableSeries(digest:digest,parts:[items[0]])
        try check(!series.append(items[2],digest:digest) && !series.append(items[1],digest:"other"),
                  "Crossed page gap or document boundary")
        var section = "Body"
        let ocr = try PaperPage.read(doc.page(at:0)!,number:0,digest:digest,section:&section,forceOCR:true)
        guard let detected = ocr.equations?.first, let raw = ocr.ocrText as NSString?,
              raw.substring(with:detected.source.range)==detected.source.text &&
              [detected.source.text,detected.alternate].compactMap({ $0?.filter { !$0.isWhitespace } }).contains("y=x+5")
        else { throw LocalError("Simple OCR equation: \(ocr.equations ?? [])") }
        print("OCR case check",detected.source.text,"alternate",detected.alternate ?? "none")
        try check(detected.alternate == nil || detected.latex == nil,"Disagreement auto-transcribed")
        try check(try Maintenance.hash(url)==digest,"Mutated scientific source")
        print("PASS P1 three-page series and refusals, native equations, OCR, image and source spans")
        return book
    }

    static func restorationChecks() throws {
        try check(ScanRestore.consensus([0.02,-0.03]) == 0 &&
                  ScanRestore.consensus([0.0002,0.0003]) == 0 &&
                  abs(ScanRestore.consensus([0.05,0.051,0.049,-0.16])-0.05) < 0.0001,
                  "Deskew accepted inconsistent, negligible or outlying slopes")
        let frame = CGRect(x:0,y:0,width:220,height:80)
        func patch(_ value: CGFloat, _ x: Int, _ width: Int) -> CIImage {
            CIImage(color:CIColor(red:value,green:value,blue:value))
                .cropped(to:CGRect(x:x,y:0,width:width,height:80))
        }
        let sheet = patch(0.012,45,4).composited(over:patch(0.18,0,110))
            .composited(over:patch(0.9,0,220))
        let result = ScanRestore.clean(sheet,contrast:1,levelShadows:true)
        let context = CIContext(options:[.useSoftwareRenderer:true])
        func sample(_ image: CIImage, _ x: Int) -> Int {
            var rgba = [UInt8](repeating:0,count:4)
            context.render(image,toBitmap:&rgba,rowBytes:4,bounds:CGRect(x:x,y:40,width:1,height:1),
                           format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
            return Int(rgba[0])
        }
        let paper = sample(result,24), ink = sample(result,46)
        try check(result.extent==frame && paper > sample(sheet,24)+35 && paper-ink > 100 &&
                  abs(sample(result,166)-sample(sheet,166)) < 3,
                  "Shadow leveling lost ink or changed bright paper: paper \(paper), ink \(ink)")
        print("PASS P1 deskew consensus, shadow reduction, ink contrast and highlights")
    }

    static func complexTableChecks(_ root: URL) throws {
        let url = root.appendingPathComponent("Panels.pdf")
        var frame = CGRect(x:0,y:0,width:620,height:580)
        guard let c = CGContext(url as CFURL,mediaBox:&frame,nil) else { throw LocalError("Create panels PDF") }
        func draw(_ text: String, _ x: Int, _ y: Int) {
            let style: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:14)]
            c.textPosition = CGPoint(x:x,y:y)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:style)),c)
        }
        c.beginPDFPage(nil)
        draw("Table 2. Adjusted scores",32,536)
        draw("Pre",184,488)
        draw("Post",414,488)
        let rows = [["Site","Mean","SD","Mean","SD","N"],["A","11","","10","3","50"],
                    ["B","","1","12","4","40"],["C","13","2","","5","25"],["D","12","3","14","",""]]
        for (r,row) in rows.enumerated() {
            for (i,value) in row.enumerated() where !value.isEmpty {
                draw(value,[32,128,230,320,420,520][i],460-25*r)
            }
        }
        draw("Follow-up analysis.",32,282)
        c.endPDFPage()
        c.closePDF()
        guard let doc = PDFDocument(url:url), let p = doc.page(at:0), let raw = p.string as NSString?
        else { throw LocalError("Open panels PDF") }
        var section = "Body"
        let sheet = try PaperPage.read(p,number:0,digest:Maintenance.hash(url),section:&section)
        guard let table = sheet.tables.first, sheet.tables.count == 1,
              table.header == ["Site","Pre / Mean","Pre / SD","Post / Mean","Post / SD","Post / N"],
              table.groups?.map(\.count) == [2,3], table.rows.count==5,
              let tail = table.rows[3][5], table.label(for:tail) == "Row: C · Column: Post / N"
        else { throw LocalError("Unequal panel reconstruction: \(sheet.markdown)") }
        for (r,row) in table.rows.enumerated() {
            try check(row.map { $0?.text ?? "" } == rows[r],"Shifted panel cells")
            for span in row.compactMap({$0}) {
                try check(raw.substring(with:span.range)==span.text,"Shifted panel offset")
            }
        }
        try check(sheet.markdown.components(separatedBy:table.markdown).count == 2 &&
                  !sheet.markdown.contains("check placement") &&
                  sheet.markdown.hasSuffix("Follow-up analysis.") &&
                  table.csv.contains(Extraction.csvFields(rows[4])),"Panel placement or export")
        var bands = [table.groups!.map(\.title)] + table.rows.map { $0.compactMap { $0 } }
        bands.removeLast(2)
        try check(TableGeometry.detect(bands).isEmpty,"Unsupported sparse columns accepted")

        func scales(vertical: Bool, different: Bool) -> PaperGrid {
            let bands = ["Frequency","0.8","0.6"].enumerated().map { i,value in
                (0..<3).map { j in
                    let h = vertical ? (i==0 ? 40 : 14) : 10
                    let rect = CGRect(x:120*j,y:240-24*i,width:vertical ? 9 : 45,height:h)
                    return PaperSpan(text:different && i==2 && j==1 ? "0.5" : value,start:30*i+j*10,box:.init(rect))
                }
            }
            return PaperGrid(rows:bands)
        }
        try check(scales(vertical:true,different:false).repeatedVerticalScale &&
                  !scales(vertical:false,different:false).repeatedVerticalScale &&
                  !scales(vertical:true,different:true).repeatedVerticalScale,"Axis discrimination")
        print("PASS P1 unequal sparse groups, citation, placement and repeated chart scales")
    }

    static func groupedChecks(_ library: Library) async throws -> Book {
        let book = Book(name:"Groups.pdf",ext:"pdf")
        let url = library.file(book)
        try groupedFixture(url)
        let doc = try library.read(book)
        let digest = try Maintenance.hash(url)
        let names = ["Cohort","Control / Mean","Control / SD","Exposed / Mean","Exposed / SD"]
        var section = "Body"
        for i in 0..<2 {
            guard let page = doc.page(at:i), let raw = page.string as NSString? else { throw LocalError("Grouped fixture") }
            let sheet = try PaperPage.read(page,number:i,digest:digest,section:&section)
            guard sheet.tables.count == 1, let grid = sheet.tables.first,
                  grid.header == names, grid.rows.count == 4, grid.rows[2][2] == nil,
                  let first = grid.rows[1][1], let second = grid.rows[1][3],
                  let groups = grid.groups, groups.count == 2 else {
                throw LocalError("Grouped table \(i): \(sheet.markdown)")
            }
            try check(grid.label(for:first) == "Row: North · Column: Control / Mean" &&
                      grid.label(for:second) == "Row: North · Column: Exposed / Mean" &&
                      first.text == second.text && first.range != second.range,"Ambiguous metric binding")
            for span in groups.map(\.title) + grid.rows.flatMap({$0}).compactMap({$0}) {
                try check(raw.substring(with:span.range)==span.text &&
                          page.selection(for:span.range)?.bounds(for:page).intersects(span.rect)==true,
                          "Synthetic text or bounds in grouped source")
            }
            try check(sheet.markdown.components(separatedBy:grid.markdown).count == 2 &&
                      sheet.markdown.contains("| West | 18 |  | 20 | 2.4 |") &&
                      sheet.markdown.contains("Observations were recorded") &&
                      !sheet.blocks.contains(where: { $0.text=="Control" || $0.text=="Exposed" }) &&
                      grid.csv.hasPrefix(Extraction.csvFields(names)+"\r\n"),"Grouped export duplication or loss")
            let decoded = try JSONDecoder().decode(PaperGrid.self,from:JSONEncoder().encode(grid))
            try check(decoded == grid,"Grouped geometry JSON")
            let old = try JSONDecoder().decode(PaperGrid.self,from:JSONEncoder().encode(PaperGrid(rows:grid.rows)))
            try check(old.groups == nil && old.label(for:second)==nil,"Assigned an unverified parent")
            let lower = grid.rows[0].compactMap { $0 }
            let left = groups[0].title, right = groups[1].title
            let shifted = PaperSpan(text:left.text,start:left.start,box:.init(left.rect.offsetBy(dx:70,dy:0)))
            let duplicate = PaperSpan(text:left.text,start:right.start,box:right.box)
            try check(TableGeometry.groupedHeader([shifted,right],lower)==nil &&
                      TableGeometry.groupedHeader([left,duplicate],lower)==nil,"Inferred ambiguous groups")
        }
        let index = Research()
        _ = try await index.index(book,in:library)
        let passages = await index.passages(book.id)
        let cells = passages.flatMap { $0.origin?.cells ?? [] }
        try check(cells.filter { $0.label=="Row: North · Column: Exposed / Mean" && $0.span.text=="14" }.count==2,
                  "Index lost grouped source labels")
        print("PASS P1 grouped headers, sparse rows, source offsets, JSON, Markdown, CSV and index")
        let archive = library.root.appendingPathComponent("\(book.id).research.plist")
        var saved = try PropertyListSerialization.propertyList(from:Data(contentsOf:archive),format:nil) as! [String:Any]
        var oldRows = saved["passages"] as! [[String:Any]]
        for i in oldRows.indices {
            var origin = oldRows[i]["origin"] as! [String:Any]
            origin.removeValue(forKey:"cells")
            oldRows[i]["origin"] = origin
        }
        saved["passages"] = oldRows
        let legacy = try PropertyListSerialization.data(fromPropertyList:saved,format:.binary,options:0)
        try legacy.write(to:archive,options:.atomic)
        let cached = Research()
        _ = try await cached.index(book,in:library)
        let before = await cached.passages(book.id)
        try check(before.allSatisfy { $0.origin?.cells == nil },"Not testing a legacy index")
        let firstPage = doc.page(at:0)!
        let current = try PaperPage.read(firstPage,number:0,digest:digest,section:&section)
        let wrong = try PaperPage.read(firstPage,number:0,digest:"changed",section:&section)
        try await cached.refreshTableLabels(wrong,source:firstPage.string!,book:book,library:library)
        try await cached.refreshTableLabels(current,source:"stale",book:book,library:library)
        try check(try Data(contentsOf:archive)==legacy,"Rewrote mismatched archive")
        _ = try await PaperTools().inspect(book,library:library,page:0,research:cached)
        let updated = await cached.passages(book.id)
        let reopened = Research()
        _ = try await reopened.index(book,in:library)
        let persisted = await reopened.passages(book.id)
        try check(before.count==updated.count && updated.count==persisted.count &&
                  zip(before,updated).allSatisfy({ $0.text==$1.text && $0.vector==$1.vector && $0.start==$1.start }) &&
                  updated.flatMap({ $0.origin?.cells ?? [] }) == persisted.flatMap({ $0.origin?.cells ?? [] }) &&
                  updated.contains(where: { $0.page==0 && $0.origin?.cells != nil }) &&
                  updated.filter({ $0.page==1 }).allSatisfy({ $0.origin?.cells == nil }),"Unsafe table index update")
        print("PASS P1 legacy index refresh, digest, text, page isolation and persistence")

        let sample = PaperSpan(text:"😀 North 14",start:17,box:.init(CGRect(x:0,y:0,width:200,height:20)))
        let words = TableGeometry.ocrTokens(sample) { range in
            let index = NSRange(range,in:sample.text).location
            return CGRect(x:CGFloat(index*15),y:0,width:25,height:20)
        }
        try check(words.map(\.start)==[17,20,26] && words.last?.text=="14","OCR UTF-16 mapping")
        try check(TableGeometry.ocrTokens(sample) { _ in sample.rect } == [sample] &&
                  TableGeometry.ocrTokens(sample) { _ in nil } == [sample],"Guessed OCR geometry")
        let sheet = try PaperPage.read(doc.page(at:0)!,number:0,digest:digest,section:&section,forceOCR:true)
        guard sheet.scanned, let raw = sheet.ocrText as NSString?, raw.contains("Control"),
              let grid = sheet.tables.first, grid.header == names, grid.rows.count==4,
              grid.rows[2][2]==nil, let cell = grid.rows[1][3],
              grid.label(for:cell)=="Row: North · Column: Exposed / Mean"
        else { throw LocalError("OCR grouped fixture: \(sheet.markdown)") }
        for span in (grid.groups ?? []).map(\.title) + grid.rows.flatMap({$0}).compactMap({$0}) {
            try check(!span.rect.isEmpty && raw.substring(with:span.range)==span.text,"Untraceable OCR cell")
        }
        let decoded = try JSONDecoder().decode(PaperPage.self,from:JSONEncoder().encode(sheet))
        try check(decoded.ocrText==sheet.ocrText && decoded.tables.first==grid,"OCR export lost source")
        let output = library.root.appendingPathComponent("RestoredGroups.pdf")
        try ScanRestore.restore(doc,pages:[0],rotation:0,contrast:PaperRecipe().contrast,
                                levelShadows:true,destination:output)
        guard let reopened = PDFDocument(url:output), let restored = reopened.page(at:0) else {
            throw LocalError("Missing restored table")
        }
        let copy = try PaperPage.read(restored,number:0,digest:Maintenance.hash(output),section:&section)
        try check(!copy.scanned && copy.digest != digest && copy.tables.first?.header == names &&
                  copy.tables.first?.markdown == grid.markdown &&
                  !copy.markdown.contains("check placement"),"Restoration changed table: \(copy.markdown)")
        try check(try Maintenance.hash(url)==digest,"Grouped fixture was modified")
        print("PASS P1 Vision OCR source mapping and searchable table round trip",grid.header,grid.rows.count)
        return book
    }

    @MainActor static func main() async throws {
        // AppKit initialization itself affects native text order on some PDFs.
        // Keep the isolated archive reader headless, not the UI or Vision tests.
        if !CommandLine.arguments.contains("--source-archive") ||
            (CommandLine.arguments.contains("--viewer") && !CommandLine.arguments.contains("--prepare-viewer")) {
            _ = NSApplication.shared
        }
        if CommandLine.arguments.contains("--independent") {
            try await independentChecks()
            return
        }
        if let i = CommandLine.arguments.firstIndex(of:"--order-check"), i+1 < CommandLine.arguments.count {
            try orderCheck(URL(fileURLWithPath:CommandLine.arguments[i+1]))
            return
        }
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
        if CommandLine.arguments.contains("--science") {
            try await scienceChecks(root,development:CommandLine.arguments.contains("--dev"))
            return
        }
        if CommandLine.arguments.contains("--scans") || CommandLine.arguments.contains("--fresh-scans") {
            try scanChecks(root,development:CommandLine.arguments.contains("--dev"))
            return
        }
        try restorationChecks()
        try streamChecks(root)
        try MarkerReview.checks()
        try complexTableChecks(root)
        let measurements = try await continuedChecks(library)
        let grouped = try await groupedChecks(library)
        if CommandLine.arguments.contains("--p1") { return }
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
        try check(!TableGeometry.layout(tokens,source:rotated.string!).tables.isEmpty,"Page rotation lost the table")
        let wide = PaperSpan(text:"Combined",start:999,box:.init(grid.rows[0][1]!.rect.union(grid.rows[0][2]!.rect)))
        let bands = grid.rows.map { $0.compactMap { $0 } } + [[grid.rows[3][0]!,wide]]
        let joinedGrid = TableGeometry.detect(bands).first
        try check(joinedGrid?.merged?[999] == 2 && joinedGrid?.label(for:wide) == nil &&
                  joinedGrid?.visibleColumns(in:4) == [0,1] && joinedGrid?.visibleColumns(in:2) == [0,1,2],
                  "Merged column was inferred or sparse columns hidden")
        let ref = cell.evidence(book:book.id,page:sheet,section:"Table")
        let raw = doc.page(at:0)!.string!
        var moved = ref
        moved.offset = (raw as NSString).range(of:"14").location
        try check(ref.anchorID != nil && moved.anchorID == ref.anchorID &&
                  moved.locate(on:doc.page(at:0)!) == cell.range &&
                  moved.selection(on:doc.page(at:0)!,range:cell.range)?.string == "14",
                  "Stale offset selected a different 14")
        let oldCell = PaperSpan(text:cell.text,start:moved.offset!,box:cell.box)
        moved.origin?.cells = [.init(span:oldCell,label:"Treatment"),
                               .init(span:PaperSpan(text:"14",start:oldCell.start,box:wide.box),label:"Wrong row")]
        let page = doc.page(at:0)!
        let repaired = moved.reanchored(on:page,digest:hash)
        let view = PDFView(frame:NSRect(x:0,y:0,width:600,height:800))
        view.document = doc
        let session = ViewerCitation.Session(document:doc,book:book.id,digest:hash)
        let displayed = ViewerCitation.reveal(moved,digest:hash,in:view)
        try check(session.matches(moved,in:view) && displayed?.liveRange == cell.range &&
                  displayed?.saved.offset == moved.offset && displayed?.saved.anchorID == ref.anchorID &&
                  view.currentSelection?.bounds(for:page).intersects(cell.rect) == true,
                  "Viewer failed to resolve repeated value")
        try check(ViewerCitation.reveal(moved,digest:"different",in:view) == nil && view.currentSelection == nil,
                  "Viewer kept invalid citation")
        view.document = rotatedDoc
        try check(!session.matches(moved,in:view),"Viewer reused a replaced document")
        view.document = doc
        try check(repaired?.offset == cell.start && repaired?.anchorID == ref.anchorID &&
                  repaired?.origin?.cells == [.init(span:cell,label:"Treatment")] &&
                  moved.reanchored(on:page,digest:"wrong") == nil &&
                  moved.reanchored(on:doc.page(at:1)!,digest:hash) == nil,
                  "Moved citation lost a verified cell or accepted another source")
        let anchor = Extraction.Anchor(id:ref.anchorID!,kind:"cell",start:oldCell.start,length:2,box:cell.box)
        let broken = Extraction.Anchor(id:anchor.id,kind:"cell",start:Int.max,length:2,box:cell.box)
        try check(anchor.resolve(original:raw as NSString,on:page,digest:hash,book:book.id) == cell.range &&
                  anchor.resolve(original:raw.replacingOccurrences(of:"14",with:"15") as NSString,
                                 on:page,digest:hash,book:book.id) == nil &&
                  broken.resolve(original:raw as NSString,on:page,digest:hash,book:book.id) == nil,
                  "Saved sidecar used the wrong text stream")
        moved.origin?.boxes = [.init(doc.page(at:0)!.bounds(for:.cropBox))]
        try check(ViewerCitation.reveal(moved,digest:hash,in:view) == nil,"Viewer accepted ambiguous placement")
        print("PASS PDFView stable identity, moved duplicate, document change and ambiguity")
        try check(moved.anchorID != ref.anchorID && moved.locate(on:doc.page(at:0)!) == nil,
                  "Ambiguous geometry accepted")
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
        let showGroups = CommandLine.arguments.contains("--grouped-ui")
        let showScience = CommandLine.arguments.contains("--science-ui")
        if showScience || showGroups || CommandLine.arguments.contains("--ui") {
            let displayed = showScience ? measurements : (showGroups ? grouped : book)
            let window = NSWindow(contentRect:NSRect(x:0,y:0,width:910,height:598),styleMask:[.borderless],backing:.buffered,defer:false)
            let desk = PaperDesk(library:library,books:[displayed,other],book:displayed,count:showScience ? 6 : 2,research:research,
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
            let file = showScience ? ".build/PDF-Studio-Science.png" :
                (showGroups ? ".build/PDF-Studio-P1.png" : ".build/PDF-Studio.png")
            try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:file))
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
        let cleaned = try await tools.prepare(book,library:library,recipe:.init(extract:false,restore:true,levelShadows:true),output:root)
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
