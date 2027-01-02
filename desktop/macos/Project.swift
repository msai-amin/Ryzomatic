import SwiftUI

struct Project: Codable, Identifiable, Equatable {
    enum Stage: String, Codable, CaseIterable {
        case pending = "Unscreened", duplicate = "Duplicate", rejected = "Title excluded"
        case full = "Full text", excluded = "Full text excluded", included = "Included"
    }
    struct Decision: Codable, Equatable {
        var firstVote: Stage?
        var secondVote: Stage?
        var grades: [String:String]?
        var disputed: Bool { firstVote != nil && secondVote != nil && firstVote != secondVote }
        var stage = Stage.pending
        var reason = ""
        var design = "Quantitative"
        var checks: Set<String> = []
        var criteria: [String] {
            design == "Quantitative" ? ["Sampling justified", "Confounders addressed", "Outcomes validated", "Attrition reported"] :
                ["Sampling justified", "Reflexivity addressed", "Analysis transparent", "Triangulation reported"]
        }
    }
    struct Version: Codable, Identifiable, Equatable {
        var id = UUID()
        var origin: String?
        var date = Date()
        let text: String
        var writerFile: Data?
    }
    struct Insight: Codable, Equatable, Identifiable {
        var id = UUID()
        let title: String
        let text: String
        let sources: [Evidence]
    }
    var id = UUID()
    var title = "Untitled project"
    var framework: String?
    var protocolFields: [String:String]?
    var frameworkLabels: [String] {
        framework == "SPIDER" ? ["Sample","Phenomenon of interest","Design","Evaluation","Research type"] :
            ["Population","Intervention","Comparator","Outcome"]
    }
    var question = ""
    var inclusion = "", exclusion = ""
    var records: [UUID:Decision] = [:]
    var manuscript = ""
    var writerFile: Data?
    var versions: [Version] = []
    var insights: [Insight] = []
    var review: UUID?
    var roles: [String:String] = [:]

    mutating func snapshot(origin: String = "Manual snapshot") {
        guard versions.last?.text != manuscript || versions.last?.writerFile != writerFile else { return }
        versions.append(Version(origin: origin, text: manuscript, writerFile: writerFile))
    }
    var active: Set<UUID> { Set(records.filter { $0.value.stage == .included }.keys) }
    var flow: [String] {
        func n(_ stage: Stage) -> Int { records.values.filter { $0.stage == stage }.count }
        let screened = records.count - n(.pending) - n(.duplicate)
        return ["Identified: \(records.count)", "Duplicates removed: \(n(.duplicate)) · Pending: \(n(.pending))",
                "Screened: \(screened) · Title excluded: \(n(.rejected))",
                "Full texts: \(screened - n(.rejected)) · Pending: \(n(.full)) · Excluded: \(n(.excluded))",
                "Included: \(n(.included))"]
    }
    func duplicates(_ books: [Book], _ papers: [Paper]) -> Set<UUID> {
        var groups: [String:Set<UUID>] = [:]
        for b in books where records[b.id] != nil {
            let p = papers.first { $0.book == b.id }
            let title = (p?.title ?? b.title).lowercased().filter { $0.isLetter || $0.isNumber }
            if !title.isEmpty { groups[title, default: []].insert(b.id) }
            if let doi = p?.doi.lowercased(), !doi.isEmpty { groups["doi:" + doi, default: []].insert(b.id) }
        }
        return Set(groups.values.filter { $0.count > 1 }.flatMap { $0 })
    }
    func screeningReport(_ books: [Book], studies: [Study]) -> String {
        func cell(_ text: String) -> String {
            text.replacingOccurrences(of: "|", with: "\\|").split(whereSeparator: \.isNewline).joined(separator: " ")
        }
        var lines = ["# " + title, question, "Include: " + inclusion, "Exclude: " + exclusion,
                     flow.map { "> " + $0 }.joined(separator: "\n>\n> ↓\n>\n"),
                     "| Study | Stage | Reason | Quality checks | Evidence |", "|---|---|---|---|---|"]
        for b in books {
            guard let d = records[b.id] else { continue }
            let study = studies.first { $0.id == b.id }
            let evidence = Study.Field.allCases.compactMap { field in
                study?[field].map { "\(field.rawValue) (p. \($0.page + 1)): \($0.quote)" }
            }.joined(separator: "; ")
            let row = [study?.citation ?? b.title, d.stage.rawValue, d.reason, d.design + ": " + d.checks.sorted().joined(separator: ", "), evidence]
            lines.append("| " + row.map(cell).joined(separator: " | ") + " |")
        }
        lines += ["", "## Protocol · " + (framework ?? "PICO")]
        for label in frameworkLabels { lines.append("- \(label): " + (protocolFields?[label] ?? "Not recorded")) }
        lines.append("Disagreements: \(records.values.filter(\.disputed).count)")
        for b in books {
            guard let d = records[b.id] else { continue }
            lines += ["", "### " + b.title, "Reviewer A: " + (d.firstVote?.rawValue ?? "Pending"),
                      "Reviewer B: " + (d.secondVote?.rawValue ?? "Pending"),
                      "Final stage: " + d.stage.rawValue + " · " + d.reason]
            for (field,value) in (d.grades ?? [:]).sorted(by: { $0.key < $1.key }) { lines.append("- " + field + ": " + value) }
        }
        return lines.joined(separator: "\n")
    }

