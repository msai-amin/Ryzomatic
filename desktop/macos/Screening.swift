import SwiftUI

struct ProtocolForm: View {
    @Binding var project: Project
    var body: some View {
        DisclosureGroup("Review protocol") {
            Picker("Framework", selection: Binding(get: { project.framework ?? "PICO" }, set: { project.framework = $0 })) {
                Text("PICO").tag("PICO")
                Text("SPIDER").tag("SPIDER")
            }
            ForEach(project.frameworkLabels, id: \.self) { key in
                TextField(key, text: Binding(get: { project.protocolFields?[key] ?? "" }, set: { value in
                    if project.protocolFields == nil { project.protocolFields = [:] }
                    project.protocolFields?[key] = value
                }), axis: .vertical)
            }
        }
        Text("Reviewer disagreements: \(project.records.values.filter(\.disputed).count)").font(.caption)
    }
}

struct StudyAssessment: View {
    @Binding var decision: Project.Decision
    @State private var reviewer = 0
    private let risks = ["Selection bias","Measurement bias","Confounding","Missing outcomes","Selective reporting"]
    var vote: Binding<Project.Stage?> { reviewer == 0 ? $decision.firstVote : $decision.secondVote }
    var body: some View {
        DisclosureGroup("Reviewer decisions") {
            Picker("Reviewer", selection: $reviewer) {
                Text("A").tag(0)
                Text("B").tag(1)
            }.pickerStyle(.segmented)
            Picker("Decision", selection: vote) {
                Text("Pending").tag(Project.Stage?.none)
                ForEach(Project.Stage.allCases.filter { $0 != .pending }, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            if decision.disputed { Label("Disagreement · adjudicate final stage", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
        }
        DisclosureGroup("Risk of bias and evidence grade") {
            ForEach(risks + ["Certainty"], id: \.self) { label in
                let options = label == "Certainty" ? ["High","Moderate","Low","Very low"] : ["Low","Some concerns","High","Unclear"]
                Picker(label, selection: Binding(get: { decision.grades?[label] ?? "" }, set: { value in
                    if decision.grades == nil { decision.grades = [:] }
                    decision.grades?[label] = value
                })) {
                    Text("Unrated").tag("")
                    ForEach(options, id: \.self) { Text($0).tag($0) }
                }
            }
        }
    }
}
