import PDFKit
import SwiftUI

struct PDFPages: UIViewRepresentable {
    let view: PDFView
    func makeUIView(context: Context) -> PDFView { view }
    func updateUIView(_ view: PDFView, context: Context) {}
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ReaderView: View {
    @ObservedObject var model: ReaderModel
    @ObservedObject var ink: InkController
    @ObservedObject var speech: Speech

    var body: some View {
        PDFPages(view: model.pdf)
            .ignoresSafeArea(edges: .bottom)
            .overlay {
                if model.count == 0 {
                    ContentUnavailableView("Open a document", systemImage: "books.vertical",
                                           description: Text("Choose one from the library, or import a PDF."))
                        .background(Color(uiColor: .systemBackground))
                }
            }
            .overlay(alignment: .bottomLeading) {
                if model.count > 0 {
                    Text("Page \(model.page + 1) of \(model.count)").font(.caption.monospacedDigit())
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule()).padding()
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle(model.book?.title ?? "Ryzomatic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { tools }
            .inspector(isPresented: $model.showPanel) {
                PanelView(model: model).inspectorColumnWidth(min: 280, ideal: 330, max: 420)
            }
            .sheet(isPresented: Binding(get: { model.exported != nil }, set: { if !$0 { model.exported = nil } })) {
                if let url = model.exported { ShareSheet(url: url) }
            }
    }

    @ToolbarContentBuilder private var tools: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if ink.writing {
                Button { ink.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                Button { ink.redo() } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                Toggle(isOn: $ink.fingers) { Label("Draw with finger", systemImage: "hand.draw") }
            }
            Toggle(isOn: Binding(get: { ink.writing }, set: ink.write)) {
                Label("Write", systemImage: "pencil.tip.crop.circle")
            }
            .accessibilityValue("\(ink.strokes) strokes on this page")
            .disabled(model.count == 0)
            if !ink.writing {
                Menu {
                    ForEach(Ink.allCases, id: \.self) { color in
                        Button(color.rawValue.capitalized) { model.highlight(color) }
                    }
                } label: { Label("Highlight selection", systemImage: "highlighter") }
                .disabled(!model.hasSelection)
                Button { model.toggleSpeech() } label: {
                    Label(speech.active && !speech.paused ? "Pause reading" : "Read aloud",
                          systemImage: speech.active && !speech.paused ? "pause.fill" : "headphones")
                }.disabled(model.count == 0)
                if speech.active {
                    Button { speech.stop() } label: { Label("Stop reading", systemImage: "stop.fill") }
                }
            }
            Button { Task { await model.export() } } label: {
                Label("Share annotated PDF", systemImage: "square.and.arrow.up")
            }.disabled(model.count == 0 || model.exporting)
            Button { model.showPanel.toggle() } label: { Label("Notes and highlights", systemImage: "sidebar.right") }
        }
    }
}
