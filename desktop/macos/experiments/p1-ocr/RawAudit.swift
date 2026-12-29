import PDFKit

enum RawAudit {
    struct Quote: Encodable {
        let text: String
        let rect: CGRect
    }
    struct Input: Encodable {
        struct Page: Encodable {
            let index: Int
            let quotes: [Quote]
        }
        let digest: String
        let pages: [Page]
    }
    struct Snapshot: Decodable {
        let index: Int
        let text: String
        let offsets: [Int?]
    }

    private static func read(_ url: URL, input: Input) throws -> [Snapshot] {
        let task = Process(), writer = Pipe(), reader = Pipe()
        task.executableURL = URL(fileURLWithPath:".build/930/p1-eval/raw-reader")
        task.arguments = [url.path]
        task.standardInput = writer
        task.standardOutput = reader
        let data = try JSONEncoder().encode(input)
        try task.run()
        defer {
            if task.isRunning { task.terminate(); task.waitUntilExit() }
        }
        try writer.fileHandleForWriting.write(contentsOf:data)
        try writer.fileHandleForWriting.close()
        let result = reader.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw LocalError("Raw reader failed") }
        let snapshots = try JSONDecoder().decode([Snapshot].self,from:result)
        guard snapshots.map(\.index) == input.pages.map(\.index) else { throw LocalError("Changed page order") }
        return snapshots
    }

    // The index uses only full native snapshots. Selection offsets are
    // produced by the worker before this independent archive consistency
    // check, and are never adjusted. No expected keys enter this method.
    static func read(_ url: URL, source: VerifiedStream, quotes: [Int:[Quote]], order: [Int],
                     count: Int) throws -> Set<String> {
        guard Set(order) == Set(quotes.keys), order.count == quotes.count else {
            throw LocalError("Incomplete raw read request")
        }
        let all = Array(0..<count)
        var pending = Set(order)
        var keys = Set<String>()
        func attempt(_ route: [Int]) throws {
            try Task.checkCancellation()
            let input = Input(digest:source.digest,pages:route.map { n in
                Input.Page(index:n,quotes:pending.contains(n) ? quotes[n] ?? [] : [])
            })
            for snapshot in try read(url,input:input) where pending.contains(snapshot.index) {
                let index = snapshot.index
                let raw = snapshot.text as NSString
                let pins = source.pages[index] ?? []
                guard pins.allSatisfy({ pin in
                    let range = NSRange(location:pin.start,length:pin.text.utf16.count)
                    return NSMaxRange(range) <= raw.length &&
                        raw.substring(with:range).utf16.elementsEqual(pin.text.utf16)
                }) else { continue }
                guard let items = quotes[index], items.count == snapshot.offsets.count else {
                    throw LocalError("Missing selections")
                }
                var verified = Set<String>()
                for (offset, quote) in zip(snapshot.offsets,items) {
                    guard let n = offset, n >= 0, n <= raw.length-quote.text.utf16.count,
                          raw.substring(with:NSRange(location:n,length:quote.text.utf16.count))
                            .utf16.elementsEqual(quote.text.utf16) else { break }
                    verified.insert("\(source.digest):\(index):\(n):\(n+quote.text.utf16.count)")
                }
                if verified.count != items.count { continue }
                keys.formUnion(verified)
                pending.remove(index)
            }
        }
        try attempt(order)
        // Keep document initialization constant on direct retries. Loading
        // unrelated intervening pages can change the ordering of math runs.
        for index in pending.sorted().prefix(8) {
            if pending.contains(index) { try attempt(index == 0 ? [0] : [0,index]) }
        }
        if !pending.isEmpty { try attempt(all) }
        if !pending.isEmpty { try attempt(Array(all.reversed())) }
        if !pending.isEmpty { print("RAW unverified pages",pending.sorted()) }
        return keys
    }
}