    static func key(_ book: Book, _ papers: [Paper]) -> String {
        if let k = papers.first(where: { $0.book == book.id })?.key, !k.isEmpty { return k }
        return book.id.uuidString
    }
    static func marker(_ book: Book, _ papers: [Paper], _ page: Int) -> String {
        "[@\(key(book, papers)), p. \(page + 1)]"
    }
    func document(_ books: [Book], _ papers: [Paper]) -> String {
        var refs: [String] = []
        for b in books {
            let k = Self.key(b, papers)
            guard manuscript.contains("[@\(k),") || manuscript.contains("[@\(k)]") else { continue }
            let paper = papers.first { $0.book == b.id }
            refs.append("[@\(k)] " + Study(id: b.id, title: b.title, paper: paper).citation)
        }
        for p in papers where !books.contains(where: { $0.id == p.book }) {
            if manuscript.contains("[@\(p.key),") || manuscript.contains("[@\(p.key)]") {
                refs.append("[@\(p.key)] " + Study(id:p.id,title:p.title,paper:p).citation)
            }
        }
        return manuscript + (refs.isEmpty ? "" : "\n\n## References\n\n" + refs.joined(separator: "\n\n"))
    }
    static func formatted(_ line: String) -> AttributedString {
        let prefix = line.hasPrefix("## ") ? 3 : line.hasPrefix("# ") ? 2 : 0
        let text = String(line.dropFirst(prefix))
        var value = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        if prefix > 0 { value.font = Font.system(size: prefix == 2 ? 22 : 17, weight: .bold) }
        return value
    }
    static func export(_ text: String, format: String) throws -> Data {
        let lines = text.components(separatedBy: "\n")
        switch format {
        case "docx":
            let output = NSMutableAttributedString()
            for line in lines {
                let paragraph = NSMutableAttributedString(attributedString: NSAttributedString(formatted(line)))
                if line.hasPrefix("#") {
                    paragraph.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: line.hasPrefix("# ") ? 22 : 17),
                                           range: NSRange(location: 0, length: paragraph.length))
                }
                output.append(paragraph)
                output.append(NSAttributedString(string: "\n"))
            }
            return try output.data(from: NSRange(location: 0, length: output.length), documentAttributes: [.documentType:NSAttributedString.DocumentType.officeOpenXML])
        case "tex":
            func escape(_ s: String) -> String {
                s.map { c in
                    if c == "\\" { return "\\textbackslash{}" }
                    if c == "^" { return "\\textasciicircum{}" }
                    if c == "~" { return "\\textasciitilde{}" }
                    return ("&%$#_{}".contains(c) ? "\\" : "") + String(c)
                }.joined()
            }
            let body = lines.map { line in
                let value = escape(String(formatted(line).characters))
                if line.hasPrefix("# ") { return "\\section{\(value)}" }
                if line.hasPrefix("## ") { return "\\subsection{\(value)}" }
                return value
            }.joined(separator: "\n\n")
            return Data("\\documentclass{article}\n\\begin{document}\n\(body)\n\\end{document}\n".utf8)
        default: return Data(text.utf8)
        }
    }
}
