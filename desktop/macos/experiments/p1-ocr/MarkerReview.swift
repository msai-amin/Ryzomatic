import PDFKit
import Vision

// Review only. A suspected grid can consume isolated equation tags. Check
// unmasked observations at two scales; never insert their offsets into the
// original OCR stream, or credit the resulting crop as a transcription.
enum MarkerReview {
    struct Reading {
        let transcript: NSString
        let equations: [PaperEquation]
    }

    static func observe(_ page: PDFPage, size: CGFloat) throws -> Reading {
        try Task.checkCancellation()
        let frame = page.bounds(for:.cropBox)
        let scale = size / max(1,frame.width,frame.height)
        let thumbnail = page.thumbnail(of:CGSize(width:frame.width*scale,height:frame.height*scale),for:.cropBox)
        guard let image = thumbnail.cgImage(forProposedRect:nil,context:nil,hints:nil) else {
            throw LocalError("Missing marker review raster")
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage:image).perform([request])
        var text = ""
        var lines: [PaperSpan] = []
        for item in request.results ?? [] {
            guard let value = item.topCandidates(1).first?.string, !value.isEmpty else { continue }
            let box = item.boundingBox.applying(CGAffineTransform(scaleX:frame.width,y:frame.height))
                .offsetBy(dx:frame.minX,dy:frame.minY)
            lines.append(PaperSpan(text:value,start:text.utf16.count,box:.init(box)))
            text += value+"\n"
        }
        return Reading(transcript:text as NSString,equations:PaperEquation.find(lines,frame:frame))
    }

    static func marker(_ equation: PaperEquation) -> PaperSpan? {
        equation.imageOnly ? equation.source : equation.marker
    }

    static func corroborate(_ a: Reading, _ b: Reading, excluding prior: [PaperEquation],
                            frame: CGRect) -> [PaperEquation] {
        var results: [PaperEquation] = []
        for eq in a.equations {
            guard let id = eq.number, Int(id) != nil,
                  !prior.contains(where:{ $0.number == id }),
                  a.equations.filter({ $0.number == id }).count == 1,
                  let tag = marker(eq), tag.rect.minX > frame.minX+0.78*frame.width else { continue }
            let peers = b.equations.filter { $0.number == id }
            guard peers.count == 1, let peer = peers.first, let other = marker(peer),
                  tag.text.utf16.elementsEqual(other.text.utf16),
                  a.transcript.substring(with:tag.range).utf16.elementsEqual(tag.text.utf16),
                  b.transcript.substring(with:other.range).utf16.elementsEqual(other.text.utf16),
                  tag.rect.intersects(other.rect), frame.contains(tag.rect), frame.contains(other.rect),
                  abs(tag.rect.midY-other.rect.midY) < min(tag.rect.height,other.rect.height)*0.5,
                  !prior.contains(where:{ ($0.marker ?? $0.source).rect.intersects(tag.rect) })
            else { continue }
            let region = eq.region.rect.union(peer.region.rect).intersection(frame)
            guard region.contains(tag.rect), region.contains(other.rect) else { continue }
            results.append(.init(source:tag, number:id, marker:nil, region:.init(region), imageOnly:true))
        }
        return results
    }
}
