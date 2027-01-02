import PDFKit
import Vision
import CoreImage
#if SCAN_TRACE
import CryptoKit
#endif

struct RevisionPage: Identifiable, Sendable {
    struct Run: Sendable {
        let text: String
        let change: Int
    }
    let id: Int
    let runs: [Run]
    let additions, deletions: Int

    static func compare(_ before: String, _ after: String, page: Int) throws -> RevisionPage {
        func words(_ text: String) -> [String] {
            PageLayout.searchText(text).replacingOccurrences(of:"−",with:"-")
                .split(whereSeparator:\.isWhitespace).map(String.init)
        }
        let left = words(before), right = words(after)
        var runs: [Run] = []
        var added = 0, removed = 0
        func emit(_ tokens: ArraySlice<String>, _ sign: Int) {
            guard !tokens.isEmpty else { return }
            runs.append(.init(text:tokens.joined(separator:" "),change:sign))
        }
        // Keep the working set bounded even for unrelated documents.
        for base in stride(from:0,to:max(left.count,right.count),by:320) {
            try Task.checkCancellation()
            let a = Array(left.dropFirst(base).prefix(320))
            let b = Array(right.dropFirst(base).prefix(320))
            if a == b { emit(a[...],0); continue }
            let diff = b.difference(from:a)
            var ins = IndexSet(), del = IndexSet()
            for change in diff {
                switch change {
                case .insert(let i,_,_): ins.insert(i)
                case .remove(let i,_,_): del.insert(i)
                }
            }
            added += ins.count
            removed += del.count
            var i = 0, j = 0
            while i < a.count || j < b.count {
                let u = i, v = j
                while del.contains(i) { i += 1 }
                while ins.contains(j) { j += 1 }
                emit(a[u..<i],-1)
                emit(b[v..<j],1)
                let w = i
                while i < a.count && j < b.count && !del.contains(i) && !ins.contains(j) { i += 1; j += 1 }
                emit(a[w..<i],0)
            }
        }
        return RevisionPage(id:page,runs:runs,additions:added,deletions:removed)
    }
}

