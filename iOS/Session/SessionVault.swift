import Foundation
import Security
import WebKit

/// Persists provider session cookies in the Keychain and restores them into WebKit.
enum SessionVault {
    private static let service = "io.github.vuxng.Agenty.ios.session"

    static func saveCookies(for provider: ProviderIDKey, cookies: [HTTPCookie]) {
        let payload = cookies.compactMap { cookie -> [String: Any]? in
            var item: [String: Any] = [
                "name": cookie.name,
                "value": cookie.value,
                "domain": cookie.domain,
                "path": cookie.path,
                "secure": cookie.isSecure,
            ]
            if let expires = cookie.expiresDate { item["expires"] = expires.timeIntervalSince1970 }
            return item
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func loadCookies(for provider: ProviderIDKey) -> [HTTPCookie] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return raw.compactMap { dict in
            guard let name = dict["name"] as? String,
                  let value = dict["value"] as? String,
                  let domain = dict["domain"] as? String,
                  let path = dict["path"] as? String else { return nil }
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: name, .value: value, .domain: domain, .path: path,
            ]
            if dict["secure"] as? Bool == true { props[.secure] = "TRUE" }
            if let expires = dict["expires"] as? TimeInterval {
                props[.expires] = Date(timeIntervalSince1970: expires)
            }
            return HTTPCookie(properties: props)
        }
    }

    static func clear(_ provider: ProviderIDKey) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
        ]
        SecItemDelete(query as CFDictionary)
    }

    @MainActor
    static func restoreIntoWebKit() async {
        let store = WKWebsiteDataStore.default().httpCookieStore
        for provider in ProviderIDKey.allCases {
            for cookie in loadCookies(for: provider) {
                await store.setCookie(cookie)
            }
        }
    }

    @MainActor
    static func persistFromWebKit(for provider: ProviderIDKey) async {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let matching = cookies.filter { cookie in
            provider.cookieDomains.contains { domain in
                cookie.domain == domain || cookie.domain.hasSuffix(domain) || domain.hasSuffix(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")))
            }
        }
        if matching.isEmpty {
            clear(provider)
        } else {
            saveCookies(for: provider, cookies: matching)
        }
    }
}

enum ProviderIDKey: String, CaseIterable {
    case claude, codex, grok, opencode

    var cookieDomains: [String] {
        switch self {
        case .claude: [".claude.ai", "claude.ai"]
        case .codex: [".chatgpt.com", "chatgpt.com", ".openai.com"]
        case .grok: [".grok.com", "grok.com", ".x.ai", "x.ai"]
        case .opencode: [".opencode.ai", "opencode.ai"]
        }
    }

    var loginURL: URL {
        switch self {
        case .claude: URL(string: "https://claude.ai/login")!
        case .codex: URL(string: "https://chatgpt.com/auth/login")!
        case .grok: URL(string: "https://grok.com/")!
        case .opencode: URL(string: "https://opencode.ai/auth")!
        }
    }

    var originURL: URL {
        switch self {
        case .claude: URL(string: "https://claude.ai/")!
        case .codex: URL(string: "https://chatgpt.com/")!
        case .grok: URL(string: "https://grok.com/")!
        case .opencode: URL(string: "https://opencode.ai/")!
        }
    }

    var displayDomain: String {
        switch self {
        case .claude: "claude.ai"
        case .codex: "chatgpt.com"
        case .grok: "grok.com"
        case .opencode: "opencode.ai"
        }
    }
}
