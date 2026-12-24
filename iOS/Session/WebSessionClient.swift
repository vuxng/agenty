import Foundation
import WebKit
import UsageCore

/// Runs same-origin fetches inside a persistent WKWebView so HttpOnly cookies stay on device.
@MainActor
final class WebSessionClient: NSObject, WKNavigationDelegate {
    static let shared = WebSessionClient()

    private var webViews: [ProviderIDKey: WKWebView] = [:]
    private var loadWaiters: [ObjectIdentifier: CheckedContinuation<Void, Error>] = [:]

    func webView(for provider: ProviderIDKey) -> WKWebView {
        if let existing = webViews[provider] { return existing }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 480), configuration: config)
        view.navigationDelegate = self
        view.isHidden = true
        webViews[provider] = view
        return view
    }

    func ensureLoaded(_ provider: ProviderIDKey) async throws {
        let view = webView(for: provider)
        if view.url?.host == provider.originURL.host, !view.isLoading { return }
        try await load(provider.originURL, in: view)
    }

    func load(_ url: URL, in view: WKWebView) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            loadWaiters[ObjectIdentifier(view)] = continuation
            view.load(URLRequest(url: url))
        }
    }

    func evaluateJSON(_ provider: ProviderIDKey, script: String) async throws -> Data {
        try await ensureLoaded(provider)
        let view = webView(for: provider)
        let result = try await view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .page)
        if let string = result as? String, let data = string.data(using: .utf8) {
            return data
        }
        throw UsageError.unexpectedFormat("session script returned no JSON")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finish(webView, error: nil)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(webView, error: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(webView, error: error)
    }

    private func finish(_ webView: WKWebView, error: Error?) {
        guard let continuation = loadWaiters.removeValue(forKey: ObjectIdentifier(webView)) else { return }
        if let error { continuation.resume(throwing: error) }
        else { continuation.resume() }
    }
}

enum SessionProbe {
    @MainActor
    static func isSignedIn(_ provider: ProviderIDKey) async -> Bool {
        do {
            switch provider {
            case .claude:
                let json = try await object(provider, script: """
                    const r = await fetch("https://claude.ai/api/organizations", {credentials:"include", headers:{Accept:"application/json"}});
                    return JSON.stringify({status: r.status});
                    """)
                return status(json) == 200
            case .codex:
                let json = try await object(provider, script: """
                    const r = await fetch("https://chatgpt.com/api/auth/session", {credentials:"include", headers:{Accept:"application/json"}});
                    const body = await r.json().catch(() => ({}));
                    return JSON.stringify({status: r.status, token: !!body.accessToken});
                    """)
                return json["token"] as? Bool == true
            case .grok:
                let json = try await object(provider, script: """
                    const r = await fetch("https://grok.com/rest/app-chat/conversations?pageSize=1", {credentials:"include", headers:{Accept:"application/json"}});
                    return JSON.stringify({status: r.status});
                    """)
                let code = status(json)
                return code == 200 || code == 400
            case .opencode:
                let json = try await object(provider, script: """
                    const r = await fetch("https://opencode.ai/console/api/orgs", {credentials:"include", headers:{Accept:"application/json"}});
                    return JSON.stringify({status: r.status});
                    """)
                return status(json) == 200
            }
        } catch {
            return false
        }
    }

    @MainActor
    private static func object(_ provider: ProviderIDKey, script: String) async throws -> [String: Any] {
        let data = try await WebSessionClient.shared.evaluateJSON(provider, script: script)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private static func status(_ json: [String: Any]) -> Int {
        json["status"] as? Int ?? 0
    }
}
