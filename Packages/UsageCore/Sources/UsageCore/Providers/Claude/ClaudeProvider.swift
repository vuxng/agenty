#if os(macOS)
import Foundation
import os
import Synchronization

public struct ClaudeProvider: UsageProvider {
    public let id: ProviderID = .claude

    private static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private static let profileEndpoint = URL(string: "https://api.anthropic.com/api/oauth/profile")!
    private static let log = Logger(subsystem: "io.github.vuxng.Agenty", category: "claude")

    private let sources: [any CredentialSource]
    private let http: any HTTPClient
    private let now: @Sendable () -> Date
    private let profileCache = ProfileCache()

    public init(
        sources: [any CredentialSource],
        http: any HTTPClient,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.sources = sources
        self.http = http
        self.now = now
    }

    public func fetch() async throws(UsageError) -> UsageSnapshot {
        let (best, sourceFailure) = await bestCredential()
        // A cancelled Keychain read looks like a missing credential; report it as transient instead.
        if Task.isCancelled { throw .network(retryAfter: nil) }
        guard let credential = best else { throw sourceFailure ?? .notLoggedIn }
        if credential.isStale || (credential.expiresAt.map { $0 <= now() } ?? false) {
            throw sourceFailure ?? .tokenExpired
        }

        let started = ContinuousClock.now
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await http.data(for: Self.request(Self.endpoint, token: credential.accessToken))
        } catch {
            Self.log.error("claude request failed after \(started.duration(to: .now), privacy: .public)")
            throw .network(retryAfter: nil)
        }
        let status = response.statusCode
        Self.log.info("claude status \(status, privacy: .public) in \(started.duration(to: .now), privacy: .public)")

        switch status {
        case 200:
            let windows = try ClaudeUsageParser.windows(from: data)
            let fetchedAt = now()
            let profile = await accountProfile(token: credential.accessToken)
            return UsageSnapshot(
                provider: .claude,
                plan: credential.plan,
                windows: windows,
                credits: nil,
                fetchedAt: fetchedAt,
                accountEmail: profile?.email,
                organizationName: profile?.organizationName
            )
        case 401, 403:
            throw .tokenExpired
        case 429:
            let header = response.value(forHTTPHeaderField: "Retry-After") ?? "none"
            Self.log.notice("claude rate limited, Retry-After: \(header, privacy: .public)")
            throw .rateLimited(retryAfter: Self.retryAfter(response))
        case 500...599:
            throw .network(retryAfter: nil)
        default:
            throw .unexpectedFormat("HTTP \(status)")
        }
    }

    /// Fetched once per access token. A failed lookup is retried on the next fetch and never fails the snapshot.
    private func accountProfile(token: String) async -> ProfileCache.Entry? {
        if let cached = profileCache.lookup(token) { return cached }
        guard let (data, response) = try? await http.data(for: Self.request(Self.profileEndpoint, token: token)) else {
            Self.log.notice("claude profile request failed")
            return nil
        }
        guard response.statusCode == 200 else {
            Self.log.notice("claude profile status \(response.statusCode, privacy: .public)")
            return nil
        }
        let profile = Self.profile(from: data, token: token)
        profileCache.store(profile)
        return profile
    }

    private static func profile(from data: Data, token: String) -> ProfileCache.Entry {
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let email = nonEmptyString((root?["account"] as? [String: Any])?["email"])
        let organization = root?["organization"] as? [String: Any]
        let organizationName: String? = switch organization?["organization_type"] as? String {
        case "claude_team", "claude_enterprise": nonEmptyString(organization?["name"])
        default: nil
        }
        return ProfileCache.Entry(token: token, email: email, organizationName: organizationName)
    }

    private static func nonEmptyString(_ value: Any?) -> String? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        return string
    }

    private static func request(_ url: URL, token: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Stale logins sort last. Otherwise largest `expiresAt` wins, `nil` sorts lowest, ties keep the earlier source.
    /// Also returns the error to report when no source yields a usable credential: a Keychain
    /// refusal wins, then a read that never finished, else `nil` (not logged in, or expired).
    private func bestCredential() async -> (credential: ClaudeCredential?, failure: UsageError?) {
        var best: ClaudeCredential?
        var keychainDenied = false
        var unavailable = false
        for source in sources {
            let loaded: ClaudeCredential?
            do {
                loaded = try await source.load()
            } catch let error as CredentialSourceError {
                switch error {
                case let .accessDenied(status):
                    if KeychainAccessGate.isDenial(status) { keychainDenied = true }
                    Self.log.error("claude credential source denied, OSStatus \(status, privacy: .public)")
                case .unreadable: Self.log.error("claude credential source unreadable")
                case .unavailable:
                    unavailable = true
                    Self.log.error("claude credential source unavailable")
                }
                continue
            } catch {
                Self.log.error("claude credential source failed")
                continue
            }
            guard let candidate = loaded else { continue }
            guard let current = best else { best = candidate; continue }
            if candidate.isStale != current.isStale {
                if !candidate.isStale { best = candidate }
            } else if (candidate.expiresAt ?? .distantPast) > (current.expiresAt ?? .distantPast) {
                best = candidate
            }
        }
        let failure: UsageError? = keychainDenied ? .keychainDenied : unavailable ? .network(retryAfter: nil) : nil
        return (best, failure)
    }

    /// Only a non-negative integer number of seconds is honoured; HTTP-dates are ignored.
    private static func retryAfter(_ response: HTTPURLResponse) -> Duration? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespaces),
              !raw.isEmpty, raw.allSatisfy({ $0.isASCII && $0.isNumber }),
              let seconds = Int(raw) else { return nil }
        return .seconds(seconds)
    }
}

/// The profile for the last access token seen, so `/api/oauth/profile` is hit once per token.
private final class ProfileCache: Sendable {
    struct Entry {
        let token: String
        let email: String?
        let organizationName: String?
    }

    private let entry = Mutex<Entry?>(nil)

    func lookup(_ token: String) -> Entry? { entry.withLock { $0?.token == token ? $0 : nil } }
    func store(_ new: Entry) { entry.withLock { $0 = new } }
}
#endif
