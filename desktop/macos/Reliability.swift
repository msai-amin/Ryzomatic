import SwiftUI

struct ReliabilityView: View {
    @Environment(\.dismiss) private var dismiss
    let findings: [Finding]

    var body: some View {
        let rows = findings.flatMap { $0.checks ?? [] }
        let accepted = rows.filter(\.accepted)
        let supported = accepted.filter { $0.scores?.verdict == "Supported" }.count
        let conflicts = rows.filter { $0.scores?.verdict == "Contradicted" }.count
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
                List(rows.indices.reversed(), id: \.self) { index in
                    let check = rows[index]
                    VStack(alignment: .leading, spacing: 5) {
                        Text(check.question).bold()
                        if let confidence = check.confidence {
                            Text("Estimated span accuracy: \(confidence, format: .percent.precision(.fractionLength(0)))")
                        }
                        if let category = check.category { Text(category).bold() }
                        if let s = check.signals, let a = s.answerability, let r = s.relevance,
                           let p = s.support, let o = s.opposition {
                            Text("Answerable \(a, format: .percent) · Relevant \(r, format: .percent) · Support \(p, format: .percent) · Opposition \(o, format: .percent)")
                        }
                        if let origin = check.origin {
                            Text("\(origin.method) · \(origin.section) · p. \(origin.label)")
                            if let confidence = origin.confidence {
                                Text("OCR confidence \(confidence, format: .percent)")
                            }
                            Text("Source SHA-256: \(origin.digest.prefix(16))…").font(.caption.monospaced())
                        }
                        Text(check.reason).foregroundStyle(check.accepted ? Color.primary : .orange)
                        if let scores = check.scores, let rank = check.rank, let margin = check.margin {
                            Text("Passage \(rank) of \(check.candidates) · Reader margin \(margin, specifier: "%.2f") · Generator agreement: \(check.agreement ? "yes" : "no")")
                            Text("NLI: \(scores.verdict) · Support \(scores.entailment, format: .percent.precision(.fractionLength(0))) · Conflict \(scores.contradiction, format: .percent.precision(.fractionLength(0)))")
                        }
                    }.padding(.vertical, 5)
                }
            }
        }.padding(22).frame(width: 650, height: 480)
    }
}
