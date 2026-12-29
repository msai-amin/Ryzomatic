import PDFKit
import Vision

// A suspected grid can consume isolated equation tags. Compare unmasked
// readings without mixing their offsets or claiming a transcription.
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

    // One missing observation is tolerable. A contradictory tag at the
    // same location, duplicate number or disagreement on location is not.
    static func consensus(_ reads: [Reading], excluding prior: [PaperEquation], frame: CGRect) -> [PaperEquation] {
        guard reads.count == 3 else { return [] }
        var candidates = [String:PaperEquation]()
        for (a,b) in [(0,1),(0,2),(1,2)] {
            for eq in corroborate(reads[a],reads[b],excluding:prior,frame:frame) {
                guard let id = eq.number, candidates[id] == nil else { continue }
                let tag = eq.source
                let safe = reads.allSatisfy { observation in
                    let matches = observation.equations.filter { $0.number == id }
                    guard matches.count <= 1 else { return false }
                    for peer in observation.equations {
                        guard let mark = marker(peer) else {
                            if peer.number == id { return false }
                            continue
                        }
                        if peer.number == id {
                            guard mark.text == tag.text, mark.rect.intersects(tag.rect),
                                  abs(mark.rect.midY-tag.rect.midY) < min(mark.rect.height,tag.rect.height)*0.5
                            else { return false }
                        } else if mark.rect.intersects(tag.rect) { return false }
                    }
                    return true
                }
                if safe { candidates[id] = eq }
            }
        }
        return candidates.values.sorted { $0.source.rect.midY > $1.source.rect.midY }
    }

    static func checks() throws {
        let frame = CGRect(x:0,y:0,width:600,height:800)
        func sample(_ number: String, at y: CGFloat) -> Reading {
            let text = "(\(number))"
            let rect = CGRect(x:520,y:y,width:20,height:12)
            let tag = PaperSpan(text:text,start:0,box:.init(rect))
            let eq = PaperEquation(source:tag,number:number,marker:nil,region:.init(rect),imageOnly:true)
            return Reading(transcript:text as NSString,equations:[eq])
        }
        let a = sample("2",at:120), b = sample("2",at:121)
        let absent = Reading(transcript:"",equations:[])
        let duplicate = Reading(transcript:a.transcript,equations:a.equations+a.equations)
        let good = consensus([a,absent,b],excluding:[],frame:frame)
        try PaperCheck.check(good.count == 1 && good[0].imageOnly && good[0].latex == nil,
                             "Failed to preserve corroborated crop")
        for third in [duplicate,sample("3",at:121),sample("2",at:180)] {
            try PaperCheck.check(consensus([a,b,third],excluding:[],frame:frame).isEmpty,
                                 "Accepted conflicting equation marker")
        }
        try PaperCheck.check(consensus([a,absent,absent],excluding:[],frame:frame).isEmpty &&
                             consensus([a,b,absent],excluding:a.equations,frame:frame).isEmpty,
                             "Uncorroborated or repeated equation")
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
