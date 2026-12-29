import AppKit
import Vision

// The recognizer receives only a raster and top-left pixel rectangles.
// No PDF, native text layer, OCR hints or reference values.
struct Reading: Encodable {
    let text: String
    let confidence: Float
}

guard CommandLine.arguments.count == 2,
      let data = try? Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])),
      let raster = NSBitmapImageRep(data:data)?.cgImage else {
    fatalError("A raster is required")
}
let input = FileHandle.standardInput.readDataToEndOfFile()
let rectangles = try JSONDecoder().decode([[Int]].self,from:input)
var readings: [[Reading]] = []
for rect in rectangles {
    try autoreleasepool {
        guard rect.count == 4, rect[0] >= 0, rect[1] >= 0,
              rect[2] <= raster.width, rect[3] <= raster.height,
              rect[0] < rect[2], rect[1] < rect[3],
              let crop = raster.cropping(to:CGRect(x:rect[0],y:rect[1],
                                                   width:rect[2]-rect[0],height:rect[3]-rect[1]))
        else { throw CocoaError(.fileReadCorruptFile) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage:crop).perform([request])
        readings.append((request.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .compactMap { item in
                guard let word = item.topCandidates(1).first else { return nil }
                return Reading(text:word.string,confidence:word.confidence)
            })
    }
}
FileHandle.standardOutput.write(try JSONEncoder().encode(readings))
