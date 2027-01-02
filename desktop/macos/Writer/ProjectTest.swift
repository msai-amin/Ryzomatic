import AppKit
import PDFKit

@main struct WriterProjectTest {
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--request") {
            let passage=try WriterPassage("The experiments was repeated twice [@smith2020, p. 2].")
            let request=Ollama.writerRequest(passage,action:"Proofread",model:CommandLine.arguments.last!)
            FileHandle.standardOutput.write(try JSONEncoder().encode(request))
            return
        }
        if CommandLine.arguments.contains("--review") {
            let passage=try WriterPassage("The experiments was repeated twice [@smith2020, p. 2].")
            let bytes=FileHandle.standardInput.readDataToEndOfFile()
            guard let payload=try? JSONDecoder().decode([String:String].self,from:bytes),
                  payload.count==1, let text=payload["text"], let reviewed=try? passage.reviewed(text) else {
                print("Model response rejected by Writer")
                exit(1)
            }
            print(reviewed)
            return
        }
        let example=try WriterPassage("The 12 trials was recorded [@test, p. 14].")
        let correction=try example.reviewed("The 12 trials were recorded.")
        precondition(correction=="The 12 trials were recorded [@test, p. 14].")
        for invalid in ["The 13 trials were recorded.", "Title\nThe 12 trials were recorded.",
                        "# Results of 12 trials","The 12 trials [@false] were recorded.","**12 trials**"] {
            precondition((try? example.reviewed(invalid))==nil)
        }
        let record:[String:Any]=["key":"ABCDEF12","library":["type":"user","id":123]]
        let uri=ZoteroReader.itemURI(record)
        precondition(uri=="http://zotero.org/users/123/items/ABCDEF12")
        precondition(ZoteroReader.itemURI(["key":"ABCDEF12","library":["id":0,"type":"user"]])==nil)
        var fixture=Workspace()
        let imported=Paper(zotero:"ABCDEF12",key:"smith2020",title:"Research")
        var linked=imported
        linked.zoteroURI=uri
        precondition(fixture.importReferences([imported])==1)
        precondition(fixture.importReferences([linked])==0 && fixture.references?.first?.zoteroURI==uri)
        print("PASS URI linking, no users/0 fallback, protected numbers, structure and page markers")
        let signed=try WriterPassage("The estimate was −0.12 with $x_i$ unchanged.")
        precondition((try? signed.reviewed("The estimate was ±0.12 with $x_i$ unchanged."))==nil)
        precondition((try? signed.reviewed("The estimate was −0.12 with $x_j$ unchanged."))==nil)
        print("PASS signed values and inline math protection")
        _ = NSApplication.shared
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = Library(root:url)
        _ = try library.load()
        defer { try? FileManager.default.removeItem(at:url) }
        var legacy = Project()
        legacy.manuscript = "# Title\nA test passage."
        legacy.snapshot()
        let json = try JSONEncoder().encode(legacy)
        precondition(!String(decoding:json,as:UTF8.self).contains("writerFile"))
        var project = try JSONDecoder().decode(Project.self,from:json)
        let text = project.manuscript
        let file = try Project.export(text,format:"docx")
        project.writerFile = file
        project.snapshot()
        project.snapshot()
        precondition(project.versions.count == 2)
        project.manuscript = "Second draft"
        project.writerFile = try Project.export(project.manuscript,format:"docx")
        var desk = Workspace()
        desk.projects = [project]
        try desk.save(library)
        let loaded = try Workspace.load(library)
        guard let old = loaded.projects?.first?.versions.last else { throw LocalError("Missing snapshot") }
        precondition(old.writerFile == file && old.text == text && loaded == desk)
        let tex = try Project.export(text,format:"tex")
        let md = try Project.export(text,format:"md")
        precondition(String(decoding:tex,as:UTF8.self).contains("\\section{Title}"))
        precondition(String(decoding:md,as:UTF8.self) == text)
        print("PASS legacy project, rich snapshot, workspace, Markdown and TeX")
        let book = Book(name:"Study.txt",ext:"txt")
        try "The observatory is in Lisbon.".write(to:library.file(book),atomically:true,encoding:.utf8)
        let research = Research()
        let marker = Project.marker(book,[],0)
        let unresolved = try await research.audit("Unknown claim [@Missing, p. 11]",books:[book],papers:[])
        precondition(unresolved.contains { $0.title.contains("Missing or ambiguous") })
        let unavailable = try await research.audit("Questionable statement "+marker,books:[book],papers:[])
        precondition(unavailable.contains { $0.sources.isEmpty && $0.title.contains("Page") })
        let uncited = try await research.audit("The trial enrolled 42 participants.",books:[book],papers:[])
        precondition(uncited.contains { $0.title.contains("missing citation") })
        print("PASS unknown source, unindexed page, missing citation")
    }
}
