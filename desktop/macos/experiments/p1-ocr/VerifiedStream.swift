import CryptoKit
import PDFKit

// Test-only experiment. A historical position is a reason to inspect a fresh
// native page, never an offset to splice into its transcript.
struct VerifiedStream {
    struct Archive: Decodable {
        struct Row: Decodable {
            let page: Int
            let text: String
            let start: Int?
            let origin: CitationOrigin?
            let scanned: Bool
        }
        let digest: String
        let passages: [Row]
    }

    struct Pin {
        let text: String
        let start: Int
        let box: CitationOrigin.Box

        func position(on page: PDFPage, digest: String, book: UUID) -> Int? {
            guard let doc = page.document, let raw = page.string as NSString? else { return nil }
            let origin = CitationOrigin(digest:digest,label:page.label ?? "",section:"Source",
                                        method:"PDFKit",boxes:[box])
            let item = Evidence(book:book,page:doc.index(for:page),quote:text,scanned:false,
                                offset:start,origin:origin)
            guard let range = item.locate(on:page),
                  raw.substring(with:range).utf16.elementsEqual(text.utf16),
                  let area = page.selection(for:range)?.bounds(for:page) else { return nil }
            let common = box.rect.intersection(area)
            guard !common.isEmpty, common.width*common.height >= 0.9*box.width*box.height,
                  common.width*common.height >= 0.9*area.width*area.height else { return nil }
            return range.location
        }
    }

    let digest: String
    let pages: [Int:[Pin]]
    let passages: [Int:[Archive.Row]]

    init(archive: Archive) {
        digest = archive.digest
        var pins: [Int:[Pin]] = [:]
        var rows: [Int:[Archive.Row]] = [:]
        for row in archive.passages {
            guard !row.scanned, row.page >= 0, let start = row.start, start >= 0,
                  start <= Int.max-row.text.utf16.count,
                  let origin = row.origin, origin.digest == archive.digest, origin.method == "PDFKit",
                  !origin.boxes.isEmpty, origin.boxes.allSatisfy({ !$0.rect.isEmpty }) else { continue }
            rows[row.page,default:[]].append(row)
            guard origin.boxes.count == 1, let box = origin.boxes.first else { continue }
            let text = row.text.last == "\n" ? String(row.text.dropLast()) : row.text
            guard !text.contains("\n"), text.utf16.count >= 16 else { continue }
            pins[row.page,default:[]].append(Pin(text:text,start:start,box:box))
        }
        pages = pins
        passages = rows
    }

    // A table label and its dot leaders can occupy separate boxes. Count
    // only non-overlapping fragments along the selected baseline.
    static func covers(_ rect: CGRect, boxes: [CitationOrigin.Box]) -> Bool {
        guard !rect.isEmpty else { return false }
        let pieces = boxes.map { $0.rect.intersection(rect) }.filter { !$0.isEmpty }
        let minimum = 0.9*rect.width*rect.height
        if pieces.contains(where:{ $0.width*$0.height >= minimum }) { return true }
        let line = pieces.filter { $0.height >= 0.9*rect.height }.sorted { $0.minX < $1.minX }
        guard zip(line,line.dropFirst()).allSatisfy({ $0.maxX <= $1.minX }) else { return false }
        return line.reduce(CGFloat.zero) { $0 + $1.width*$1.height } >= minimum
    }

    // A saved coordinate and a live PDFKit range are different addresses.
    // Resolve the whole passage containing the selection, not just a repeated
    // table value. This check is independent of native retries and gold keys.
    func savedRange(_ span: PaperSpan, on page: PDFPage, digest current: String) -> NSRange? {
        guard current == digest, let document = page.document, let text = page.string as NSString?,
              span.start >= 0, span.end <= text.length, !span.text.isEmpty,
              text.substring(with:span.range).utf16.elementsEqual(span.text.utf16),
              let rect = page.selection(for:span.range)?.bounds(for:page), !rect.isEmpty,
              rect.intersects(span.rect), let rows = passages[document.index(for:page)] else { return nil }
        var saved: NSRange?
        for row in rows {
            guard let offset = row.start, let origin = row.origin,
                  Self.covers(rect,boxes:origin.boxes) else { continue }
            let context = row.text.last == "\n" ? String(row.text.dropLast()) : row.text
            let original = context as NSString
            var start = 0
            while start < original.length {
                let relative = original.range(of:span.text,options:.literal,
                    range:NSRange(location:start,length:original.length-start))
                if relative.location == NSNotFound { break }
                start = relative.location+1
                let live = span.start-relative.location
                guard live >= 0, original.length <= text.length-live,
                      text.substring(with:NSRange(location:live,length:original.length))
                        .utf16.elementsEqual(context.utf16) else { continue }
                let match = NSRange(location:offset+relative.location,length:relative.length)
                if saved != nil { return nil }
                saved = match
            }
        }
        return saved
    }