enum ScanRestore {
    #if SCAN_TRACE
    static func fixedRaster(_ page: PDFPage, scale: CGFloat) throws -> CGImage {
        let bounds = page.bounds(for:.cropBox)
        let size = CGSize(width:bounds.width*scale,height:bounds.height*scale)
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0, max(size.width,size.height) <= 4096,
              let space = CGColorSpace(name:CGColorSpace.sRGB)
        else { throw LocalError("Invalid scan geometry") }
        let rounding: FloatingPointRoundingRule
        if CommandLine.arguments.contains("--source-grid") {
            // These fixtures are authored at 300 dpi. Avoid rounding a
            // second time in the direction of the resampling operation.
            rounding = scale < 300.0/72 ? .up : .down
        } else {
            rounding = CommandLine.arguments.contains("--inward")
                ? .down : (CommandLine.arguments.contains("--outward") ? .up : .toNearestOrAwayFromZero)
        }
        let width = max(1,Int(size.width.rounded(rounding)))
        let height = max(1,Int(size.height.rounded(rounding)))
        guard let surface = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,
                                      bytesPerRow:width*4,space:space,
                                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw LocalError("Missing bitmap context") }
        let rect = CGRect(x:0,y:0,width:width,height:height)
        surface.setFillColor(gray:1,alpha:1)
        surface.fill(rect)
        surface.clip(to:rect)
        surface.interpolationQuality = .default
        surface.scaleBy(x:CGFloat(width)/bounds.width,y:CGFloat(height)/bounds.height)
        page.draw(with:.cropBox,to:surface)
        guard let image = surface.makeImage() else { throw LocalError("Missing scan raster") }
        return image
    }

    // Hash visible bytes only: provider row padding is not image evidence.
    static func fingerprint(_ image: CGImage) throws -> String {
        guard let data = image.dataProvider?.data, let start = CFDataGetBytePtr(data),
              CFDataGetLength(data) >= image.height*image.bytesPerRow
        else { throw LocalError("Missing scan pixels") }
        defer { withExtendedLifetime(data) {} }
        var hash = SHA256()
        for y in 0..<image.height {
            hash.update(bufferPointer:UnsafeRawBufferPointer(
                start:start.advanced(by:y*image.bytesPerRow),
                count:(image.width*image.bitsPerPixel+7)/8))
        }
        return hash.finalize().map { String(format:"%02x",$0) }.joined()
    }
    #endif
    static func consensus(_ angles: [Double]) -> Double {
        let samples = angles.filter { abs($0) < 0.2 }.sorted()
        guard samples.count >= 2 else { return 0 }
        let center = samples[samples.count/2]
        let aligned = samples.filter { abs($0-center) < 0.012 }
        guard aligned.count > samples.count/2 else { return 0 }
        let angle = (aligned[aligned.count/2]+aligned[(aligned.count-1)/2])/2
        return abs(angle) < 0.0015 ? 0 : angle
    }

    static func skew(_ image: CGImage) throws -> Double {
        let detect = VNRecognizeTextRequest()
        detect.recognitionLevel = .fast
        detect.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage:image).perform([detect])
        let samples = (detect.results ?? []).compactMap { line -> Double? in
            let dx = (line.bottomRight.x-line.bottomLeft.x)*CGFloat(image.width)
            let dy = (line.bottomRight.y-line.bottomLeft.y)*CGFloat(image.height)
            guard dx > 70 else { return nil }
            return atan2(dy,dx)
        }
        return consensus(samples)
    }

    static func clean(_ input: CIImage, contrast: Double, levelShadows: Bool) -> CIImage {
        var gray = input.applyingFilter("CIColorControls",parameters:[kCIInputSaturationKey:0])
        if levelShadows {
            // Estimate paper brightness over an area wider than a stroke.
            // Limit gain in dark regions and clamp edges before blurring.
            let paper = gray.clampedToExtent()
                .applyingFilter("CIMorphologyMaximum",parameters:[kCIInputRadiusKey:10])
                .applyingFilter("CIGaussianBlur",parameters:[kCIInputRadiusKey:6])
                .applyingFilter("CIExposureAdjust",parameters:[kCIInputEVKey:0.8])
                .applyingFilter("CIColorClamp",parameters:["inputMinComponents":CIVector(x:0.12,y:0.12,z:0.12,w:1),
                                                           "inputMaxComponents":CIVector(x:1,y:1,z:1,w:1)])
                .cropped(to:gray.extent)
            gray = paper.applyingFilter("CIDivideBlendMode",parameters:[kCIInputBackgroundImageKey:gray])
        }
        return gray.applyingFilter("CIColorControls",parameters:[kCIInputContrastKey:contrast])
    }

    // Re-OCR a separate raster copy. Original page coordinates never refer to
    // the transformed image, and no old text layer is overlaid on new pixels.
    static func restore(_ doc: PDFDocument, pages: [Int], rotation: Int, contrast: Double,
                        levelShadows: Bool = false, destination: URL) throws {
        let ci = CIContext(options:[.useSoftwareRenderer:true])
        var media = CGRect(x:0,y:0,width:612,height:792)
        guard let context = CGContext(destination as CFURL,mediaBox:&media,nil) else { throw LocalError("Cannot create PDF.") }
        defer { context.closePDF() }
        for pageIndex in pages {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let page = doc.page(at:pageIndex) else { throw LocalError("Missing page.") }
                let bounds = page.bounds(for:.cropBox)
                let scale = 2400 / max(1,bounds.width,bounds.height)
                #if SCAN_TRACE && FIXED_SCAN
                let raw = try fixedRaster(page,scale:scale)
                #else
                let thumb = page.thumbnail(of:CGSize(width:bounds.width*scale,height:bounds.height*scale),for:.cropBox)
                guard let raw = thumb.cgImage(forProposedRect:nil,context:nil,hints:nil) else { throw LocalError("Cannot rasterize page.") }
                #endif
                let oriented = CIImage(cgImage:raw).oriented(rotation == 90 ? .right : rotation == 180 ? .down : rotation == 270 ? .left : .up)
                let adjusted = clean(oriented,contrast:contrast,levelShadows:levelShadows)
                guard let preview = ci.createCGImage(adjusted,from:adjusted.extent) else { throw LocalError("Cannot clean scan.") }
                try Task.checkCancellation()
                let angle = try skew(preview)
                let image: CGImage
                if angle == 0 { image = preview }
                else {
                    let upright = CIImage(cgImage:preview).transformed(by:CGAffineTransform(rotationAngle:-angle))
                    let opaque = upright.composited(over:CIImage(color:.white))
                    guard let rendered = ci.createCGImage(opaque,from:upright.extent.integral) else { throw LocalError("Scan conversion failed.") }
                    image = rendered
                }
                try Task.checkCancellation()
                var rect = CGRect(x:0,y:0,width:CGFloat(image.width)/scale,height:CGFloat(image.height)/scale)
                let data = Data(bytes:&rect,count:MemoryLayout<CGRect>.size)
                context.beginPDFPage([kCGPDFContextMediaBox as String:data] as CFDictionary)
                context.draw(image,in:rect)
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.automaticallyDetectsLanguage = true
                try VNImageRequestHandler(cgImage:image).perform([request])
                #if SCAN_TRACE && FIXED_SCAN
                var observations = request.results ?? []
                // Sparse pages have room for a larger recognition pass.
                // Uniform scaling preserves normalized Vision coordinates.
                if CommandLine.arguments.contains("--sparse"), let lines = request.results,
                   !lines.isEmpty, lines.count <= 10 {
                    let scaled = CIImage(cgImage:image).applyingFilter("CILanczosScaleTransform",
                        parameters:[kCIInputScaleKey:2.0,kCIInputAspectRatioKey:1.0])
                    guard let enlarged = ci.createCGImage(scaled,from:scaled.extent.integral)
                    else { throw LocalError("Missing sparse scan") }
                    let retry = VNRecognizeTextRequest()
                    retry.recognitionLevel = .accurate
                    retry.automaticallyDetectsLanguage = true
                    try VNImageRequestHandler(cgImage:enlarged).perform([retry])
                    if let second = retry.results, second.count == lines.count,
                       zip(lines,second).allSatisfy({ $0.boundingBox.intersects($1.boundingBox) }) {
                        observations = second
                    }
                }
                #else
                let observations = request.results ?? []
                #endif
                #if SCAN_TRACE
                let transcript = observations.compactMap { $0.topCandidates(1).first?.string }
                print("TRACE",destination.lastPathComponent,angle,
                      try fingerprint(raw),try fingerprint(preview),try fingerprint(image),
                      SHA256.hash(data:Data(transcript.joined(separator:"\n").utf8)))
                #endif
                context.setTextDrawingMode(.invisible)
                for observation in observations {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    let box = observation.boundingBox.applying(CGAffineTransform(scaleX:rect.width,y:rect.height))
                    // Scale the whole run, including glyph advances. Stretching
                    // just the text matrix makes PDFKit invent spaces in words.
                    let font = NSFont(name:"Helvetica",size:12) ?? NSFont.systemFont(ofSize:12)
                    let line = CTLineCreateWithAttributedString(NSAttributedString(string:candidate.string,
                        attributes:[.font:font,.kern:0,.ligature:0]))
                    var ascent: CGFloat = 0, descent: CGFloat = 0
                    let width = CTLineGetTypographicBounds(line,&ascent,&descent,nil)
                    guard !box.isEmpty, width > 0, ascent+descent > 0 else { continue }
                    context.saveGState()
                    context.translateBy(x:box.minX,y:box.minY)
                    context.scaleBy(x:box.width/width,y:box.height/(ascent+descent))
                    context.textMatrix = .identity
                    context.textPosition = CGPoint(x:0,y:descent)
                    CTLineDraw(line,context)
                    context.restoreGState()
                }
                context.endPDFPage()
            }
        }
    }
}

