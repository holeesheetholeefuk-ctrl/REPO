import SwiftUI
import WebKit
import Network

@MainActor
final class WebModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published var progress: Double = 0
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var failed = false
    @Published var hasLoadedOnce = false
    @Published var playerFullscreen = false
    @Published var currentURL: URL?
    @Published var externalLink: ExternalLink?

    let webView: WKWebView
    private let startURL: URL
    private let allowedHosts: [String]
    private var started = false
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
        config.ignoresViewportScaleLimits = false          // respect max-scale=1 / user-scalable=no
        config.preferences.isElementFullscreenEnabled = true
        config.websiteDataStore = .default()               // persistent logins/cookies
        config.applicationNameForUserAgent = AppConfig.userAgentSuffix

        // 1) Lock the viewport so the page can never be pinch-zoomed (main frame only).
        config.userContentController.addUserScript(
            WKUserScript(source: WebModel.viewportLockScript,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true)
        )
        // 2) Native-feel CSS (no selection, no callouts, hidden scrollbars, ...).
        config.userContentController.addUserScript(
            WKUserScript(source: WebModel.nativeFeelScript(hide: hideSelectors),
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: false)
        )

        // 3) Custom video player UI (talks to the app through the "player" message handler).
        let bridge = ScriptBridge()
        if AppConfig.customPlayer {
            config.userContentController.add(bridge, name: "player")
            config.userContentController.addUserScript(
                WKUserScript(source: PlayerScript.source,
                             injectionTime: .atDocumentEnd,
                             forMainFrameOnly: false)
            )
        }

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        bridge.handler = { [weak self] body in
            Task { @MainActor in self?.handlePlayer(body) }
        }

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true   // swipe from edge to go back
        webView.allowsLinkPreview = false                    // no website-style long-press previews
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.underPageBackgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        lockZoom()
        webView.pageZoom = AppConfig.uiScale                 // site content at 85% size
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
            },
            webView.observe(\.url) { [weak self] wv, _ in
                let v = wv.url
                Task { @MainActor in self?.currentURL = v }
            }
        ]

        // Auto-retry when the connection comes back.
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in if self?.failed == true { self?.reload() } }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    // MARK: Actions
    /// Loads the start page the first time the tab is shown.
    func loadIfNeeded() {
        guard !started else { return }
        started = true
        webView.load(URLRequest(url: startURL))
    }

    func search(_ query: String) {
        guard let url = AppConfig.searchURL(for: query) else { return }
        started = true
        failed = false
        webView.load(URLRequest(url: url))
    }

    func goBack() { webView.goBack() }

    func reload() {
        failed = false
        started = true
        if let url = webView.url { webView.load(URLRequest(url: url)) }
        else { webView.load(URLRequest(url: startURL)) }
    }

    // MARK: Custom player
    private func handlePlayer(_ body: [String: Any]) {
        guard (body["type"] as? String) == "fullscreen" else { return }
        setPlayerFullscreen(body["on"] as? Bool ?? false, landscape: body["landscape"] as? Bool ?? true)
    }

    /// Player takes the whole screen: hide tab bar / status bar, rotate, lock scrolling and edge swipes.
    func setPlayerFullscreen(_ on: Bool, landscape: Bool = true) {
        playerFullscreen = on
        let sv = webView.scrollView
        sv.contentInsetAdjustmentBehavior = on ? .never : .automatic
        sv.isScrollEnabled = !on
        webView.allowsBackForwardNavigationGestures = !on
        let scene = webView.window?.windowScene
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let mask: UIInterfaceOrientationMask = (on && landscape) ? .landscape : .allButUpsideDown
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }

    /// Disables every kind of pinch / double-tap zoom on the native side.
    private func lockZoom() {
        let sv = webView.scrollView
        sv.minimumZoomScale = 1
        sv.maximumZoomScale = 1
        sv.bouncesZoom = false
        sv.pinchGestureRecognizer?.isEnabled = false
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

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if playerFullscreen { setPlayerFullscreen(false) }
        lockZoom()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        failed = false
        hasLoadedOnce = true
        lockZoom()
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
        hasLoadedOnce = true
        failed = true
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if playerFullscreen { setPlayerFullscreen(false) }
        webView.reload()
    }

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

    // MARK: Injected scripts
    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Forces a fixed, non-zoomable viewport and keeps it that way even if the site rewrites it.
    private static let viewportLockScript = """
    (function(){
      var content='width=device-width, initial-scale=1, minimum-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
      var queued=false;
      function apply(){
        queued=false;
        var m=document.querySelector('meta[name=viewport]');
        if(!m){
          m=document.createElement('meta');
          m.name='viewport';
          (document.head||document.documentElement).appendChild(m);
        }
        if(m.getAttribute('content')!==content){ m.setAttribute('content',content); }
      }
      function schedule(){ if(!queued){ queued=true; requestAnimationFrame(apply); } }
      apply();
      new MutationObserver(schedule).observe(document.documentElement,{childList:true,subtree:true,attributes:true,attributeFilter:['content']});
      ['gesturestart','gesturechange','gestureend'].forEach(function(t){
        document.addEventListener(t,function(e){e.preventDefault();},{passive:false});
      });
    })();
    """

    private static func nativeFeelScript(hide selectors: [String]) -> String {
        let hide = selectors.isEmpty ? "" : selectors.joined(separator: ",") + "{display:none!important}"
        let css = """
        \(hide)
        *{-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent;touch-action:manipulation}
        html{-webkit-text-size-adjust:100%}
        html,body{-webkit-user-select:none;user-select:none}
        input,textarea,[contenteditable]{-webkit-user-select:text;user-select:text}
        img,a{-webkit-user-drag:none}
        ::-webkit-scrollbar{display:none}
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
