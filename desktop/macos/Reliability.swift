import SwiftUI
import Charts

private struct CalibrationPanel: View {
    let estimates: [Double]
    private struct Profile: Decodable { let validation: [[Double]] }
    private static let bins: [[Double]] = {
        let file = Offline.root.appendingPathComponent("Verifier/confidence927.json")
        guard let data = try? Data(contentsOf:file),
              let profile = try? JSONDecoder().decode(Profile.self,from:data) else { return [] }
        return profile.validation.filter { $0.count == 3 && $0.allSatisfy { $0.isFinite } }
    }()

    var body: some View {
        HStack(spacing:24) {
            VStack(alignment:.leading) {
                Text("Returned answers by confidence").font(.headline)
                Chart(0..<10,id: \.self) { i in
                    let n = estimates.filter { min(9,Int($0*10)) == i }.count
                    BarMark(x:.value("Confidence",Double(i)*0.1 + 0.05), y:.value("Answers",n))
                }.chartXScale(domain:0...1)
            }
            if !Self.bins.isEmpty {
                VStack(alignment:.leading) {
                    Text("Historical QA calibration").font(.headline)
                    Chart {
                        ForEach(0...1,id: \.self) { end in
                            LineMark(x:.value("Estimate",Double(end)),y:.value("Exact",Double(end)))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Self.bins.indices,id: \.self) { i in
                            PointMark(x:.value("Estimate",Self.bins[i][0]),y:.value("Exact",Self.bins[i][1]))
                                .foregroundStyle(.teal)
                        }
                    }.chartXScale(domain:0...1).chartYScale(domain:0...1)
                }
            }
        }.frame(height:130)
    }
}

private struct CitationDetail: View {
    let source: Evidence
    private var excerpt: Text {
        guard let answer=source.answerSpan, let local=source.literalRange,
              let range=Range(local,in:source.quote) else { return Text(source.quote) }
        let marked = Text(answer).bold().foregroundColor(.accentColor)
        return Text("\(String(source.quote[..<range.lowerBound]))\(marked)\(String(source.quote[range.upperBound...]))")

    }
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            Text("File page \(source.page+1) · \(source.origin?.section ?? "Excerpt")").font(.headline)
            if let caption=source.origin?.caption { Text(caption).font(.caption) }
            if let column=source.origin?.column { Text("Column \(column)").font(.caption) }
            if let value=source.answerSpan, let label=source.tableCell?.label ?? PageLayout.cell(value,in:source.quote) { Text(label) }
            excerpt.textSelection(.enabled)
            if let origin=source.origin {
                if let box=origin.boxes.first {
                    Text("First line: x \(Int(box.x)), y \(Int(box.y)) · \(origin.boxes.count) regions").font(.caption)
                }
                Text(origin.digest).font(.caption.monospaced()).textSelection(.enabled)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct ReliabilityView: View {
    @Environment(\.dismiss) private var dismiss
    let findings: [Finding]

    var body: some View {
        let entries = findings.flatMap { finding in
            (finding.checks ?? []).map { (check:$0,sources:finding.sources) }
        }
        let rows = entries.map { $0.check }
        let accepted = rows.filter(\.accepted)
        let supported = accepted.filter { $0.scores?.verdict == "Supported" }.count
        let conflicts = rows.filter {
            $0.category == "Contradicted" || $0.category == "Ambiguous" || $0.scores?.verdict == "Contradicted"
        }.count
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Evidence reliability").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if rows.isEmpty {
                ContentUnavailableView("No strict checks yet", systemImage: "chart.bar.xaxis")
            } else {
                Text("Evidence coverage: \(accepted.count)/\(rows.count) answered  ·  \(supported) supported by NLI  ·  \(conflicts) potential conflicts")
                Text("Reader margin compares the best span with no answer. NLI estimates support for the question and span, not factual accuracy.")
                    .foregroundStyle(.secondary)
                CalibrationPanel(estimates:accepted.compactMap(\.confidence))
                List(rows.indices.reversed(), id: \.self) { index in
                    let check = rows[index]
                    VStack(alignment: .leading, spacing: 5) {
                        Text(check.question).bold()
                        if let confidence = check.confidence {
                            Text("Estimated span accuracy: \(confidence, format: .percent.precision(.fractionLength(0)))")
                        }
                        if let category = check.category {
                            Text(!Ollama.strict30 && category == "Supported" && (check.confidence ?? 1) < 0.65 ? "Uncertain" :
                                 category == "Insufficient" ? "Insufficient evidence" : category).bold()
                        }
                        if let s = check.signals, let a = s.answerability, let r = s.relevance,
                           let p = s.support, let o = s.opposition {
                            Text("Answerable \(a, format: .percent) · Relevant \(r, format: .percent) · Support \(p, format: .percent) · Opposition \(o, format: .percent)")
                        } else if let score = check.signals?.answerability {
                            Text("Answerability score: \(score, format: .percent)")
                        }
                        if let origin = check.origin {
                            Text("\(origin.method) · \(origin.section) · p. \(origin.label)")
                            if let confidence = origin.confidence {
                                Text("OCR confidence \(confidence, format: .percent)")
                            }
                            Text("Source SHA-256: \(origin.digest.prefix(16))…").font(.caption.monospaced())
                        }
                        if !entries[index].sources.isEmpty || check.audit != nil {
                            DisclosureGroup("Evidence inspector") {
                                ForEach(entries[index].sources.indices,id: \.self) { i in
                                    CitationDetail(source:entries[index].sources[i])
                                }
                                if let supporting=check.corroboratingSources, !supporting.isEmpty {
                                    Text("Additional supporting citations").bold()
                                    ForEach(supporting.indices,id: \.self) { i in
                                        CitationDetail(source:supporting[i])
                                    }
                                }
                                if let counter = check.reviewSources, !counter.isEmpty {
                                    Text("Evidence requiring review").bold()
                                    ForEach(counter.indices, id: \.self) { i in
                                        CitationDetail(source:counter[i])
                                    }
                                }
                                if let audit = check.audit {
                                    Text(audit.joined(separator:"\n")).font(.caption).textSelection(.enabled)
                                }
                            }
                        }
                        Text(check.reason).foregroundStyle(check.accepted ? Color.primary : .orange)
                        if let scores = check.scores, let rank = check.rank, let margin = check.margin {
                            Text("Passage \(rank) of \(check.candidates) · Reader margin \(margin, specifier: "%.2f") · Generator agreement: \(check.agreement ? "yes" : "no")")
                            Text("NLI: \(scores.verdict) · Support \(scores.entailment, format: .percent.precision(.fractionLength(0))) · Conflict \(scores.contradiction, format: .percent.precision(.fractionLength(0)))")
                        }
                    }.padding(.vertical, 5)
                }
            }
        }.padding(22).frame(minWidth: 650, idealWidth: 730, minHeight: 570, idealHeight: 660)
    }
}