    static func requested() throws -> Self? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of:"--source-archive") else { return nil }
        guard i+1 < args.count else { throw LocalError("Specify a saved research archive") }
        let file = URL(fileURLWithPath:args[i+1])
        let data = try Data(contentsOf:file)
        let source = Self(archive:try PropertyListDecoder().decode(Archive.self,from:data))
        guard !source.digest.isEmpty, !source.pages.isEmpty,
              args.contains("--verify-anchors"), !args.contains("--record-anchors"),
              args.contains("--corpus") || args.contains("--order-check") else {
            throw LocalError("Use a populated PDF archive with a read-only anchor check")
        }
        return source
    }

    // Use an ordinary PDFDocument. Never transfer strings between documents
    // or adjust an offset. A retry is eligible only as a whole document.
    struct Opening {
        private let bytes: Data
        private let source: VerifiedStream

        init(_ url: URL, source: VerifiedStream) throws {
            bytes = try Data(contentsOf:url)
            self.source = source
            guard SHA256.hash(data:bytes).map({String(format:"%02x",$0)}).joined() == source.digest
            else { throw LocalError("PDF changed before viewer preflight") }
        }

        func read(only target: Int?, alternate: Bool = false) throws -> PDFDocument? {
            var order = source.pages.keys.filter { target == nil || $0 == target }.sorted()
            var retained = [PDFDocument]()
            for attempt in 0..<6 {
                try Task.checkCancellation()
                let verified: PDFDocument? = try {
                    guard let doc = PDFDocument(data:bytes) else { throw LocalError("Unreadable PDF") }
                    switch attempt {
                    case 1: _ = doc.page(at:0)?.string
                    case 2: for n in order.reversed() { _ = doc.page(at:n)?.string }
                    case 3: for n in order { _ = doc.page(at:n)?.pageRef }
                    case 4: for n in 0..<doc.pageCount { _ = doc.page(at:n)?.string }
                    case 5: for n in order { _ = doc.page(at:n)?.numberOfCharacters }
                    default: break
                    }
                    for n in order {
                        guard n >= 0, n < doc.pageCount, let page = doc.page(at:n), let pins = source.pages[n]
                        else { throw LocalError("Missing archived page") }
                        if alternate { _ = page.attributedString }
                        guard let raw = page.string as NSString? else { throw LocalError("Missing native text") }
                        guard pins.allSatisfy({ pin in
                            let range = NSRange(location:pin.start,length:pin.text.utf16.count)
                            return NSMaxRange(range) <= raw.length &&
                                raw.substring(with:range).utf16.elementsEqual(pin.text.utf16)
                        }) else {
                            order = [n] + order.filter { $0 != n }
                            if CommandLine.arguments.contains("--trace-streams") {
                                print("PREFLIGHT",alternate,attempt,n)
                            }
                            if retained.count == 3 { retained.removeFirst() }
                            retained.append(doc)
                            return nil
                        }
                    }
                    return doc
                }()
                if let verified { return verified }
            }
            return nil
        }
    }

    // Synchronous test harness only. One producer owns text extraction;
    // after the handoff only the main thread can access the document.
    final class ViewerReader: @unchecked Sendable {
        private let opening: Opening
        private let submit = DispatchSemaphore(value:0)
        private let ready = DispatchSemaphore(value:0)
        private var target: Int?
        private var result: Result<PDFDocument?,Error>?
        private let stopped = NSLock()
        private var closing = false

        @MainActor init(_ url: URL, source: VerifiedStream) throws {
            opening = try Opening(url,source:source)
            Thread.detachNewThread { self.run() }
        }

        private func run() {
            while true {
                submit.wait()
                if stopped.withLock({ closing }) { return }
                result = autoreleasepool { Result { try opening.read(only:target) } }
                ready.signal()
            }
        }

        @MainActor func close() {
            stopped.withLock { closing = true }
            submit.signal()
        }

        @MainActor func document(only page: Int? = nil) throws -> PDFDocument {
            target = page
            submit.signal()
            guard ready.wait(timeout:.now()+60) == .success, let response = result
            else { throw LocalError("Viewer preflight timed out") }
            result = nil
            if let verified = try response.get() { return verified }
            // A different initialization path on the main thread can produce
            // a valid native stream. The archive checks remain identical.
            guard let fresh = try opening.read(only:page,alternate:true)
            else { throw LocalError("Unable to open a consistent native PDF stream") }
            return fresh
        }
    }

    // Retain the replacement document until the caller finishes with its page.
    func recover(_ page: PDFPage, digest current: String, url: URL) throws -> PDFDocument? {
        guard current == digest, let original = page.document else { return nil }
        let n = original.index(for:page)
        guard let candidates = pages[n], let raw = page.string as NSString? else { return nil }
        let book = UUID()
        let pins = candidates.compactMap { pin -> (Pin,Int)? in
            guard let offset = pin.position(on:page,digest:current,book:book) else { return nil }
            return (pin,offset)
        }
        guard pins.contains(where:{ $0.0.start != $0.1 }) else { return nil }
        let debug = CommandLine.arguments.contains("--trace-streams")
        if debug { print("STREAM initial",n,pins.map { $0.1 - $0.0.start }) }
        let bytes = try Data(contentsOf:url,options:.mappedIfSafe)
        guard try Maintenance.hash(url) == digest else { throw LocalError("Changed PDF while reopening") }
        var retained: [PDFDocument] = []
        for attempt in 0..<8 {
            try Task.checkCancellation()
            guard let doc = attempt.isMultiple(of:2) ? PDFDocument(url:url) : PDFDocument(data:bytes),
                  doc.pageCount == original.pageCount else { break }
            retained.append(doc)
            switch attempt / 2 {
            case 1: if n > 0 { _ = doc.page(at:n-1)?.string }
            case 2: for i in 0..<n { _ = doc.page(at:i)?.string }
            case 3: for i in ((n+1)..<doc.pageCount).reversed() { _ = doc.page(at:i)?.string }
            default: break
            }
            if debug, let next = doc.page(at:n) {
                print("STREAM option",attempt,n,pins.map { pin,_ in (pin.position(on:next,digest:current,book:book) ?? -1) - pin.start })
            }
            guard let other = doc.page(at:n), other.bounds(for:.cropBox) == page.bounds(for:.cropBox),
                  let text = other.string as NSString?, !raw.isEqual(to:text as String),
                  pins.allSatisfy({ pin,_ in pin.position(on:other,digest:current,book:book) == pin.start })
            else { continue }
            print("STREAM",n,"verified",pins.count,"on native read",attempt+1)
            return doc
        }
        print("STREAM",n,"no verified replacement",pins.count)
        return nil
    }
}