struct PaperRecipe: Sendable {
    var extract = true
    var epub = false
    var restore = false
    var levelShadows = false
    var split = false
    var strip = false
    var contrast = 1.25
    var rotation = 0
    var valid: Bool { extract || epub || restore || split || strip }
}

actor PaperTools {
    static func pages(_ selection: String, count: Int) throws -> [Int] {
        let value = selection.trimmingCharacters(in:.whitespaces)
        guard count > 0 else { throw LocalError("Empty document.") }
        if value.isEmpty || value.lowercased() == "all" { return Array(0..<count) }
        var out: [Int] = []
        var seen = Set<Int>()
        for piece in value.components(separatedBy:",") {
            let ends = piece.components(separatedBy:"-").map { $0.trimmingCharacters(in:.whitespaces) }
            guard ends.count <= 2, let a = Int(ends[0]), let b = Int(ends.last!), a > 0, b >= a, b <= count
            else { throw LocalError("Invalid range. Pages must be between 1 and \(count).") }
            for n in (a-1)..<b {
                guard seen.insert(n).inserted else { throw LocalError("Repeated page \(n+1).") }
                out.append(n)
            }
        }
        return out
    }

    func inspect(_ book: Book, library: Library, page: Int, research: Research) async throws -> PaperPage {
        let doc = try library.read(book)
        guard let p = doc.page(at:page) else { throw LocalError("Page unavailable.") }
        var section = "Body"
        let hints = await TableGeometry.hints(p)
        let sheet = try PaperPage.read(p,number:page,digest:Maintenance.hash(library.file(book)),section:&section,hints:hints)
        if sheet.tables.contains(where:{ $0.numericOnly != true }) {
            try await research.refreshTableLabels(sheet,source:sheet.ocrText ?? p.string ?? "",book:book,library:library)
        }
        return sheet
    }

    func chapters(_ book: Book, library: Library) throws -> [PaperChapter] {
        try PaperChapters.list(library.read(book))
    }

    func images(_ sheet: PaperPage, book: Book, library: Library) throws -> [Data] {
        let crops = sheet.figures + (sheet.equations ?? []).map(\.crop)
        guard !crops.isEmpty else { return [] }
        let doc = try library.read(book)
        guard let page = doc.page(at:sheet.number) else { throw LocalError("Page unavailable.") }
        return try crops.map { try Task.checkCancellation(); return try $0.png(page) }
    }

    func revisions(_ book: Book, other: Book, library: Library) throws -> [RevisionPage] {
        let a = try library.read(book), b = try library.read(other)
        var result: [RevisionPage] = []
        for n in 0..<max(a.pageCount,b.pageCount) {
            try Task.checkCancellation()
            try autoreleasepool {
                func text(_ doc: PDFDocument) throws -> String {
                    guard n < doc.pageCount, let p = doc.page(at:n) else { return "" }
                    if let text = p.string, !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { return text }
                    return try Research.recognize(p)
                }
                let change = try RevisionPage.compare(text(a),text(b),page:n)
                if change.additions+change.deletions > 0 { result.append(change) }
            }
        }
        return result
    }

    private func worker(_ job: [String:Any]) throws {
        let root = Offline.root
        let py = root.appendingPathComponent("Manim/bin/python")
        guard FileManager.default.isExecutableFile(atPath:py.path) else { throw LocalError("Use the offline edition for PDF rewriting.") }
        let dir = try VisualOutput()
        let input = dir.directory.appendingPathComponent("job.json")
        try JSONSerialization.data(withJSONObject:job).write(to:input)
        let handle = try FileHandle(forReadingFrom:input)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = py
        process.arguments = ["-IB",root.appendingPathComponent("paper_tools.py").path]
        process.environment = ["PATH":"/usr/bin:/bin","HOME":dir.directory.path,"TMPDIR":dir.directory.path]
        process.currentDirectoryURL = dir.directory
        process.standardInput = handle
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        try Task.checkCancellation()
        try OwnedWorkers.shared.run(process)
        let deadline = ProcessInfo.processInfo.systemUptime + 180
        while process.isRunning {
            if Task.isCancelled || ProcessInfo.processInfo.systemUptime > deadline {
                process.terminate()
                process.waitUntilExit()
                try Task.checkCancellation()
                throw LocalError("PDF operation timed out.")
            }
            Thread.sleep(forTimeInterval:0.05)
        }
        guard process.terminationStatus == 0 else { throw LocalError("Cannot rewrite this document. Check for encryption or damaged pages.") }
    }

    func rewrite(source: URL, pages: [Int] = [], rotation: Int = 0, append: URL? = nil,
                 strip: Bool = false, destination: URL) throws {
        guard source.standardizedFileURL != destination.standardizedFileURL,
              !FileManager.default.fileExists(atPath:destination.path) else { throw LocalError("Choose a new output file.") }
        var sources: [[String:Any]] = [["file":source.path,"pages":pages,"rotation":rotation]]
        if let append { sources.append(["file":append.path,"rotation":0]) }
        let tmp = try VisualOutput()
        let result = tmp.directory.appendingPathComponent("rewrite.pdf")
        try worker(["kind":"pdf","sources":sources,"strip":strip,"output":result.path])
        try Task.checkCancellation()
        guard let pdf = PDFDocument(url:result), pdf.pageCount > 0, !pdf.isLocked else { throw LocalError("Invalid result.") }
        try FileManager.default.moveItem(at:result,to:destination)
    }

    func prepare(_ book: Book, library: Library, recipe: PaperRecipe, output: URL) async throws -> URL {
        guard book.ext == "pdf" else { throw LocalError("Select a PDF for preparation.") }
        guard recipe.valid else { throw LocalError("Choose a preparation step.") }
        let file = FileManager.default
        let stage = output.appendingPathComponent(".processing-"+UUID().uuidString)
        try file.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? file.removeItem(at:stage) }
        let doc = try library.read(book)
        var src = library.file(book)
        var input = library
        if recipe.restore {
            src = stage.appendingPathComponent(src.lastPathComponent)
            try ScanRestore.restore(doc,pages:Array(0..<doc.pageCount),rotation:recipe.rotation,
                                    contrast:recipe.contrast,levelShadows:recipe.levelShadows,destination:src)
            input = Library(root:stage)
        }
        let folder = stage.appendingPathComponent(book.id.uuidString)
        if recipe.extract || recipe.epub {
            _ = try await Extraction.process(book,library:input,output:stage,restored:recipe.restore)
        } else { try file.createDirectory(at:folder,withIntermediateDirectories:false) }
        if recipe.epub {
            try worker(["kind":"epub","title":book.title,"folder":folder.path,"output":folder.appendingPathComponent("Reading.epub").path])
        }
        if recipe.split {
            for chapter in try PaperChapters.list(doc) {
                try rewrite(source:src,pages:Array(chapter.pages),strip:recipe.strip,
                            destination:folder.appendingPathComponent("Pages-\(chapter.pages.lowerBound+1)-\(chapter.pages.upperBound).pdf"))
            }
        }
        if recipe.strip {
            try rewrite(source:src,strip:true,destination:folder.appendingPathComponent("Without-document-metadata.pdf"))
        }
        if recipe.restore { try file.moveItem(at:src,to:folder.appendingPathComponent("Restored.pdf")) }
        try Task.checkCancellation()
        let title = String(book.title.prefix(72)).replacingOccurrences(of:"/",with:"-")
        let dest = output.appendingPathComponent(title+"-"+String(UUID().uuidString.prefix(8)))
        try file.moveItem(at:folder,to:dest)
        return dest
    }
}
