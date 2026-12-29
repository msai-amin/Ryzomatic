import Foundation

@main struct Recovery924 {
    static func main() throws {
        guard PageLayout.searchText("multi-\ncolumn text") == "multicolumn text",
              PageLayout.searchText("A-\nB") == "A- B",
              PageLayout.cell("42",in:"Model\tScore\nAlpha\t42") == "Row: Alpha \u{B7} Column: Score",
              PageLayout.cell("42",in:"Model  Score\nAlpha  42\nBeta  42") == nil,
              PageLayout.cell("42",in:"Model\tScore\tGroup\nAlpha\t42") == nil,
              !Integrity.issues("A randomized study", "An observational survey").isEmpty,
              !Integrity.issues("The effect was significant", "The effect was not statistically significant").isEmpty,
              Integrity.issues("The effect was not significant", "The effect was not significant").isEmpty
        else { throw LocalError("Layout or scientific checks regressed") }
        let source = Evidence(book: UUID(),page:0,quote:"Value 42.",scanned:false,offset:10,answerSpan:"42")
        let repeated = "Value 42. Value 42."
        var ambiguous = source
        ambiguous.offset = nil
        var numeric = Evidence(book:UUID(),page:0,quote:"East scored 42. West scored 42.",scanned:false)
        numeric.mark("42",question:"What score did West receive?")
        guard numeric.literalRange?.location == 28 else { throw LocalError("Incorrect repeated numeric citation") }
        numeric.mark("42",question:"Which score?")
        guard numeric.literalRange == nil else { throw LocalError("Ambiguous number was highlighted") }
        guard let range = source.locate(in:repeated), range.location==10,
              source.focus(in:range)==NSRange(location:16,length:2),
              ambiguous.locate(in:repeated)==nil else { throw LocalError("Unsafe citation") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = Library(root:root)
        defer { try? FileManager.default.removeItem(at:root) }
        _ = try library.load()
        let b = Book(name:"Test.txt",ext:"txt")
        try "source".write(to:library.file(b),atomically:true,encoding:.utf8)
        let books = [b]
        var desk = Workspace()
        try QuitJournal.persist(books,desk,in:library)
        desk.favorites.insert(b.id)
        let journal = QuitJournal(books:books,workspace:desk,
            previousWorkspace:try Maintenance.hash(root.appendingPathComponent("workspace.json")))
        try JSONEncoder().encode(journal).write(to:QuitJournal.file(library),options:.atomic)
        try QuitJournal.recover(library)
        guard try Workspace.load(library)==desk else { throw LocalError("Interrupted save not recovered") }
        var newer = desk
        newer.findings.append(Finding(question:"test",scope:"one",answer:"source",sources:[]))
        try newer.save(library)
        try JSONEncoder().encode(journal).write(to:QuitJournal.file(library),options:.atomic)
        try QuitJournal.recover(library)
        guard try Workspace.load(library)==newer else { throw LocalError("Reverted newer workspace") }
        try ExportCheckpoint(book:b.id,page:12).save(library)
        guard try ExportCheckpoint.load(library)?.page==12 else { throw LocalError("Missing restart point") }
        try ExportCheckpoint.clear(library)
        guard try ExportCheckpoint.load(library)==nil else { throw LocalError("Cancellation left restart point") }
        let child = Process()
        child.executableURL = URL(fileURLWithPath:"/bin/sleep")
        child.arguments = ["60"]
        try OwnedWorkers.shared.run(child)
        guard OwnedWorkers.shared.hasRunningChildren else { throw LocalError("Missing child") }
        OwnedWorkers.shared.shutdown()
        guard !child.isRunning, !OwnedWorkers.shared.hasRunningChildren else { throw LocalError("Leaked child") }
        print("Recovery journal, newer workspace and audiobook checkpoint passed")
    }
}