extension PaperCheck {
    static func streamChecks(_ root: URL) throws {
        let url = root.appendingPathComponent("stream.pdf")
        try fixture(url)
        let digest = try Maintenance.hash(url)
        let text = "The population was recruited in Madrid."
        guard let pdf = PDFDocument(url:url), let page = pdf.page(at:0),
              let range = (page.string as NSString?)?.range(of:text), range.location != NSNotFound,
              let box = page.selection(for:range)?.bounds(for:page) else { throw LocalError("Missing test line") }
        let origin = CitationOrigin(digest:digest,label:"1",section:"Methods",method:"PDFKit",boxes:[.init(box)])
        func row(_ start: Int, _ scanned: Bool = false) -> VerifiedStream.Archive.Row {
            .init(page:0,text:text+"\n",start:start,origin:origin,scanned:scanned)
        }
        let archive = VerifiedStream.Archive(digest:digest,passages:[
            row(range.location+1),row(-1),row(Int.max),row(range.location,true)
        ])
        let stream = VerifiedStream(archive:archive)
        try check(stream.pages[0]?.count == 1,"Accepted invalid or scanned stream pins")
        let book = UUID()
        try check(stream.pages[0]?.first?.position(on:page,digest:digest,book:book) == range.location,
                  "Returned a stale position instead of the live offset")
        let span = PaperSpan(text:text,start:range.location,box:.init(box))
        try check(stream.savedRange(span,on:page,digest:digest)?.location == range.location+1,
                  "Conflated live and archive coordinates")
        let repeated = VerifiedStream(archive:.init(digest:digest,passages:[row(0),row(1)]))
        try check(repeated.savedRange(span,on:page,digest:digest) == nil,"Accepted ambiguous source history")
        try check(stream.savedRange(span,on:page,digest:"different") == nil,"Accepted foreign coordinates")
        let half = CGRect(x:0,y:0,width:50,height:10)
        let whole = CGRect(x:0,y:0,width:105,height:10)
        try check(VerifiedStream.covers(whole,boxes:[.init(half),.init(half.offsetBy(dx:55,dy:0))]),
                  "Lost a split label")
        try check(!VerifiedStream.covers(whole,boxes:[.init(half),.init(half)]),"Counted overlapping boxes twice")
        let wrong = VerifiedStream.Pin(text:text,start:range.location,box:.init(box.offsetBy(dx:0,dy:40)))
        try check(wrong.position(on:page,digest:digest,book:book) == nil,"Accepted a misplaced quote")
        try check(try stream.recover(page,digest:"different",url:url) == nil,"Accepted a changed document")
        try check(try stream.recover(page,digest:digest,url:url) == nil,"Invented a missing native offset")
        print("PASS native stream identity, invalid offsets, OCR exclusion and physical placement")
    }
}
