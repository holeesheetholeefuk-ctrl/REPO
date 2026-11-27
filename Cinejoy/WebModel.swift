import SwiftUI
import WebKit
import Network

@MainActor
final class WebModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published var progress: Double = 0
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var failed = false
    @Published var externalLink: ExternalLink?

    let webView: WKWebView
    private let startURL: URL
    private let allowedHosts: [String]
    private var observers: [NSKeyValueObservation] = []
    private let monitor = NWPathMonitor()

    init(startURL: URL, allowedHosts: [String], hideSelectors: [String] = []) {
        self.startURL = startURL
        self.allowedHosts = allowedHosts

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.websiteDataStore = .default()              // persistent logins/cookies
        config.applicationNameForUserAgent = AppConfig.userAgentSuffix
        config.userContentController.addUserScript(
            WKUserScript(source: WebModel.nativeFeelScript(hide: hideSelectors),
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: false)
        )

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true   // swipe from edge to go back
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.underPageBackgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        #if DEBUG
        webView.isInspectable = true
        #endif

        // Native pull-to-refresh
        let refresh = UIRefreshControl()
        refresh.tintColor = .white
        refresh.addAction(UIAction { [weak self] _ in self?.webView.reload() }, for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        observers = [
            webView.observe(\.estimatedProgress) { [weak self] wv, _ in
                let v = wv.estimatedProgress
                Task { @MainActor in self?.progress = v }
            },
            webView.observe(\.isLoading) { [weak self] wv, _ in
                let v = wv.isLoading
                Task { @MainActor in self?.isLoading = v }
            },
            webView.observe(\.canGoBack) { [weak self] wv, _ in
                let v = wv.canGoBack
                Task { @MainActor in self?.canGoBack = v }
            }
        ]

        // Auto-retry when the connection comes back.
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in if self?.failed == true { self?.reload() } }
        }
        monitor.start(queue: .global(qos: .utility))

        webView.load(URLRequest(url: startURL))
    }

    // MARK: Actions
    func goBack() { webView.goBack() }

    func reload() {
        failed = false
        if let url = webView.url { webView.load(URLRequest(url: url)) }
        else { webView.load(URLRequest(url: startURL)) }
    }

    // MARK: WKNavigationDelegate
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .allow }

        // tel:, mailto:, itms-apps:, etc. -> hand to iOS
        if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "blob", "data"].contains(scheme) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return .cancel
        }

        // Tapped links to other sites open in an in-app Safari sheet
        if navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame?.isMainFrame ?? true,
           !isInternal(url) {
            externalLink = ExternalLink(url: url)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        failed = false
        webView.scrollView.refreshControl?.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    private func handle(_ error: Error) {
        webView.scrollView.refreshControl?.endRefreshing()
        if (error as NSError).code == NSURLErrorCancelled { return }
        failed = true
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    // MARK: WKUIDelegate
    /// target="_blank" and window.open -> stay in the same view
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        _ = await present(message: message, confirm: false)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await present(message: message, confirm: true)
    }

    private func present(message: String, confirm: Bool) async -> Bool {
        await withCheckedContinuation { cont in
            let alert = UIAlertController(title: AppConfig.appName, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in cont.resume(returning: true) })
            if confirm {
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in cont.resume(returning: false) })
            }
            guard var top = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).flatMap(\.windows)
                .first(where: \.isKeyWindow)?.rootViewController else {
                cont.resume(returning: false); return
            }
            while let next = top.presentedViewController { top = next }
            top.present(alert, animated: true)
        }
    }

    // MARK: Injected CSS – makes the site feel native
    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func nativeFeelScript(hide selectors: [String]) -> String {
        let hide = selectors.isEmpty ? "" : selectors.joined(separator: ",") + "{display:none!important}"
        let css = """
        \(hide)
        *{-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent}
        html,body{-webkit-user-select:none;user-select:none}
        input,textarea,[contenteditable]{-webkit-user-select:text;user-select:text}
        """
        let literal = (try? String(data: JSONEncoder().encode(css), encoding: .utf8)) ?? "\"\""
        return """
        (function(){
          var s=document.createElement('style');
          s.textContent=\(literal);
          (document.head||document.documentElement).appendChild(s);
        })();
        """
    }
}
