import Accelerate
import NaturalLanguage
import PDFKit
import Vision

struct Passage: Codable, Sendable {
    let page: Int
    let text: String
    let vector: [Float]
    var start: Int? = nil
    var origin: CitationOrigin? = nil
    let scanned: Bool
}

struct TrialContext {
    var glossaries=[UUID:TrialGlossary]()
    var results=[Evidence]()
    var cohorts=[TrialCohort]()
    var opposingOnsets=[Evidence]()
    var studyReviews=[TrialReconstruction]()
}

// Rank contiguous sentence groups independently of the primary reader.
// Retrieval features (including numeric results) never determine polarity.
enum ContextSearch {
    private struct Candidate {
        let evidence:Evidence
        let score:Int
    }

    private static func adjacent(_ left:Passage,_ right:Passage) -> Bool {
        guard let a=left.origin, let b=right.origin, let start=left.start,
              !a.digest.isEmpty, a.digest==b.digest, left.page==right.page,
              left.scanned==right.scanned,a.method==b.method,a.column==b.column,
              a.section==b.section,a.label==b.label else { return false }
        return start+left.text.utf16.count==right.start
    }

    // Imported text can put the linked figure name in its own paragraph.
    // Use the next two blocks only to validate the boundary. Never join
    // pages or supply missing punctuation to a source citation.
    static func figureBoundaries(_ rows:[Evidence]) -> [Evidence] {
        guard rows.count>=3 else { return [] }
        var results=[Evidence]()
        for i in 0..<(rows.count-2) where rows[i].quote.hasSuffix(") (") {
            let result=rows[i],label=rows[i+1],tail=rows[i+2]
            guard result.origin?.method=="Text",result.offset==0,result.quote.count<=800,
                  label.page==result.page+1,tail.page==result.page+2,
                  [label,tail].allSatisfy({ $0.offset==0 && $0.book==result.book &&
                      $0.origin?.digest==result.origin?.digest && $0.origin?.method=="Text" }),
                  [result,label,tail].allSatisfy(TrialGlossary.allowed),
                  label.quote.wholeMatch(of:#/(?i)(?:figure|fig\.?) \d+[a-z]?/#) != nil,
                  tail.quote.hasPrefix("). ") || tail.quote==")." else { continue }
            let text=String(result.quote.dropLast(2))
            results.append(Evidence(book:result.book,page:result.page,quote:text,scanned:false,
                                    offset:result.offset,origin:result.origin,answerSpan:text))
        }
        return results
    }

    // Chunks can split study definitions and estimates at arbitrary words.
    // Only rebuild sentences within a gapless, single-column text block.
    static func trialSentences(_ rows:[Passage],book:UUID,pages:Range<Int>?) throws -> [Evidence] {
        var sentences=[Evidence]()
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        var i=0
        while i<rows.count {
            try Task.checkCancellation()
            let first=i,row=rows[i]
            i+=1
            guard pages?.contains(row.page) ?? true,!row.scanned,let base=row.start,
                  let origin=row.origin,origin.cells?.isEmpty ?? true,origin.caption==nil else { continue }
            var text=row.text
            while i<rows.count,adjacent(rows[i-1],rows[i]),
                  rows[i].origin?.cells?.isEmpty ?? true,rows[i].origin?.caption==nil,
                  text.utf16.count+rows[i].text.utf16.count<=16384 {
                text+=rows[i].text
                i+=1
            }
            tokenizer.string=text
            var ranges=[Range<String.Index>]()
            for token in tokenizer.tokens(for:text.startIndex..<text.endIndex) {
                // NLTokenizer sometimes absorbs a numeric enrollment into
                // the preceding sentence. Split on the original indices.
                var start=token.lowerBound
                for boundary in text[token].matches(of:#/(?i)\.[ \t]+(?=\d+(?:,\d{3})* (?:adults|patients|participants|subjects|volunteers|children|women|men|infants|students) were\b)/#) {
                    ranges.append(start..<boundary.range.upperBound)
                    start=boundary.range.upperBound
                }
                ranges.append(start..<token.upperBound)
            }
            for range in ranges {
                let literal=text[range].trimmingCharacters(in:.whitespacesAndNewlines)
                guard literal.count<=800,literal.hasSuffix("."),!literal.contains(where:\.isNewline),
                      let span=text.range(of:literal,options:.literal,range:range),
                      span.lowerBound != text.startIndex || base==0 else { continue }
                let start=base+NSRange(span,in:text).location
                let end=start+literal.utf16.count
                let parts=rows[first..<i].filter { part in
                    guard let pos=part.start else { return false }
                    return pos<end && pos+part.text.utf16.count>start
                }
                var source=origin
                source.boxes=parts.flatMap { $0.origin?.boxes ?? [] }
                source.confidence=parts.compactMap { $0.origin?.confidence }.min()
                let item=Evidence(book:book,page:row.page,quote:literal,scanned:false,
                                  offset:start,origin:source,answerSpan:literal)
                if TrialGlossary.allowed(item) { sentences.append(item) }
            }
        }
        return sentences
    }

    private struct Sentence {
        let range:Range<String.Index>
        let hits:Set<String>
        let signal:Int
        init(_ range:Range<String.Index>,text:String,focus:Set<String>) {
            self.range=range
            let s=text[range].lowercased()
            hits=focus.intersection(Finding.keywords(String(s)))
            let statistic=s.contains(#/\d\s*%|\bp\s*[=<>]|\b(?:confidence interval|odds ratio|standard deviation|mean|median|hazard ratio|difference|significant(?:ly)?)\b/#)
            let finding=s.contains(#/\b(?:found|observed|showed|increased|decreased|changed|higher|lower|improved|reduced|compared|versus|respectively|not|without|neither)\b/#)
            signal=(statistic ? 4 : 0)+(finding ? 3 : 0)+(s.contains(where:\.isNumber) ? 1 : 0)
        }
    }

    private static func windows(_ rows:ArraySlice<Passage>,book:UUID,focus:Set<String>,
                                tokenizer:NLTokenizer) throws -> [Candidate] {
        guard let head=rows.first,let offset=head.start else { return [] }
        let text=rows.map(\.text).joined()
        tokenizer.string=text
        let sentences=tokenizer.tokens(for:text.startIndex..<text.endIndex).map { Sentence($0,text:text,focus:focus) }
        var result=[Candidate]()
        for i in sentences.indices {
            try Task.checkCancellation()
            var terms=Set<String>(),peak=0,signal=0,anchors=0
            for j in i..<min(i+4,sentences.count) {
                let part=sentences[j]
                let range=sentences[i].range.lowerBound..<part.range.upperBound
                if text[range].utf16.count>1050 { break }
                terms.formUnion(part.hits)
                peak=max(peak,part.hits.count)
                if !part.hits.isEmpty { anchors+=1 }
                signal=max(signal,part.signal)
                guard j>i,!terms.isEmpty else { continue }
                let quote=String(text[range])
                if quote.contains(#/\n[ \t]*\n/#) { break }
                // NLTokenizer also returns unterminated fragments at the
                // edge of a block. They are not complete sentence groups.
                guard quote.contains(#/[.!?]["')\]]*\s*$/#),
                      text[sentences[i].range].split(whereSeparator:\.isWhitespace).count>=2 else { continue }
                let start=offset+NSRange(range,in:text).location
                let end=start+quote.utf16.count
                let spans=rows.filter { row in
                    guard let pos=row.start else { return false }
                    return pos<end && pos+row.text.utf16.count>start
                }
                var origin=head.origin
                origin?.boxes=spans.flatMap { $0.origin?.boxes ?? [] }
                origin?.confidence=spans.compactMap { $0.origin?.confidence }.min()
                let e=Evidence(book:book,page:head.page,quote:quote,scanned:head.scanned,offset:start,origin:origin)
                // Prefer distributed evidence to a long topical mention.
                let score=4*terms.count+2*(terms.count-peak)+min(3,anchors)+signal-(j-i)
                result.append(Candidate(evidence:e,score:score))
            }
        }
        return result
    }

    // Recover clipped supplemental hits without depending on lexical
    // overlap in the missing part. Never synthesize separators or infer
    // continuity from the order in the retrieval result.
    private static func complete(_ block:ArraySlice<Passage>,seed:Evidence,tokenizer:NLTokenizer) -> Evidence? {
        guard let start=seed.offset,let base=block.first?.start,let origin=seed.origin,
              block.count>1,block.contains(where:{ $0.start==start && $0.text==seed.quote &&
                  $0.origin==origin && $0.scanned==seed.scanned && $0.page==seed.page }) else { return nil }
        let text=block.map(\.text).joined()
        tokenizer.string=text
        let ranges=tokenizer.tokens(for:text.startIndex..<text.endIndex)
        let hit=NSRange(location:start-base,length:seed.quote.utf16.count)
        let positions=ranges.indices.filter { NSIntersectionRange(NSRange(ranges[$0],in:text),hit).length>0 }
        guard let first=positions.first,let last=positions.last else { return nil }
        var lo=first,hi=last
        // Grow on both sides up to the existing primary-passage budget.
        for _ in 0..<3 {
            if lo>0 && text[ranges[lo-1].lowerBound..<ranges[hi].upperBound].utf16.count<=1320 { lo-=1 }
            if hi+1<ranges.count && text[ranges[lo].lowerBound..<ranges[hi+1].upperBound].utf16.count<=1320 { hi+=1 }
        }
        let range=ranges[lo].lowerBound..<ranges[hi].upperBound
        let quote=String(text[range])
        guard lo<hi, quote.utf16.count<=1320, quote.count>seed.quote.count,
              !quote.contains(#/\n[ \t]*\n/#),quote.contains(#/[.!?]["')\]]*\s*$/#),
              quote.contains(seed.quote.trimmingCharacters(in:.whitespacesAndNewlines)) else { return nil }
        let span=NSRange(range,in:text)
        let chunks=block.filter { p in
            guard let position=p.start else { return false }
            return NSIntersectionRange(span,NSRange(location:position-base,length:p.text.utf16.count)).length>0
        }
        var combined=origin
        combined.confidence=chunks.compactMap { $0.origin?.confidence }.min()
        combined.boxes=chunks.flatMap { $0.origin?.boxes ?? [] }
        return Evidence(book:seed.book,page:seed.page,quote:quote,scanned:seed.scanned,
                        offset:base+span.location,origin:combined)
    }

    static func candidates(_ question:String,rows:[(UUID,[Passage])],pages:Range<Int>?,
                           supplements:[Evidence]=[]) async throws -> [Evidence] {
        let focus=Finding.keywords(question).subtracting(["did","affect","compared","versus","paper","study","authors","results"])
        guard !focus.isEmpty else { return [] }
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english)
        var pool=[Candidate]()
        var completed=[Evidence]()
        for (book,passages) in rows {
            var i=0
            while i<passages.count {
                try Task.checkCancellation()
                let first=passages[i]
                func allowed(_ row:Passage) -> Bool {
                    guard let origin=row.origin,let start=row.start,start>=0,!origin.digest.isEmpty,
                          !row.text.isEmpty, pages?.contains(row.page) ?? true else { return false }
                    return !["References","Table","Figure"].contains(origin.section) &&
                        origin.caption==nil && (origin.cells?.isEmpty ?? true)
                }
                guard allowed(first) else { i+=1; continue }
                var end=i+1
                while end<passages.count && end-i<20 && allowed(passages[end]) &&
                      adjacent(passages[end-1],passages[end]) { end+=1 }
                let block=passages[i..<end]
                pool+=try windows(block,book:book,focus:focus,tokenizer:tokenizer)
                for seed in supplements.prefix(13) where book==seed.book && seed.page==first.page {
                    if let e=complete(block,seed:seed,tokenizer:tokenizer),
                       !completed.contains(e) { completed.append(e) }
                }
                i=end
            }
        }
        let ordered=pool.sorted { $0.score>$1.score }
        var shortlist=[Evidence]()
        for candidate in ordered {
            let e=candidate.evidence
            guard !shortlist.contains(where:{ old in
                if old.quote==e.quote { return true }
                guard old.book==e.book,old.page==e.page,let a=old.offset,let b=e.offset else { return false }
                let shared=min(a+old.quote.utf16.count,b+e.quote.utf16.count)-max(a,b)
                return shared*2>=min(old.quote.utf16.count,e.quote.utf16.count)
            }) else { continue }
            shortlist.append(e)
            if shortlist.count==10 { break }
        }
        guard !shortlist.isEmpty else { return Array(completed.prefix(13)) }
        let reranked=try await CrossEncoder.shared.rank(question,shortlist)
        // Fuse the result-aware and semantic ranks without discarding an
        // explicit result merely because an introduction scored higher.
        let fused=shortlist.enumerated().sorted { a,b in
            let left=a.offset+(reranked.firstIndex(of:a.element) ?? 10)
            let right=b.offset+(reranked.firstIndex(of:b.element) ?? 10)
            return left==right ? a.offset<b.offset : left<right
        }
        var result=fused.prefix(6).map(\.element)
        for e in completed.prefix(13) where !result.contains(e) { result.append(e) }
        return result
    }
}

struct Hit: Identifiable {
    let book: UUID
    let page: Int
    let excerpt: String
    let score: Float
    let scanned: Bool
    var id: String { "\(book):\(page)" }
}

struct Connection: Identifiable {
    let id: UUID
    let score: Float
    let terms: [String]
}

actor Research {
    private lazy var embedding = NLEmbedding.sentenceEmbedding(for: .english)
    func passages(_ id: UUID) -> [Passage] { data[id] ?? [] }
    private var lexical = BM25()
    private var digests: [UUID:String] = [:]
    private var vectors: [String:[Float]] = [:]
    private var data: [UUID: [Passage]] = [:]
    private struct Query: Hashable { let text: String; let books: Set<UUID>?; let pages: Range<Int>? }
    private var passageTerms: [UUID:[Set<String>]] = [:]
    private var recent: [Query:[Hit]] = [:]
    private var summaries: [UUID: (vector: [Float], terms: Set<String>)] = [:]
    var semantic: Bool { embedding != nil }

    private func normalized(_ values: [Float]) -> [Float] {
        guard !values.isEmpty else { return [] }
        let length = sqrt(vDSP.dot(values, values))
        return length > 0 ? vDSP.divide(values, length) : []
    }
    private func encode(_ text: String) -> [Float] {
        guard let v = embedding?.vector(for: text) else { return [] }
        return normalized(v.map(Float.init))
    }
    private func similarity(_ a: [Float], _ b: [Float]) -> Float {
        a.isEmpty || a.count != b.count ? 0 : vDSP.dot(a, b)
    }
    private func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
    }
    private func cache(_ library: Library, _ id: UUID) -> URL {
        library.root.appendingPathComponent("\(id).research.plist")
    }
    private struct Archive: Codable {
        let digest: String
        let revision: Int
        var modified: Date?
        var passages: [Passage]
        var extractionVersion: String?
        var unstablePages: [Int]?
    }
    struct Scan {
        let text: String
        let confidence: Float
        let lines: [(NSRange,CitationOrigin.Box,Float)]
        let tokens: [PaperSpan]
    }
    static func recognize(_ page: PDFPage) throws -> String { try scan(page,wordBoxes:false).text }
    static func scan(_ page: PDFPage, wordBoxes: Bool = true) throws -> Scan {
        let box = page.bounds(for: .cropBox)
        let factor = 2600 / max(1, box.width, box.height)
        let image = page.thumbnail(of: CGSize(width: box.width * factor, height: box.height * factor), for: .cropBox)
        guard let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw LocalError("Unable to render the scanned page.")
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: pixels).perform([request])
        try Task.checkCancellation()
        let observed = (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map { ($0,observation.boundingBox) }
        }
        let rows = observed.map { $0.0 }
        let text = rows.map(\.string).joined(separator:"\n")
        let needsGeometry = wordBoxes && text.contains(where:\.isNumber)
        func pageRect(_ normalized: CGRect) -> CGRect {
            normalized.applying(CGAffineTransform(scaleX:box.width,y:box.height))
                .offsetBy(dx:box.minX,dy:box.minY)
        }
        var start=0, tokens: [PaperSpan] = []
        let lines = try observed.map { row,bounds -> (NSRange,CitationOrigin.Box,Float) in
            try Task.checkCancellation()
            let range = NSRange(location:start,length:row.string.utf16.count)
            let rect = CitationOrigin.Box(pageRect(bounds))
            let line = PaperSpan(text:row.string,start:start,box:rect)
            start=NSMaxRange(range)+1
            if needsGeometry {
                tokens += TableGeometry.ocrTokens(line) { indices in
                    guard let word = try? row.boundingBox(for:indices) else { return nil }
                    return pageRect(word.boundingBox)
                }
            } else if wordBoxes {
                tokens.append(line)
            }
            return (range,rect,row.confidence)
        }
        return Scan(text:text,confidence:rows.reduce(0) { $0 + $1.confidence } / Float(max(1,rows.count)),
                    lines:lines,tokens:tokens)
    }
    private func chunks(_ text: String) -> [String] {
        var result: [String] = []
        var rest = text[...]
        while !rest.isEmpty {
            let prefix = rest.prefix(360)
            var end = prefix.endIndex
            if end != rest.endIndex, let space = prefix.dropFirst(200).lastIndex(where: \.isWhitespace) {
                end = rest.index(after: space)
            }
            result.append(String(rest[..<end]))
            rest = rest[end...]
        }
        return result
    }
    private func summarize(_ rows: [Passage], id: UUID) {
        var sum: [Float] = []
        var frequency: [String:Int] = [:]
        let ignore: Set<String> = ["their","there","these","those","which","would","should","could","where","other","about","after","before","because","between","being","through","using","under","while","first","within","without","figure","table"]
        for row in rows {
            if !row.vector.isEmpty { sum = sum.isEmpty ? row.vector : vDSP.add(sum, row.vector) }
            for word in words(row.text) where word.count >= 5 && !ignore.contains(word) {
                frequency[word, default: 0] += 1
            }
        }
        let ranked = frequency.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        summaries[id] = (normalized(sum), Set(ranked.prefix(60).map(\.key)))
        recent.removeAll()
        lexical.replace(id, rows: rows)
        data[id] = rows
        passageTerms[id] = rows.map { words($0.text) }
    }
    private func indexRevision(_ book: Book) -> Int {
        (embedding?.revision ?? -1) + (book.ext.lowercased()=="pdf" ? 31000 : 26000)
    }
    #if WRITER_EVALUATION
    // A fresh, in-memory text index. Paragraphs are surrogate pages;
    // use the desktop chunker and embeddings, never a user's library.
    func indexText(_ paragraphs:[String],id:UUID,embed:Bool=true) throws {
        var rows=[Passage]()
        for (page,text) in paragraphs.enumerated() {
            var offset=0
            let origin=CitationOrigin(digest:id.uuidString,label:String(page),section:"Body",method:"Text",boxes:[])
            for chunk in chunks(text) {
                try Task.checkCancellation()
                rows.append(Passage(page:page,text:chunk,vector:embed ? encode(PageLayout.searchText(chunk)) : [],
                                    start:offset,origin:origin,scanned:false))
                offset+=chunk.utf16.count
            }
        }
        summarize(rows,id:id)
    }
    #endif

    func index(_ book: Book, in library: Library, rescan: Int? = nil) throws -> [Int:String] {
        try Task.checkCancellation()
        let file = cache(library, book.id)
        let revision = indexRevision(book)
        let modified = try library.file(book).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let digest = try Maintenance.hash(library.file(book))
        let changed = digests[book.id] != digest
        var rows = changed ? nil : data[book.id]
        let version = ProcessInfo.processInfo.operatingSystemVersionString + "/2"
        var stale = Set<Int>()
        var migrated = false
        var unstable = Set<Int>()
        if rows == nil, let bytes = try? Data(contentsOf: file),
           let archive = try? PropertyListDecoder().decode(Archive.self, from: bytes), archive.revision == revision, archive.digest == digest {
            rows = archive.passages
            unstable = Set(archive.unstablePages ?? [])
            // PDFKit can reorder adjacent glyphs even for byte-identical PDFs.
            if book.ext.lowercased() == "pdf" && (archive.extractionVersion != version || archive.unstablePages == nil || !unstable.isEmpty) {
                let doc = try library.read(book)
                for (n, group) in Dictionary(grouping:archive.passages.filter { !$0.scanned }, by: \.page) {
                    try Task.checkCancellation()
                    if archive.extractionVersion == version && archive.unstablePages != nil && !unstable.contains(n) { continue }
                    let valid = autoreleasepool {
                        guard let raw = doc.page(at:n)?.string as NSString? else { return false }
                        return group.allSatisfy { row in
                            guard let start = row.start, start >= 0, start <= raw.length - row.text.utf16.count else { return false }
                            return raw.substring(with:NSRange(location:start,length:row.text.utf16.count)) == row.text
                        }
                    }
                    if !valid { stale.insert(n) }
                }
                unstable.formUnion(stale)
                migrated = !stale.isEmpty || archive.extractionVersion != version || archive.unstablePages == nil
            }
        }
        if rows == nil || rescan != nil || migrated {
            let doc = try library.read(book)
            let full = rows == nil
            var section = "Body"
            var fresh = (rows ?? []).filter { $0.page != rescan && !stale.contains($0.page) }
            for n in 0..<doc.pageCount where full || n == rescan || stale.contains(n) {
                if !full { section = rows?.first { $0.page == n }?.origin?.section ?? "Body" }
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let page = doc.page(at: n) else { return }
                    let raw = page.string ?? ""
                    let scan = raw.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || n == rescan
                    let ocr = scan ? try Self.scan(page) : nil
                    let text = ocr?.text ?? raw
                    if n == rescan && text.isEmpty { throw LocalError("No text recognized on page \(n+1).") }
                    let pdf = book.ext.lowercased()=="pdf"
                    let grids = pdf && text.contains(where:\.isNumber) ?
                        TableGeometry.layout(TableGeometry.tokens(page,text:text,ocr:ocr?.tokens),source:text).tables : []
                    let cells = grids.flatMap(\.indexedCells)
                    let blocks = pdf && !scan ? PageLayout.blocks(page,text:text,section:&section)
                        : [PageLayout.Block(range:NSRange(location:0,length:text.utf16.count),section:section)]
                    for block in blocks {
                        let rawBlock = (text as NSString).substring(with:block.range)
                        var caption: String?
                        if block.section == "Table" || block.section == "Figure" {
                            if let line=rawBlock.split(separator:"\n").first,
                               line.lowercased().hasPrefix(block.section.lowercased()) || line.lowercased().hasPrefix("fig.") {
                                caption = String(line.prefix(160))
                            }
                        }
                        var offset = block.range.location
                        for chunk in chunks((text as NSString).substring(with:block.range)) {
                            try Task.checkCancellation()
                            let range = NSRange(location:offset,length:chunk.utf16.count)
                            let selections = pdf && !scan ? page.selection(for:range)?.selectionsByLine() ?? [] : []
                            let lines = ocr?.lines.filter { NSIntersectionRange($0.0,range).length > 0 } ?? []
                            let boxes = lines.isEmpty ? selections.map { CitationOrigin.Box($0.bounds(for:page)) } : lines.map { $0.1 }
                            let quality = lines.map { $0.2 }.min() ?? ocr?.confidence
                            var origin = CitationOrigin(digest:digest,label:page.label ?? String(n+1),section:block.section,
                                method:scan ? "OCR" : (pdf ? "PDFKit" : "Text"),confidence:quality,boxes:boxes,caption:caption,column:block.column)
                            let matches = cells.filter { NSLocationInRange($0.span.start,range) }
                            if !matches.isEmpty { origin.cells = matches }
                            let clean = PageLayout.searchText(chunk)
                            let vector = vectors[clean] ?? encode(clean)
                            if vectors.count > 2048 { vectors.removeAll(keepingCapacity:true) }
                            vectors[clean] = vector
                            fresh.append(Passage(page:n,text:chunk,vector:vector,start:offset,origin:origin,scanned:scan))
                            offset += range.length
                        }
                    }
                }
            }
            try Task.checkCancellation()
            // PDFKit can produce a different text order when opening a page
            // directly than during sequential extraction of a multi-page file.
            if !stale.isEmpty {
                for n in stale.sorted() {
                    try Task.checkCancellation()
                    let reopened = try library.read(book)
                    guard let page = reopened.page(at:n) else { continue }
                    for i in fresh.indices where fresh[i].page == n && !fresh[i].scanned {
                        let row = fresh[i]
                        let source = Evidence(book:book.id,page:n,quote:row.text,scanned:false,
                                              offset:row.start,origin:row.origin)
                        guard let verified = source.reanchored(on:page,digest:digest), verified.offset != row.start
                        else { continue }
                        fresh[i].start = verified.offset
                        fresh[i].origin = verified.origin
                    }
                }
            }
            if !full { fresh.sort { $0.page < $1.page } }
            try PropertyListEncoder().encode(Archive(digest:digest, revision: revision, modified: modified, passages: fresh, extractionVersion: version, unstablePages: unstable.sorted())).write(to: file, options: .atomic)
            rows = fresh
        }
        let passages = rows ?? []
        if changed || migrated || rescan != nil { summarize(passages, id: book.id); digests[book.id] = digest }
        var scans: [Int:String] = [:]
        for row in passages where row.scanned { scans[row.page, default: ""] += row.text }
        return scans
    }

    // Repair only table metadata on an inspected page. Do not re-embed the
    // library or substitute a new OCR transcription for an existing one.
    func refreshTableLabels(_ sheet: PaperPage, source: String, book: Book, library: Library) throws {
        let file = cache(library,book.id)
        guard !sheet.tables.isEmpty, !source.isEmpty,
              sheet.scanned || sheet.tables.contains(where:{ $0.groups != nil }),
              let bytes = try? Data(contentsOf:file),
              var archive = try? PropertyListDecoder().decode(Archive.self,from:bytes),
              archive.digest == sheet.digest,
              archive.revision == indexRevision(book) else { return }
        let raw = source as NSString
        let cells = sheet.tables.flatMap(\.indexedCells)
        func matches(_ value: String, at start: Int) -> Bool {
            let length = value.utf16.count
            return start >= 0 && start <= raw.length-length &&
                raw.substring(with:NSRange(location:start,length:length)).utf16.elementsEqual(value.utf16)
        }
        guard cells.allSatisfy({ matches($0.span.text,at:$0.span.start) }) else { return }
        var changed = false
        for i in archive.passages.indices where archive.passages[i].page == sheet.number {
            let row = archive.passages[i]
            guard row.scanned == sheet.scanned, row.origin?.digest == sheet.digest,
                  let start = row.start, matches(row.text,at:start) else { return }
            let range = NSRange(location:start,length:row.text.utf16.count)
            let labels = cells.filter { NSLocationInRange($0.span.start,range) }
            if labels != (row.origin?.cells ?? []) {
                archive.passages[i].origin?.cells = labels.isEmpty ? nil : labels
                changed = true
            }
        }
        guard changed else { return }
        try Task.checkCancellation()
        try PropertyListEncoder().encode(archive).write(to:file,options:.atomic)
        if digests[book.id] == sheet.digest { data[book.id] = archive.passages }
    }
    func remove(_ id: UUID, in library: Library) throws {
        recent.removeAll()
        lexical.remove(id)
        digests[id] = nil
        data[id] = nil
        passageTerms[id] = nil
        summaries[id] = nil
        let file = cache(library, id)
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
    func search(_ query: String, within allowed: Set<UUID>? = nil, pages: Range<Int>? = nil) -> [Hit] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        let key = Query(text: text, books: allowed, pages: pages)
        if let cached = recent[key] { return cached }
        let vector = encode(text)
        let tokens = words(text)
        var hits: [String:Hit] = [:]
        for (id, rows) in data where allowed?.contains(id) != false {
            for (slot,row) in rows.enumerated() {
                if Task.isCancelled { return [] }
                if let pages, !pages.contains(row.page) { continue }
                let exact = row.text.localizedCaseInsensitiveContains(text)
                let overlap = Float(tokens.intersection(passageTerms[id]?[slot] ?? words(row.text)).count) / Float(max(tokens.count, 1))
                let score = similarity(vector, row.vector) + 0.3 * overlap + (exact ? 0.5 : 0)
                guard score > 0.12 else { continue }
                let hit = Hit(book: id, page: row.page, excerpt: row.text, score: score, scanned: row.scanned)
                if hits[hit.id]?.score ?? 0 < score { hits[hit.id] = hit }
            }
        }
        let result = Array(hits.values.sorted { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }.prefix(100))
        if recent.count >= 16 { recent.removeAll(keepingCapacity: true) }
        recent[key] = result
        return result
    }
    func expanded(_ query: String, within ids: Set<UUID>, broaden: Bool = false, pages: Range<Int>? = nil) throws -> [Evidence] {
        guard ids.isSubset(of: Set(data.keys)) else { throw LocalError("Finish indexing before searching the library.") }
        let focus = Finding.keywords(query).sorted().joined(separator: " ")
        let lower = query.lowercased()
        let target = lower.contains("limitation") ? "Limitations" :
            (lower.contains("method") || lower.contains("sample size") ? "Methods" :
            (lower.contains("score") || lower.contains("result") ? "Results" : ""))
        var variations = [query, focus] + Finding.parts(query).filter { $0 != query }
        if !target.isEmpty { variations.append(focus+" "+target.lowercased()) }
        let aliases = ["ci":"confidence interval","rr":"relative risk","rct":"randomized controlled trial",
                       "sd":"standard deviation","auc":"area under the curve","hr":"hazard ratio",
                       "participants":"sample size","limitations":"threats to validity",
                       "or":"odds ratio","sensitivity":"true positive rate","specificity":"true negative rate",
                       "rmse":"root mean squared error","f1":"harmonic mean precision recall","nnt":"number needed to treat",
                       "cohort":"study population","significance":"p value","baseline":"control group",
                       "variance":"standard deviation squared","mae":"mean absolute error","pico":"population intervention comparison outcome",
                       "roc":"receiver operating characteristic"]
        let tokens = words(query)
        let extra = aliases.keys.sorted().compactMap { key -> String? in
            guard let phrase = aliases[key] else { return nil }
            return tokens.contains(key) && (key != "or" || query.contains(" OR ")) ? phrase : lower.contains(phrase) ? key : nil
        }
        if !extra.isEmpty { variations.append(focus + " " + extra.joined(separator:" ")) }
        let anchors = query.matches(of: #/\b(?:\d+(?:\.\d+)?%?|[A-Z][\w-]{2,})\b/#)
            .map { String($0.output) }.filter { !Finding.keywords($0).isEmpty }
        if broaden {
            variations += anchors.prefix(5)
            variations += extra
            variations += Finding.keywords(query).sorted { ($0.count,$0) > ($1.count,$1) }.prefix(3)
        }
        var scores: [String:Double] = [:]
        var best: [String:Hit] = [:]
        var seen = Set<String>()
        for variant in variations where !variant.isEmpty && seen.insert(variant).inserted {
            try Task.checkCancellation()
            for (rank, hit) in search(variant, within: ids, pages:pages).prefix(80).enumerated() {
                scores[hit.id, default: 0] += 1 / Double(60 + rank)
                if best[hit.id] == nil { best[hit.id] = hit }
            }
        }
        let terms = Finding.keywords(query)
        let lexicalHits = try lexical.rank(query, within: ids)
        for (rank, pair) in lexicalHits.filter({ pages?.contains($0.0.number) ?? true }).prefix(100).enumerated() {
            let key = "\(pair.0.book):\(pair.0.number)"
            scores[key, default: 0] += 2.5 / Double(60 + rank)
            if best[key] == nil, let rows = data[pair.0.book] {
                let page = rows.filter { $0.page == pair.0.number }
                let row = page.max { terms.intersection(words($0.text)).count < terms.intersection(words($1.text)).count }
                if let row {
                    best[key] = Hit(book: pair.0.book, page: row.page, excerpt: row.text, score: Float(pair.1), scanned: row.scanned)
                }
            }
        }
        for (key,hit) in best {
            guard let row = data[hit.book]?.first(where: { $0.page==hit.page && $0.text==hit.excerpt }) else { continue }
            if row.origin?.section == "References" && !lower.contains("reference") { scores[key] = nil }
            else if !target.isEmpty && row.origin?.section == target { scores[key,default:0] += 0.008 }
            else if lower.contains("table") && row.origin?.section=="Table" { scores[key,default:0] += 0.012 }
        }
        let ranked = scores.keys.sorted { scores[$0] == scores[$1] ? $0 < $1 : scores[$0]! > scores[$1]! }
        let comparison = !tokens.isDisjoint(with:["versus","compare","contrast","across","vs"])
        let crowded = ranked.count > 10 && scores[ranked[10],default:0] > scores[ranked[0],default:0]*0.8
        let limit = broaden ? 96 : (comparison || !target.isEmpty ? 72 : (crowded || tokens.count > 14 ? 56 : 40))
        return ranked.prefix(limit).compactMap { key in
            guard let h = best[key], let rows = data[h.book] else { return nil }
            let samePage = rows.filter { $0.page == h.page }
            guard let i = samePage.firstIndex(where: { $0.text == h.excerpt }) else { return nil }
            // Preserve exact source characters; expand to adjacent chunks on the same page.
            var lower = i, upper = i+1
            var budget = 1320 - h.excerpt.count
            while lower > 0 || upper < samePage.count {
                let before = lower > 0 && (upper == samePage.count || i-lower < upper-i)
                let neighbor = samePage[before ? lower-1 : upper].text
                let a = samePage[before ? lower-1 : upper-1], b = samePage[before ? lower : upper]
                if a.origin?.column != b.origin?.column || a.origin?.caption != b.origin?.caption ||
                    a.origin?.section != b.origin?.section || (a.start ?? 0)+a.text.utf16.count != b.start { break }
                if neighbor.count > budget { break }
                budget -= neighbor.count
                if before { lower -= 1 } else { upper += 1 }
            }
            let range = lower..<upper
            var origin = samePage[lower].origin
            origin?.confidence = samePage[range].compactMap { $0.origin?.confidence }.min()
            origin?.boxes = samePage[range].flatMap { $0.origin?.boxes ?? [] }
            let cells = samePage[range].flatMap { $0.origin?.cells ?? [] }
            if !cells.isEmpty { origin?.cells = cells }
            return Evidence(book: h.book, page: h.page, quote: samePage[range].map(\.text).joined(), scanned: h.scanned, offset:samePage[lower].start, origin:origin)
        }
    }

    func supplements(_ query:String, for seeds:[Evidence], within ids:Set<UUID>, pages:Range<Int>?) async throws -> [Evidence] {
        guard let facet=ResearchFacet.retrieval(query) else { return [] }
        var books:[UUID]=[]
        for seed in seeds where ids.contains(seed.book) && !books.contains(seed.book) {
            books.append(seed.book)
            if books.count==3 { break }
        }
        if books.isEmpty && ids.count==1 { books=Array(ids) }
        return try await supplements(query,facet:facet,primary:seeds,rows:books.map { ($0,data[$0] ?? []) },pages:pages)
    }

    // Search the original scope, not just the top-ranked paragraphs. Definitions
    // may be in Methods and the measurements in a distant Results section.
    func trialContext(_ question:String,pool:[Evidence],within ids:Set<UUID>,pages:Range<Int>?) throws -> TrialContext {
        var context=TrialContext()
        guard let frame=TrialComparison(question) else { return context }
        var books=[UUID]()
        for seed in pool where ids.contains(seed.book) && !books.contains(seed.book) {
            books.append(seed.book)
            if books.count==3 { break }
        }
        for book in books {
            guard let rows=data[book] else { continue }
            var scoped=[Evidence]()
            for row in rows where pages?.contains(row.page) ?? true {
                try Task.checkCancellation()
                let entry=Evidence(book:book,page:row.page,quote:row.text,scanned:row.scanned,offset:row.start,origin:row.origin)
                if TrialGlossary.allowed(entry) { scoped.append(entry) }
            }
            let glossary=try TrialGlossary(frame:frame,rows:scoped)
            if (frame.unambiguous || frame.intervention.contains(" and ") || frame.hasLabeledRegimens ||
                frame.hasPairedEndpoints || frame.hasEncodedHours),
               !TrialMeasurement.unsafeScale(question) {
                let sentences=try ContextSearch.trialSentences(rows,book:book,pages:pages)
                if let review=try StudyScope.review(frame,sentences:sentences) {
                    context.studyReviews.append(review)
                }
                context.opposingOnsets+=try TrialCohort.opposingOnsets(frame,sentences)
                let paths=try TrialCohort.paths(frame,sentences:sentences,glossary:glossary)
                context.cohorts+=paths
                if paths.isEmpty {
                    let review=try TrialCohort.contextual(frame,sentences:sentences,glossary:glossary)
                        ?? TrialCohort.entityContext(frame,sentences:sentences,glossary:glossary)
                        ?? TrialCohort.scopedContrast(frame,sentences:sentences,glossary:glossary,
                                                      citations:ContextSearch.figureBoundaries(scoped))
                        ?? TrialCohort.treatmentContext(frame,sentences:sentences)
                    if let review { context.cohorts.append(review) }
                }
            }
            guard let glossary else { continue }
            context.glossaries[book]=glossary
            var exact=[Evidence](),review=[Evidence]()
            for entry in scoped {
                try Task.checkCancellation()
                guard glossary.expand(entry.quote,in:entry) != nil,
                      !pool.contains(where:{ $0.book==book && $0.page==entry.page && $0.quote==entry.quote }) else { continue }
                let hits=frame.observations(entry.quote,source:entry,glossary:glossary).filter { !$0.definitions.isEmpty }
                if hits.contains(where:{ $0.direction != nil }) { exact.append(entry) }
                else if !hits.isEmpty && review.count<4 { review.append(entry) }
            }
            context.results+=exact+review
        }
        // Keep retrieval order and the original review pool intact. Only
        // add previously missing, independently explicit comparisons.
        for path in context.cohorts where path.direct != nil {
            let result=path.result
            guard !(pool+context.results).contains(where:{
                $0.book==result.book && $0.page==result.page && $0.quote.contains(result.quote)
            }) else { continue }
            context.results.append(result)
        }
        return context
    }

    func evidenceWindows(_ query:String,for seeds:[Evidence],within ids:Set<UUID>,pages:Range<Int>?,
                         supplements:[Evidence]) async throws -> [Evidence] {
        guard ResearchFacet.isPolar(query) else { return [] }
        var books=[UUID]()
        for seed in seeds where ids.contains(seed.book) && !books.contains(seed.book) {
            books.append(seed.book)
            if books.count==3 { break }
        }
        if books.isEmpty && ids.count==1 { books=Array(ids) }
        let terms=Finding.keywords(query)
        var scoped=[(UUID,[Passage])]()
        for book in books {
            guard let rows=data[book],let index=passageTerms[book],index.count==rows.count else { continue }
            // Bound sentence analysis on long books without limiting it to
            // the pages already returned by the primary ranker.
            var matches=[Int:Set<String>]()
            for (i,row) in rows.enumerated() where pages?.contains(row.page) ?? true {
                try Task.checkCancellation()
                let overlap=terms.intersection(index[i])
                if !overlap.isEmpty { matches[row.page,default:[]].formUnion(overlap) }
            }
            let ranked=matches.sorted { a,b in
                a.value.count==b.value.count ? a.key<b.key : a.value.count>b.value.count
            }
            var selected=Set(ranked.prefix(32).map(\.key))
            selected.formUnion(seeds.filter { $0.book==book }.map(\.page))
            selected.formUnion(supplements.filter { $0.book==book }.map(\.page))
            scoped.append((book,rows.filter { selected.contains($0.page) }))
        }
        return try await ContextSearch.candidates(query,rows:scoped,pages:pages,supplements:supplements)
    }

    // Keep the lexical and semantic rankings intact. Counterevidence is
    // appended, never substituted for an existing supporting passage.
    func supplements(_ query:String, facet:ResearchFacet, primary:[Evidence], rows:[(UUID,[Passage])],
                     pages:Range<Int>? = nil) async throws -> [Evidence] {
        let prior=try facet.supplements(query,primary:primary,rows:rows,pages:pages)
        guard facet == .polar else { return prior }
        let existing=primary+prior
        var seen=Set(existing.map(\.quote))
        let concepts=PolarEvidence.searchTerms(query)
        let counter=PolarEvidence.CounterSearch(query)
        let vector=encode(query)
        var options:[(match:Int,cosine:Float,evidence:Evidence)]=[]
        var alternatives:[(weight:Int,evidence:Evidence)]=[]
        for (book,passages) in rows {
            for row in passages {
                try Task.checkCancellation()
                guard pages?.contains(row.page) ?? true, row.origin?.section != "References",
                      !row.text.isEmpty,
                      !existing.contains(where:{ $0.book==book && $0.page==row.page && $0.quote.contains(row.text) }),
                      seen.insert(row.text).inserted else { continue }
                let overlap=concepts.intersection(PolarEvidence.searchTerms(row.text)).count
                let score=similarity(vector,row.vector.isEmpty && !vector.isEmpty ? encode(row.text) : row.vector)
                let evidence=Evidence(book:book,page:row.page,quote:row.text,scanned:row.scanned,offset:row.start,origin:row.origin)
                if score>0 || overlap>0 { options.append((overlap,score,evidence)) }
                if let weight=counter.weight(row.text) { alternatives.append((weight,evidence)) }
            }
        }
        // Keep independent shortlists so a passage with no shared vocabulary
        // can still reach the bundled cross-encoder. Never rewrite a quote.
        let dense=options.filter { $0.cosine>0 }.sorted { $0.cosine>$1.cosine }.prefix(8)
        let reserved=Set(dense.map(\.evidence.quote))
        let sparse=options.filter { $0.match>0 && !reserved.contains($0.evidence.quote) }.sorted {
            $0.match==$1.match ? $0.cosine>$1.cosine : $0.match>$1.match
        }.prefix(16-dense.count)
        let pool=dense.map(\.evidence)+sparse.map(\.evidence)
        let ranked=try await CrossEncoder.shared.rank(query,pool)
        let original=prior+ranked.prefix(3)
        let included=Set(original.map(\.quote))
        let extra=alternatives.filter { !included.contains($0.evidence.quote) }
            .sorted { $0.weight>$1.weight }.prefix(3)
        return original+extra.map(\.evidence)
    }

    func companions(_ query: String, for seeds: [Evidence], pages: Range<Int>?) -> [Evidence] {
        let terms = Finding.keywords(query)
        var seen = Set(seeds.map(\.quote))
        var options: [(Int, Evidence)] = []
        let extended = Ollama.strict30
        var expanded = Set<UUID>()
        let sections = terms.intersection(["methods","results","discussion","table","figure","limitations"])
        for seed in seeds.prefix(12) {
            let crossSection = extended && !sections.isEmpty && expanded.insert(seed.book).inserted
            for row in data[seed.book] ?? [] {
                let sectionHit = extended && !sections.isDisjoint(with: Finding.keywords(row.origin?.section ?? ""))
                guard abs(row.page - seed.page) <= 1 || (crossSection && sectionHit) else { continue }
                guard pages?.contains(row.page) ?? true, let origin = row.origin,
                      !row.text.isEmpty, !seen.contains(row.text), row.start != nil else { continue }
                let labels = origin.cells?.map(\.label).joined(separator:" ") ?? ""
                let overlap = terms.intersection(Finding.keywords(row.text + " " + labels)).count
                guard overlap >= 2, !seed.quote.contains(row.text) else { continue }
                seen.insert(row.text)
                let score = overlap + (sectionHit ? 2 : 0) + (origin.section != seed.origin?.section ? 1 : 0)
                options.append((score, Evidence(book:seed.book,page:row.page,quote:row.text,
                    scanned:row.scanned,offset:row.start,origin:origin)))
            }
        }
        return options.sorted { $0.0 > $1.0 }.prefix(12).map { $0.1 }
    }

    func retrieve(_ question: String, within allowed: Set<UUID>) throws -> [Evidence] {
        guard allowed.isSubset(of: Set(data.keys)) else {
            throw LocalError("Some sources are not indexed yet. Wait for indexing or narrow the scope.")
        }
        let stop: Set<String> = ["a","an","the","it","of","on","in","to","do","does","or","about","what","which","where","when","who","why","how","was","were","is","as","are","and","from","can","for","my","this","that","did","describe","tell","me","explain","compare","summarize","please","between"]
        let keywords = words(question).subtracting(stop)
        let hits = search(question, within: allowed)
        try Task.checkCancellation()
        let ranked = hits.compactMap { hit -> (Hit, Float)? in
            let common = keywords.intersection(words(hit.excerpt)).count
            guard common > 0 || hit.score >= 0.53 else { return nil }
            return (hit, hit.score + Float(common) * 0.18)
        }.sorted { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            if a.0.scanned != b.0.scanned { return !a.0.scanned }
            return a.0.id < b.0.id
        }
        // Include different sources before filling the remaining context with nearby matches.
        var seen: Set<UUID> = []
        var primary: [Hit] = [], extra: [Hit] = []
        for (hit, _) in ranked {
            if seen.insert(hit.book).inserted { primary.append(hit) } else { extra.append(hit) }
        }
        return (primary + extra).prefix(8).map {
            Evidence(book: $0.book, page: $0.page, quote: $0.excerpt, scanned: $0.scanned)
        }
    }
    func extractStudies(_ question: String, books: [Book], papers: [Paper]) throws -> [Study] {
        let terms = Finding.keywords(question).subtracting(["compare","contrast","summarize","papers","studies",
            "documents","results","findings","methods","evidence","review","across","between","research","literature"])
        let vector = encode(question)
        var seen = Set<String>()
        var output: [Study] = []
        for book in books {
            try Task.checkCancellation()
            guard let rows = data[book.id] else { throw LocalError("Finish indexing \(book.title) first.") }
            var study = Study(id: book.id, title: book.title, paper: papers.first { $0.book == book.id })
            var ranking: [Int:Float] = [:]
            var relevant = terms.isEmpty
            for row in rows {
                try Task.checkCancellation()
                let overlap = terms.intersection(words(row.text)).count
                let semantic = similarity(vector, row.vector)
                if overlap > 0 || semantic >= 0.55 { relevant = true }
                ranking[row.page] = max(ranking[row.page] ?? 0, Float(overlap) + semantic)
            }
            if relevant {
                // Rejoin index chunks so the matrix contains exact page text, not model paraphrases.
                let pages = Dictionary(grouping: rows, by: \.page)
                var best: [Study.Field:Float] = [:]
                for n in pages.keys.sorted() {
                    try Task.checkCancellation()
                    guard let page = pages[n] else { continue }
                    let text = page.map(\.text).joined()
                    // Ignore PDF line wraps for segmentation, retaining original UTF-16 offsets for citation jumps.
                    let flat = text.replacingOccurrences(of: #"[\r\n\u2028]"#, with: " ", options: .regularExpression)
                    flat.enumerateSubstrings(in: flat.startIndex..<flat.endIndex, options: .bySentences) { _, range, _, stop in
                        if Task.isCancelled { stop = true; return }
                        let sentence = (text as NSString).substring(with: NSRange(range, in: flat))
                        let quote = String(sentence.trimmingCharacters(in: .whitespacesAndNewlines).prefix(420))
                        let tokens = self.words(quote)
                        guard tokens.count >= 3 else { return }
                        let overlap = terms.intersection(tokens).count
                        let score = Float(overlap) + min(1, ranking[n, default: 0]) * 0.25
                        let excerpt = Evidence(book: book.id, page: n, quote: quote, scanned: page.first?.scanned == true)
                        for field in Study.Field.allCases {
                            let cues = field.cues.intersection(tokens).count
                            guard field == .finding || cues > 0 else { continue }
                            let value = score + min(3, Float(cues)) * (field == .finding ? 0.8 : 1.2)
                            if value > (best[field] ?? -1) {
                                best[field] = value
                                study[field] = excerpt
                            }
                        }
                    }
                }
            }
            if let quote = study.finding?.quote {
                let normalized = quote.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
                study.duplicate = !seen.insert(normalized).inserted
            }
            output.append(study)
        }
        return output
    }

    func knowledge(_ books: [Book], papers: [Paper]) throws -> Knowledge {
        var graph = Knowledge()
        graph.addMetadata(books, papers: papers)
        var doi: [String:Paper] = [:], keys: [String:Paper] = [:]
        for paper in papers {
            if !paper.doi.isEmpty { doi[paper.doi.lowercased()] = paper }
            keys[paper.key.lowercased()] = paper
        }
        let markers = try NSRegularExpression(pattern: #"(?i)\b10\.\d{4,9}/[-._;()/:a-z0-9]+|(?<![\w.])@[\p{L}\p{N}_:.+-]+"#)
        var frequencies: [String:Int] = [:]
        for book in books {
            for term in summaries[book.id]?.terms ?? [] { frequencies[term, default: 0] += 1 }
        }
        for book in books {
            let doc = Knowledge.document(book.id)
            let terms = summaries[book.id]?.terms ?? []
            var counts: [String:Int] = [:], first: [String:Evidence] = [:]
            for row in data[book.id] ?? [] {
                try Task.checkCancellation()
                let source = Evidence(book: book.id, page: row.page, quote: row.text, scanned: row.scanned)
                if let range = row.text.range(of: #"(?i)\b(?:[\p{L}-]+ ){1,3}(theory|framework|paradigm|methodology)\b"#, options: .regularExpression) {
                    let title = String(row.text[range])
                    let key = "framework:" + title.lowercased()
                    graph.add(.init(id: key, kind: .concept, title: title, detail: "Framework candidate"))
                    graph.connect(doc, key, "Mentions", "Document", source)
                }
                for term in terms.intersection(words(row.text)) {
                    counts[term, default: 0] += 1
                    if first[term] == nil { first[term] = source }
                }
                if !papers.isEmpty {
                    let text = row.text as NSString
                    for match in markers.matches(in: row.text, range: NSRange(location: 0, length: text.length)) {
                        let token = text.substring(with: match.range).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".,;:"))
                        let paper = token.hasPrefix("@") ? keys[String(token.dropFirst())] : doi[token]
                        if let paper, paper.book != book.id {
                            graph.connect(doc, Knowledge.reference(paper.id), "Mentions reference", "Mentioned in", source)
                        }
                    }
                }
            }
            func weight(_ term: String) -> Double {
                let frequency = frequencies[term, default: 1]
                return Double(counts[term, default: 0]) * (1 + log(Double(books.count + 1) / Double(frequency + 1)))
            }
            let ranked = counts.keys.sorted { weight($0) == weight($1) ? $0 < $1 : weight($0) > weight($1) }
            for term in ranked.prefix(12) {
                let key = Knowledge.concept(term)
                graph.add(.init(id: key, kind: .concept, title: term))
                graph.connect(doc, key, "Contains", "Appears in", first[term])
            }
            for mark in book.highlights ?? [] {
                for term in words(mark.source.quote + " " + mark.note).intersection(terms) {
                    graph.connect("mark:" + mark.id.uuidString, Knowledge.concept(term), "Discusses", "Annotation", mark.source)
                }
            }
        }
        let concepts = graph.nodes.values.filter { $0.kind == .concept }.sorted { $0.id < $1.id }.prefix(160)
        var vectors: [(String,[Float])] = []
        for node in concepts {
            try Task.checkCancellation()
            let vector = encode(node.title)
            let scores = vectors.map { ($0.0, similarity($0.1, vector)) }
            if let best = scores.max(by: { $0.1 < $1.1 }), best.1 >= 0.65 {
                graph.connect(node.id, best.0, "Semantic neighbor", "Semantic neighbor")
            }
            vectors.append((node.id, vector))
        }
        graph.cluster()
        return graph
    }

    func links(_ id: UUID) -> [Connection] {
        guard let center = summaries[id] else { return [] }
        return summaries.compactMap { other, item -> Connection? in
            guard other != id else { return nil }
            let terms = center.terms.intersection(item.terms).sorted()
            let cosine = similarity(center.vector, item.vector)
            guard !terms.isEmpty || cosine >= 0.4 else { return nil }
            return Connection(id: other, score: cosine + min(0.3, Float(terms.count) * 0.04),
                              terms: Array(terms.prefix(3)))
        }.sorted { $0.score > $1.score }
    }
}
