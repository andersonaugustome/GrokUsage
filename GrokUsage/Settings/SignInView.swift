import AppKit
import SwiftUI
import WebKit

struct SignInView: View {
    var url: URL
    var onClose: (() -> Void)?
    @StateObject private var page = SignInWebPage()
    @State private var status: String?
    @State private var didAutoSave = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sign in")
                        .font(.headline)
                    Text(page.currentHost ?? url.host ?? url.absoluteString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if page.isLoading && !page.sessionLooksReady {
                    ProgressView()
                        .controlSize(.small)
                }
                Button("Reload") { page.reload() }
                Button("Open in Safari") { openInSafari() }
                Button("Done") { close() }
                Button(page.sessionLooksReady ? "Save & Close" : "Save Session") {
                    saveSession(closeAfter: page.sessionLooksReady)
                }
                .buttonStyle(.borderedProminent)
                .disabled(page.cookieCount == 0)
            }
            .padding(16)

            ZStack(alignment: .top) {
                SignInWebView(page: page, url: url)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if page.looksStuckOnDeviceCheck, page.sessionLooksReady {
                    stuckBanner
                        .padding(12)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text(status ?? footerHint)
                .font(.footnote)
                .foregroundStyle(footerColor)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .frame(width: 820, height: 680)
        .onChange(of: page.lastError) { _, error in
            if let error { status = error }
        }
        .onChange(of: page.sessionLooksReady) { _, ready in
            guard ready else { return }
            if page.looksStuckOnDeviceCheck {
                status = "Device check is stuck, but the session is ready. Saving cookies…"
                autoSaveIfNeeded()
            } else {
                status = "Session ready (\(page.cookieCount) cookies). You can save now."
            }
        }
        .onChange(of: page.looksStuckOnDeviceCheck) { _, stuck in
            guard stuck, page.sessionLooksReady else { return }
            status = "Device check is stuck, but the session is ready. Saving cookies…"
            autoSaveIfNeeded()
        }
    }

    private var stuckBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This screen won’t finish inside the app")
                .font(.headline)
            Text("Auth0 device verification hangs in the embedded browser. Your login cookies are already here — save them and continue.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Save & Close") {
                    saveSession(closeAfter: true)
                }
                .buttonStyle(.borderedProminent)
                Button("Leave page") {
                    page.escapeDeviceCheck(fallback: url)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private var footerHint: String {
        if page.looksStuckOnDeviceCheck, page.sessionLooksReady {
            return "Verification won’t complete here. Save the session — \(page.cookieCount) cookies are ready."
        }
        if page.sessionLooksReady {
            return "Session cookies look ready (\(page.cookieCount)). Click Save & Close."
        }
        return "Sign in, then save. Cookies are written to the Keychain on this Mac."
    }

    private var footerColor: Color {
        if page.lastError != nil { return .red }
        if status?.hasPrefix("Saved") == true { return .secondary }
        if page.sessionLooksReady { return .secondary }
        return .secondary
    }

    private func autoSaveIfNeeded() {
        guard !didAutoSave else { return }
        didAutoSave = true
        saveSession(closeAfter: false)
    }

    private func saveSession(closeAfter: Bool) {
        page.collectCookies { cookies in
            guard !cookies.isEmpty else {
                status = "No cookies yet. Finish signing in, then save again."
                return
            }
            let saved = SessionStore.save(cookies: cookies)
            if saved {
                status = "Saved \(cookies.count) cookies to the Keychain."
                if closeAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        close()
                    }
                }
            } else {
                status = "Could not write the session to the Keychain."
            }
        }
    }

    private func openInSafari() {
        NSWorkspace.shared.open(page.webView.url ?? url)
        status = "Opened in Safari. Prefer saving from this window so cookies go to the Keychain."
    }

    private func close() {
        onClose?()
    }
}

@MainActor
final class SignInWindowController: NSObject, NSWindowDelegate {
    static let shared = SignInWindowController()

    private var window: NSWindow?

