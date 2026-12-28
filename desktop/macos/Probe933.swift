import PDFKit

@main struct Probe933 {
    struct Row: Decodable {
        struct Origin: Decodable { struct Box: Decodable {}; let boxes: [Box] }
        let page: Int, start: Int, text: String, origin: Origin
    }
    struct Archive: Decodable { let passages: [Row] }

    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "pdf" }.sorted { $0.path < $1.path }
        precondition(files.count == 100)
        var passed = 0
        for url in files {
            try autoreleasepool {
                let index = url.deletingPathExtension().appendingPathExtension("research.plist")
                let rows = try PropertyListDecoder().decode(Archive.self, from: Data(contentsOf:index)).passages
                let doc = PDFDocument(url:url)!
                for row in [rows[0], rows[rows.count/2]] {
                    let page = doc.page(at:row.page)!
                    let raw = (page.string ?? "") as NSString
                    let range = NSRange(location:row.start,length:row.text.utf16.count)
                    let actual = NSMaxRange(range) <= raw.length ? raw.substring(with:range) : ""
                    let selection = page.selection(for:range)
                    if actual == row.text && selection?.bounds(for:page).isEmpty == false && !row.origin.boxes.isEmpty {
                        passed += 1
                    } else {
                        print(url.lastPathComponent, row.page+1, range, "boxes",row.origin.boxes.count,
                            "selection",selection?.string?.prefix(80) ?? "", "expected",row.text.prefix(80),
                            "actual",actual.prefix(80),"located",raw.range(of:row.text))
                    }
                }
            }
        }
        print("Locations",passed)
        if passed != 200 { exit(1) }
    }
}
