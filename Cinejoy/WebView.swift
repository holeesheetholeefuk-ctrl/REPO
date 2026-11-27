import SwiftUI
import WebKit
import SafariServices

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

struct ExternalLink: Identifiable {
    let id = UUID()
    let url: URL
}

/// Receives messages from the injected player script (weak-friendly: no retain cycle with the model).
final class ScriptBridge: NSObject, WKScriptMessageHandler {
    var handler: (([String: Any]) -> Void)?
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        if let body = message.body as? [String: Any] { handler?(body) }
    }
}