    func show(url: URL) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        let root = SignInView(url: url) { [weak self] in
            self?.close()
        }
        let host = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: host)
        window.title = "Sign In"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 820, height: 680))
        window.minSize = NSSize(width: 640, height: 480)
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        let hasSettings = NSApp.windows.contains {
            $0 !== notification.object as? NSWindow && $0.isVisible && $0.styleMask.contains(.titled)
        }
        if !hasSettings {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

@MainActor
final class SignInWebPage: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView

    @Published private(set) var isLoading = false
    @Published private(set) var currentHost: String?
    @Published private(set) var cookieCount = 0
    @Published private(set) var authCookieCount = 0
    @Published private(set) var lastError: String?
    @Published private(set) var looksStuckOnDeviceCheck = false
    @Published private(set) var sessionLooksReady = false

    private var pendingURL: URL?
    private var stuckWatch: Task<Void, Never>?
    private var cookiePoll: Task<Void, Never>?
    private var didEscapeDeviceCheck = false

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.customUserAgent = Self.safariUserAgent
        webView.allowsBackForwardNavigationGestures = true
        if #available(macOS 13.3, *) {
            webView.isInspectable = true
        }

        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        startCookiePolling()
    }

    func queueLoad(_ url: URL) {
        pendingURL = url
        lastError = nil
        looksStuckOnDeviceCheck = false
        didEscapeDeviceCheck = false
        flushPendingLoadIfNeeded()
    }

    func flushPendingLoadIfNeeded() {
        guard let pendingURL, webView.window != nil else { return }
        self.pendingURL = nil
        webView.load(URLRequest(url: pendingURL))
    }

    func reload() {
        lastError = nil
        looksStuckOnDeviceCheck = false
        didEscapeDeviceCheck = false
        if webView.url != nil {
            webView.reload()
        } else if let pendingURL {
            queueLoad(pendingURL)
        }
    }

    /// Leave the hung Auth0 device-check page. Cookies already written stay in the data store.
    func escapeDeviceCheck(fallback: URL) {
        guard !didEscapeDeviceCheck else { return }
        didEscapeDeviceCheck = true
        looksStuckOnDeviceCheck = false
        let destination = escapeURL(from: webView.url) ?? homeURL(from: fallback) ?? fallback
        webView.load(URLRequest(url: destination))
    }

    func collectCookies(_ completion: @escaping @MainActor ([HTTPCookie]) -> Void) {
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
            Task { @MainActor in
                completion(cookies)
            }
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        lastError = nil
        currentHost = webView.url?.host
        armStuckWatch()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        currentHost = webView.url?.host
        refreshCookies()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        currentHost = webView.url?.host
        refreshCookies()
        detectDeviceCheckPage()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    // MARK: WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        presentAlert(message: message, confirm: false) { _ in completionHandler() }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        presentAlert(message: message, confirm: true, completionHandler)
    }

    // MARK: Private

    private func presentAlert(message: String, confirm: Bool, _ completion: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = currentHost ?? "Sign in"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        if confirm {
            alert.addButton(withTitle: "Cancel")
        }
        if let window = webView.window ?? NSApp.keyWindow {
            alert.beginSheetModal(for: window) { response in
                completion(response == .alertFirstButtonReturn)
            }
        } else {
            completion(alert.runModal() == .alertFirstButtonReturn)
        }
    }

    private func handleFailure(_ error: Error) {
        isLoading = false
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            return
        }
        lastError = nsError.localizedDescription
        stuckWatch?.cancel()
    }

    private func armStuckWatch() {
        stuckWatch?.cancel()
        looksStuckOnDeviceCheck = false
        stuckWatch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, !Task.isCancelled else { return }
            detectDeviceCheckPage()
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            detectDeviceCheckPage()
            if looksStuckOnDeviceCheck, sessionLooksReady {
                escapeDeviceCheck(fallback: URL(string: "https://grok.com")!)
            }
        }
    }

    private func detectDeviceCheckPage() {
        let script = """
        (function() {
          const text = (document.body && document.body.innerText || '').toLowerCase();
          return text.includes('verificando seu dispositivo')
            || text.includes('verifying your device')
            || text.includes('concluindo o login')
            || text.includes('completing login')
            || text.includes('keep your account safe');
        })();
        """
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            Task { @MainActor in
                let stuck = (result as? Bool) == true
                self?.looksStuckOnDeviceCheck = stuck
                if stuck, self?.sessionLooksReady == true {
                    // Give the banner a moment, then leave the hung Auth0 page.
                    try? await Task.sleep(for: .seconds(1.2))
                    self?.escapeDeviceCheck(fallback: URL(string: "https://grok.com")!)
                }
            }
        }
    }

    private func startCookiePolling() {
        cookiePoll?.cancel()
        cookiePoll = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshCookies()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func refreshCookies() {
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            Task { @MainActor in
                guard let self else { return }
                self.cookieCount = cookies.count
                let auth = cookies.filter(Self.isLikelyAuthCookie)
                self.authCookieCount = auth.count
                // Auth0 often leaves dozens of cookies before the device spinner finishes.
                self.sessionLooksReady = auth.count >= 2 || cookies.count >= 20
            }
        }
    }

    private static func isLikelyAuthCookie(_ cookie: HTTPCookie) -> Bool {
        let name = cookie.name.lowercased()
        let domain = cookie.domain.lowercased()
        if name.contains("auth") || name.contains("session") || name.contains("token")
            || name == "did" || name == "did_compat" || name.contains("sso")
            || name.hasPrefix("a0") || name.contains("csrf") {
            return true
        }
        return domain.contains("auth0")
            || domain.contains("grok")
            || domain.contains("x.ai")
            || domain.contains("grokusercontent")
    }

    private func escapeURL(from current: URL?) -> URL? {
        guard let current, let host = current.host?.lowercased() else { return nil }
        if host.contains("grokusercontent") || host.contains("auth0") {
            return URL(string: "https://grok.com/")
        }
        return homeURL(from: current)
    }

    private func homeURL(from url: URL) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.path = "/"
        components.query = nil
        components.fragment = nil
        return components.url
    }

    private static var safariUserAgent: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let os = "\(v.majorVersion)_\(v.minorVersion)_\(v.patchVersion)"
        return "Mozilla/5.0 (Macintosh; Intel Mac OS X \(os)) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
    }

    deinit {
        stuckWatch?.cancel()
        cookiePoll?.cancel()
    }
}

private struct SignInWebView: NSViewRepresentable {
    @ObservedObject var page: SignInWebPage
    var url: URL

    func makeNSView(context: Context) -> WindowAwareWebHost {
        let host = WindowAwareWebHost(page: page)
        page.queueLoad(url)
        return host
    }

    func updateNSView(_ host: WindowAwareWebHost, context: Context) {
        host.page = page
        page.flushPendingLoadIfNeeded()
    }
}

private final class WindowAwareWebHost: NSView {
    var page: SignInWebPage

    init(page: SignInWebPage) {
        self.page = page
        super.init(frame: .zero)
        let webView = page.webView
        webView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        page.flushPendingLoadIfNeeded()
    }
}
