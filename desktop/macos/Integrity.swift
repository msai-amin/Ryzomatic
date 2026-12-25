import Foundation

enum Integrity {
    static func section(_ claim: String) -> String {
        let words = Finding.keywords(claim)
        if !words.isDisjoint(with: ["methods","participants","randomized","sample","recruited","protocol"]) { return "Methods" }
        if !words.isDisjoint(with: ["conclude","suggests","implies","conclusion","recommend"]) { return "Conclusions" }
        if claim.contains(where: { $0.isNumber }) || !words.isDisjoint(with: ["results","observed","found"]) { return "Results" }
        return "Claim"
    }
    static func sentences(_ paragraph: String) -> [String] {
        // Do not split after a decimal, abbreviation or the page marker inside a citation.
        let joined = paragraph.replacingOccurrences(of: #"([.!?])\s+(\[@[^\]]+\])"#, with: " $2$1", options: .regularExpression)
        var units: [String] = []
        // PDF page markers such as "p. 2" must not end a sentence.
        let masked = NSMutableString(string: joined)
        for match in joined.matches(of: #/\[@[^\]]+\]/#) {
            let range = NSRange(match.range, in: joined)
            masked.replaceCharacters(in: range, with: String(repeating: "x", count: range.length))
        }
        let plain = masked as String
        plain.enumerateSubstrings(in: plain.startIndex..<plain.endIndex, options: .bySentences) { _, range, _, _ in
            let value = (joined as NSString).substring(with: NSRange(range, in: plain)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { units.append(value) }
        }
        return units
    }
    static func issues(_ claim: String, _ source: String) -> [String] {
        var flags: [String] = []
        func plain(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let evidence = plain(source)
        for match in claim.matches(of: #/["“]([^"”]+)["”]/#) {
            if !evidence.contains(plain(String(match.1))) { flags.append("Quotation not found verbatim") }
        }
        func stats(_ line: String) -> Set<String> {
            Set(line.lowercased().matches(of: #/(?:(?:\b(?:n|p|r|or|rr|hr|sd|ci)\s*[=<>≤≥]\s*)?[−+-]?(?:\d+(?:[.,]\d+)?|\.\d+)(?:\s*(?:%|percent\b|mg\b|kg\b|g\b|ml\b|mm\b|cm\b|km\b|ms\b|hours?\b|days?\b|years?\b|participants?\b|patients?\b|students?\b|subjects?\b))?)/#)
                .map { String($0.output).filter { !$0.isWhitespace } })
        }
        let missing = stats(claim).subtracting(stats(source))
        if !missing.isEmpty { flags.append("Unmatched numbers or units: " + missing.sorted().joined(separator: ", ")) }
        let words = Finding.keywords(claim)
        let context = Finding.keywords(source)
        if !words.isDisjoint(with: ["causes","caused","causal","leads","prevents","proves"]),
           !context.isDisjoint(with: ["correlation","associated","association","observational","correlated","survey"]) {
            flags.append("Causal claim from association · consider confounding or reverse causation")
        }
        if !words.isDisjoint(with: ["always","everyone","never","proves","guarantees"]) {
            flags.append("Check universal assumption against the sample")
        }
        let design = #/\brandomi[sz]ed\b/#
        if claim.lowercased().contains(design), !source.lowercased().contains(design),
           !context.isDisjoint(with: ["observational","retrospective","survey"]) {
            flags.append("Random assignment is not established by this study design")
        }
        let negative = #/\b(not (statistically )?significant|non-?significant)\b/#
        if claim.lowercased().contains("significant"), !claim.lowercased().contains(negative),
           source.lowercased().contains(negative) {
            flags.append("Check significance against the reported outcome")
        }
        if Project.direction(claim) * Project.direction(source) < 0 { flags.append("Possible opposite result") }
        return flags
    }
    static func style(_ text: String) -> [Project.Insight] {
        var results: [Project.Insight] = []
        let pairs = [("randomised","randomized"),("behaviour","behavior"),("meta-analysis","metaanalysis"),("data set","dataset"),("wellbeing","well-being")]
        let lower = text.lowercased()
        for (a,b) in pairs where lower.contains(a) && lower.contains(b) {
            results.append(.init(title: "Terminology variation", text: a + " / " + b, sources: []))
        }
        let keys = text.matches(of: #/\[@([^,\]\s]+)/#).map { String($0.1) }
        for (key,list) in Dictionary(grouping: keys, by: { $0 }) where keys.count >= 3 && list.count * 2 > keys.count {
            results.append(.init(title: "Source concentration", text: "@\(key) accounts for \(list.count) of \(keys.count) citations.", sources: []))
        }
        return results
    }
    static func reason(_ studies: [Study]) -> [Project.Insight] {
        let rows = studies.filter(\.included)
        var signals = Project.gaps(rows)
        for (i,s) in rows.enumerated() {
            guard let e = s.finding else { continue }
            let method = s.method?.quote ?? ""
            let warnings = issues(e.quote, method + " " + e.quote)
            if !warnings.isEmpty {
                signals.append(.init(title: "Check inference · " + s.title, text: warnings.joined(separator: "\n"),
                                     sources: [e] + [s.method].compactMap { $0 }))
            }
            guard i > 0, let other = rows[i-1].finding else { continue }
            let methods = [rows[i-1].method,s.method].compactMap { $0 }
            if !methods.isEmpty {
                signals.append(.init(title: "Study design and population", text: "Compare recruitment, controls and population before pooling these results. Selection effects could explain differences.", sources: methods))
            }
            func significance(_ quote: String) -> Bool? {
                let q = quote.lowercased()
                if q.contains("not significant") || q.contains("non-significant") { return false }
                if let number = q.firstMatch(of: #/\bp\s*=\s*(0?\.\d+)/#), let p = Double(number.1) { return p < 0.05 }
                return q.contains("significant") ? true : nil
            }
            if let a = significance(e.quote), let b = significance(other.quote), a != b {
                signals.append(.init(title: "Different significance signals", text: "Check thresholds, power and uncertainty. A difference in significance does not establish different effects.", sources: [e,other]))
            }
        }
        return signals
    }
}
