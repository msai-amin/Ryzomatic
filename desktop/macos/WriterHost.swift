import SwiftUI
import WebKit
import PDFKit

// The page can report editor state or open a selection for review.
// It cannot initiate generation, file access or network requests.
@MainActor
final class WriterHost: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    struct State {
        let data: Data
        let text: String
        let pages: Int
        let revisions: Int

        init(_ message: [String:Any]) throws {
            guard let body = message["base64"] as? String, body.utf8.count <= 32*1024*1024,
                  let data = Data(base64Encoded: body), data.starts(with: [80,75,3,4]),
                  let text = message["text"] as? String else { throw LocalError("Invalid Writer save.") }
            self.data = data
            self.text = text
            pages = message["pages"] as? Int ?? 0
            revisions = message["revisions"] as? Int ?? 0
        }
    }
    private let file: URL
    let web: WKWebView
    @Published private(set) var ready = false
    @Published private(set) var summary = ""
    @Published var error = ""
    var update: ((State)->Void)?
    var reviseSelection: ((String)->Void)?
    private var initial: [String:Any] = [:]

    init(file: URL = Bundle.main.resourceURL!.appendingPathComponent("Writer/writer.html")) {
        // A bundle URL is relative to its bundle. It never equals the absolute
        // URL WebKit navigates to, so the policy below would cancel the page.
        self.file = file.absoluteURL.standardizedFileURL
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        web = WKWebView(frame: CGRect(x:0,y:0,width:900,height:640), configuration: config)
        super.init()
        web.navigationDelegate = self
    }
    func open(data: Data?, text: String, title: String, template: String = "") {
        closePage()
        initial = ["text":text, "title":title, "template":template]
        if let data { initial["base64"] = data.base64EncodedString() }
        web.configuration.userContentController.add(self,name:"writer")
        web.loadFileURL(file,allowingReadAccessTo:file.deletingLastPathComponent())
    }
    func closePage() {
        ready = false
        web.configuration.userContentController.removeScriptMessageHandler(forName:"writer")
        web.stopLoading()
        initial = [:]
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy)->Void) {
        let allowed = action.targetFrame?.isMainFrame == true && action.request.url?.standardizedFileURL == file
        if !allowed { NSLog("Writer blocked navigation to %@", action.request.url?.absoluteString ?? "an empty address") }
        decisionHandler(allowed ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let input = initial
        initial = [:]
        Task {
            do { _ = try await perform("load",input) }
            catch { self.error = error.localizedDescription }
        }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        self.error = error.localizedDescription
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        ready = false
        error = "Writer closed unexpectedly. Reopen the last saved version."
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.webView === web,
              let value = message.body as? [String:Any] else { return }
        if let reason = value["error"] as? String { error = reason; return }
        if value["ready"] as? Bool == true { ready = true; return }
        guard ready else { return }
        if let text=value["reviseSelection"] as? String {
            guard !text.isEmpty, text.count<=4800, !text.contains(where:\.isNewline) else { return }
            reviseSelection?(text)
            return
        }
        do { _ = try accept(value) } catch { self.error = error.localizedDescription }
    }
    func perform(_ action: String, _ payload: [String:Any] = [:]) async throws -> Any? {
        let result = try await web.callAsyncJavaScript("""
            try { return await window.writer(action, payload) }
            catch (error) { return {writerError:String(error.message || error)} }
            """,arguments:["action":action,"payload":payload],in:nil,contentWorld:.page)
        if let message = (result as? [String:Any])?["writerError"] as? String { throw LocalError(message) }
        return result
    }
    func revisionTarget() async throws -> (text:String,ticket:Int?) {
        guard ready, let value = try await perform("target") as? [String:Any], let text=value["text"] as? String
        else { throw LocalError("Wait for the document to open.") }
        return (text,value["ticket"] as? Int)
    }
    func replace(_ original:String, with proposed:String, ticket:Int?) async throws {
        var payload:[String:Any] = ["old":original,"text":proposed]
        if let ticket { payload["ticket"]=ticket }
        _ = try await perform("edit",payload)
    }
    private func accept(_ raw: [String:Any]) throws -> State {
        let state = try State(raw)
        summary = "\(state.pages) pages · \(state.text.split(whereSeparator: \.isWhitespace).count) words · \(state.revisions) revisions"
        update?(state)
        return state
    }
    @discardableResult func flush() async throws -> State {
        guard ready, let raw = try await perform("snapshot") as? [String:Any] else {
            throw LocalError("Writer is not ready.")
        }
        return try accept(raw)
    }

    // Render the editor's print DOM offscreen, not a screenshot of its scroll view.
    func pdf() async throws -> Data {
        guard let html = try await perform("print") as? String else { throw LocalError("Print layout unavailable.") }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let printView = WKWebView(frame:CGRect(x:0,y:0,width:1200,height:1400),configuration:config)
        let policy = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; img-src blob: data:; font-src data:\">"
        printView.loadHTMLString(html.replacingOccurrences(of:"<head>",with:"<head>"+policy),baseURL:nil)
        for _ in 0..<300 {
            if !printView.isLoading { break }
            try await Task.sleep(for:.milliseconds(50))
        }
        let script = """
        await document.fonts.ready;
        return Array.from(document.querySelectorAll('.dxw-page'),p=>{
          p.style.boxShadow='none';const r=p.getBoundingClientRect();return [r.x,r.y,r.width,r.height]
        })
        """
        guard let pages = try await printView.callAsyncJavaScript(script,arguments:[:],in:nil,contentWorld:.page) as? [[Double]],
              !pages.isEmpty else { throw LocalError("No printable pages.") }
        let result = PDFDocument()
        for p in pages {
            guard p.count == 4, p[2]>0, p[3]>0 else { throw LocalError("Invalid page dimensions.") }
            let options = WKPDFConfiguration()
            options.rect = CGRect(x:p[0],y:p[1],width:p[2],height:p[3])
            let bytes = try await printView.pdf(configuration:options)
            guard let page = PDFDocument(data:bytes)?.page(at:0) else { throw LocalError("PDF rendering failed.") }
            result.insert(page,at:result.pageCount)
        }
        guard let data = result.dataRepresentation() else { throw LocalError("PDF export failed.") }
        return data
    }
}

struct WriterCanvas: NSViewRepresentable {
    let host: WriterHost
    func makeNSView(context:Context) -> WKWebView { host.web }
    func updateNSView(_ view:WKWebView,context:Context) {}
}
