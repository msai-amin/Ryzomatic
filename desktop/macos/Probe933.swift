import PDFKit

@main struct Probe933 {
    struct Row: Decodable {
        let page: Int, start: Int, text: String, origin: CitationOrigin
    }
    struct Archive: Decodable { let passages: [Row] }

    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "pdf" }.sorted { $0.path < $1.path }
        precondition(files.count == 100)
        var passed = 0, relocated = 0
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
                    let citation = Evidence(book: UUID(),page:row.page,quote:row.text,scanned:false,
                                            offset:row.start,origin:row.origin)
                    if let hit = citation.locate(in:raw as String), !row.origin.boxes.isEmpty,
                       raw.substring(with:hit).utf16.elementsEqual(row.text.utf16),
                       page.selection(for:hit)?.bounds(for:page).isEmpty == false {
                        if hit != range {
                            guard citation.selection(on:page,range:hit) != nil else {
                                print("Unverified relocation",url.lastPathComponent,row.page+1,range,hit)
                                continue
                            }
                            relocated += 1
                        }
                        passed += 1
                    } else {
                        print(url.lastPathComponent, row.page+1, range, "boxes",row.origin.boxes.count,
                            "selection",selection?.string?.prefix(80) ?? "", "expected",row.text.prefix(80),
                            "actual",actual.prefix(80),"located",raw.range(of:row.text))
                    }
                }
            }
        }
        FileHandle.standardError.write(Data("Raw offsets: \(passed-relocated), verified relocations: \(relocated)\n".utf8))
        print("Locations",passed)
        if passed != 200 { exit(1) }
    }
}
