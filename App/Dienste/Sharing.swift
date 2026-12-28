import A31Core
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

extension UTType {
    /// Umzugsdatei von A31 (`.a31`), angemeldet in der Info.plist.
    static let a31Backup = UTType(exportedAs: "app.a31.backup")
}

/// Datei, die gerade geteilt wird oder als Umzugsdatei geöffnet wurde.
struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// Das Teilen-Menü von iOS (WhatsApp, AirDrop, „In Dateien sichern“ …).
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Macht aus dem Bericht ein PDF in A4. Der Text kommt aus der App, geladen wird nichts.
@MainActor
final class PDFMaker: NSObject, WKNavigationDelegate {
    private let web: WKWebView
    private var done: CheckedContinuation<Bool, Never>?

    override init() {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842), configuration: config)
        super.init()
        web.navigationDelegate = self
    }

    func make(html: String, to url: URL) async -> Bool {
        let loaded = await withCheckedContinuation { c in
            done = c
            web.loadHTMLString(html, baseURL: nil)
        }
        guard loaded else { return false }
        let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(web.viewPrintFormatter(), startingAtPageAt: 0)
        renderer.setValue(NSValue(cgRect: page), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: page.insetBy(dx: 42, dy: 48)), forKey: "printableRect")
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, page, nil)
        for i in 0..<max(1, renderer.numberOfPages) {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: i, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return data.write(to: url, atomically: true)
    }

    private func finish(_ ok: Bool) {
        done?.resume(returning: ok)
        done = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(true) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(false) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(false) }
}
