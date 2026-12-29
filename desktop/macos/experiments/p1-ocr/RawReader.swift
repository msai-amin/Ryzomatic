import CryptoKit
import PDFKit

// Keep indexing independent of the AppKit host and its launch history.
// The requests intentionally contain no prior offsets or reference keys.
struct Request: Decodable {
    let digest: String
    let pages: [Page]
    struct Page: Decodable {
        let index: Int
        let quotes: [Quote]
    }
    struct Quote: Decodable {
        let text: String
        let rect: CGRect
    }
}

struct Snapshot: Encodable {
    let index: Int
    let text: String
    let offsets: [Int?]
}

func locate(_ quote: Request.Quote, in text: NSString, on page: PDFPage) -> Int? {
    guard !quote.text.isEmpty, !quote.rect.isEmpty else { return nil }
    var cursor = 0, found: Int?
    while cursor < text.length {
        let hit = text.range(of:quote.text,options:.literal,
                             range:NSRange(location:cursor,length:text.length-cursor))
        if hit.location == NSNotFound { break }
        cursor = hit.location+1
        guard let selection = page.selection(for:hit),
              selection.string?.utf16.elementsEqual(quote.text.utf16) == true else { continue }
        let rect = selection.bounds(for:page)
        let common = rect.intersection(quote.rect)
        if !common.isEmpty && common.width*common.height >= 0.9*max(
            rect.width*rect.height,quote.rect.width*quote.rect.height) {
            if found != nil { return nil }
            found = hit.location
        }
    }
    return found
}

let json = FileHandle.standardInput.readDataToEndOfFile()
let request = try JSONDecoder().decode(Request.self,from:json)
let bytes = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
guard SHA256.hash(data:bytes).map({ String(format:"%02x",$0) }).joined() == request.digest,
      let doc = PDFDocument(data:bytes) else { throw CocoaError(.fileReadCorruptFile) }
var snapshots: [Snapshot] = []
for item in request.pages {
    try autoreleasepool {
        guard item.index >= 0, item.index < doc.pageCount,
              let page = doc.page(at:item.index), let text = page.string else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let offsets = item.quotes.map { locate($0,in:text as NSString,on:page) }
        snapshots.append(Snapshot(index:item.index,text:text,offsets:offsets))
    }
}
FileHandle.standardOutput.write(try JSONEncoder().encode(snapshots))
