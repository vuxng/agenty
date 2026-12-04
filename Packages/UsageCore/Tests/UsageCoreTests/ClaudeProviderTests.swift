import Foundation
import Testing
@testable import UsageCore

@Suite struct ClaudeProviderTests {
    let now = Date(timeIntervalSince1970: 1_793_786_400)
    var fresh: ClaudeCredential { ClaudeCredential(accessToken: "fresh", expiresAt: now + 3600, subscriptionType: "max") }
    var stale: ClaudeCredential { ClaudeCredential(accessToken: "stale", expiresAt: now - 86_400, subscriptionType: "max") }

    func provider(_ sources: [any CredentialSource], _ http: FakeHTTPClient) -> ClaudeProvider {
        let now = now
        return ClaudeProvider(sources: sources, http: http, now: { now })
    }

    func okHTTP() throws -> FakeHTTPClient {
        FakeHTTPClient(status: 200, body: try fixture("claude-oauth-usage"))
    }

    func expect(_ expected: UsageError, _ http: FakeHTTPClient) async {
        let p = provider([StaticCredentialSource(fresh)], http)
        do {
            _ = try await p.fetch()
            Issue.record("expected \(expected)")
        } catch {
            #expect(error == expected)
        }
    }

    @Test func usesFreshestCredential() async throws {
        let http = try okHTTP()
        _ = try await provider([StaticCredentialSource(stale), StaticCredentialSource(fresh)], http).fetch()
        #expect(http.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer fresh")
    }

    private func keychainSource(_ json: String?, account: String? = nil, gate: KeychainAccessGate) -> KeychainCredentialSource {
        let runner = FakeProcessRunner(channel: ScriptedChannel(lines: json.map { [$0] } ?? []))
        if json == nil { runner.exitCode = 44 }
        return KeychainCredentialSource(account: account, gate: gate, runner: runner)
    }

    private let endedLogin = #"{"claudeAiOauth":{"accessToken":"","expiresAt":0,"loginEnded":"time_limit"}}"#
    private let liveLogin = #"{"claudeAiOauth":{"accessToken":"placeholder","expiresAt":1793790000000,"subscriptionType":"pro"}}"#

    @Test(arguments: [false, true], [false, true])
    func usesLiveKeychainLoginInEitherOrder(staleFirst: Bool, withExpiry: Bool) async throws {
        let gate = KeychainAccessGate()
        let stale = keychainSource(endedLogin, gate: gate)
        let live = keychainSource(withExpiry ? liveLogin :
            #"{"claudeAiOauth":{"accessToken":"placeholder","subscriptionType":"pro"}}"#, account: "someone", gate: gate)
        let http = try okHTTP()
        let snapshot = try await provider(staleFirst ? [stale, live] : [live, stale], http).fetch()
        #expect(snapshot.plan == "pro")
        #expect(http.requests(path: Self.usagePath).count == 1)
    }

    @Test func endedKeychainLoginAloneIsExpired() async {
        let gate = KeychainAccessGate()
        let missing = keychainSource(nil, account: "someone", gate: gate)
        let stale = keychainSource(endedLogin, gate: gate)
        let http = FakeHTTPClient(status: 200)
        let p = provider([missing, stale], http)
        await #expect(throws: UsageError.tokenExpired) { try await p.fetch() }
        #expect(http.requests.isEmpty)
    }

    @Test func liveKeychainLoginAloneWorks() async throws {
        let live = keychainSource(liveLogin, account: "someone", gate: KeychainAccessGate())
        let snapshot = try await provider([live], try okHTTP()).fetch()
        #expect(snapshot.plan == "pro")
    }

    @Test func deniedAccountLookupSkipsServiceOnlyLookup() async {
        let gate = KeychainAccessGate()
        let accountRunner = FakeProcessRunner(channel: ScriptedChannel(lines: []))
        accountRunner.exitCode = 128
        let serviceRunner = FakeProcessRunner(channel: ScriptedChannel(lines: [liveLogin]))
        let p = provider([
            KeychainCredentialSource(account: "someone", gate: gate, runner: accountRunner),
            KeychainCredentialSource(gate: gate, runner: serviceRunner),
        ], FakeHTTPClient(status: 200))

        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
        #expect(accountRunner.runCount == 1)
        #expect(serviceRunner.runCount == 0)
    }

    @Test func sendsRequiredHeaders() async throws {
        let http = try okHTTP()
        _ = try await provider([StaticCredentialSource(fresh)], http).fetch()
        let r = http.requests[0]
        #expect(r.url?.absoluteString == "https://api.anthropic.com/api/oauth/usage")
        #expect(r.httpMethod == "GET")
        #expect(r.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
        #expect(r.timeoutInterval == 15)
        #expect(r.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
    }

    @Test func mapsFixtureToSnapshot() async throws {
        let s = try await provider([StaticCredentialSource(fresh)], try okHTTP()).fetch()
        #expect(s.provider == .claude)
        #expect(s.plan == "max")
        #expect(s.windows.count == 2)
        #expect(s.fetchedAt == now)
        #expect(s.credits == nil)
    }

    @Test func max20xTierReportsUltraPlan() async throws {
        let ultra = ClaudeCredential(accessToken: "fresh", expiresAt: now + 3600, subscriptionType: "max",
                                     rateLimitTier: "default_claude_max_20x")
        let s = try await provider([StaticCredentialSource(ultra)], try okHTTP()).fetch()
        #expect(s.plan == "ultra")
    }

    @Test func noCredentialsIsNotLoggedIn() async {
        let http = FakeHTTPClient(status: 200)
        let p = provider([StaticCredentialSource(nil)], http)
        await #expect(throws: UsageError.notLoggedIn) { try await p.fetch() }
        #expect(http.requests.isEmpty)
    }

    @Test func expiredTokenSkipsNetwork() async {
        let http = FakeHTTPClient(status: 200)
        let p = provider([StaticCredentialSource(stale)], http)
        await #expect(throws: UsageError.tokenExpired) { try await p.fetch() }
        #expect(http.requests.isEmpty)
    }

    @Test func nilExpiryIsSentAndNotTreatedAsExpired() async throws {
        let http = try okHTTP()
        let c = ClaudeCredential(accessToken: "noexp", expiresAt: nil, subscriptionType: nil)
        _ = try await provider([StaticCredentialSource(c)], http).fetch()
        #expect(http.requests(path: Self.usagePath).count == 1)
    }

    // MARK: - Account (profile)

    static let usagePath = "/api/oauth/usage"
    static let profilePath = "/api/oauth/profile"

    func routedHTTP(profileBody: Data? = nil, profileStatus: Int = 200,
                    usageFixture: String = "claude-oauth-usage") throws -> FakeHTTPClient {
        FakeHTTPClient(routes: [
            Self.usagePath: (200, try fixture(usageFixture)),
            Self.profilePath: (profileStatus, try profileBody ?? fixture("claude-oauth-profile")),
        ])
    }

    @Test func readsAccountEmailFromProfile() async throws {
        let http = try routedHTTP()
        let s = try await provider([StaticCredentialSource(fresh)], http).fetch()
        #expect(s.accountEmail == "user@example.com")
        #expect(s.organizationName == nil)
        let profile = try #require(http.requests(path: Self.profilePath).first)
        #expect(profile.url?.absoluteString == "https://api.anthropic.com/api/oauth/profile")
        #expect(profile.value(forHTTPHeaderField: "Authorization") == "Bearer fresh")
    }

    @Test func teamUsageHasOnlyTheWeeklyWindow() async throws {
        let http = try routedHTTP(profileBody: fixture("claude-oauth-profile-team"),
                                  usageFixture: "claude-oauth-usage-team")
        let s = try await provider([StaticCredentialSource(fresh)], http).fetch()
        #expect(s.organizationName == "Example Team")
        #expect(s.windows == [UsageWindow(kind: .weekly, usedPercent: 42,
                                          resetsAt: Date(timeIntervalSince1970: 1_793_822_400))])
    }

    @Test(arguments: [
        (#"{"organization_type":"claude_enterprise","name":"Example Enterprise"}"#, "Example Enterprise"),
        (#"{"organization_type":"claude_future","name":"Example Org"}"#, nil),
        (#"{"organization_type":"claude_free","name":"Example Org"}"#, nil),
        (#"{"organization_type":"claude_pro","name":"Example Org"}"#, nil),
        (#"{"name":"Example Org"}"#, nil),
        (#"{"organization_type":"claude_team","name":""}"#, nil),
        (#"{"organization_type":"claude_team"}"#, nil),
    ])
    func onlyKeepsNonEmptyNamesForSupportedOrganizations(organization: String, expected: String?) async throws {
        let body = Data(#"{"organization":\#(organization)}"#.utf8)
        let s = try await provider([StaticCredentialSource(fresh)], routedHTTP(profileBody: body)).fetch()
        #expect(s.organizationName == expected)
    }

    @Test func profileIsFetchedOncePerToken() async throws {
        let http = try routedHTTP(profileBody: fixture("claude-oauth-profile-team"))
        let p = provider([StaticCredentialSource(fresh)], http)
        _ = try await p.fetch()
        let second = try await p.fetch()
        #expect(second.accountEmail == "member@example.com")
        #expect(second.organizationName == "Example Team")
        #expect(http.requests(path: Self.usagePath).count == 2)
        #expect(http.requests(path: Self.profilePath).count == 1)
    }

    @Test func newTokenRefetchesProfile() async throws {
        let http = try routedHTTP()
        let source = MutableCredentialSource(fresh)
        let p = provider([source], http)
        _ = try await p.fetch()
        source.set(ClaudeCredential(accessToken: "rotated", expiresAt: now + 7200, subscriptionType: "max"))
        _ = try await p.fetch()
        let profiles = http.requests(path: Self.profilePath)
        #expect(profiles.map { $0.value(forHTTPHeaderField: "Authorization") } == ["Bearer fresh", "Bearer rotated"])
    }

    @Test func failedProfileKeepsUsageAndRetriesNextFetch() async throws {
        let http = try routedHTTP(profileBody: fixture("claude-oauth-profile-team"), profileStatus: 500)
        let p = provider([StaticCredentialSource(fresh)], http)
        let s = try await p.fetch()
        #expect(s.accountEmail == nil)
        #expect(s.organizationName == nil)
        #expect(s.windows.count == 2)
        _ = try await p.fetch()
        #expect(http.requests(path: Self.profilePath).count == 2)
    }

    @Test func failedUsageSkipsProfile() async {
        let http = FakeHTTPClient(status: 401)
        await #expect(throws: UsageError.tokenExpired) {
            try await provider([StaticCredentialSource(fresh)], http).fetch()
        }
        #expect(http.requests(path: Self.profilePath).isEmpty)
    }

    @Test func tieKeepsEarlierSource() async throws {
        let http = try okHTTP()
        let a = ClaudeCredential(accessToken: "first", expiresAt: now + 60, subscriptionType: nil)
        let b = ClaudeCredential(accessToken: "second", expiresAt: now + 60, subscriptionType: nil)
        _ = try await provider([StaticCredentialSource(a), StaticCredentialSource(b)], http).fetch()
        #expect(http.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer first")
    }

    @Test(arguments: [401, 403]) func authFailureIsTokenExpired(status: Int) async {
        await expect(.tokenExpired, FakeHTTPClient(status: status))
    }

    @Test func http429UsesRetryAfter() async {
        await expect(.rateLimited(retryAfter: .seconds(120)), FakeHTTPClient(status: 429, headers: ["Retry-After": "120"]))
        await expect(.rateLimited(retryAfter: nil), FakeHTTPClient(status: 429))
        await expect(.rateLimited(retryAfter: nil), FakeHTTPClient(status: 429, headers: ["Retry-After": "Wed, 21 Oct 2026 07:28:00 GMT"]))
        await expect(.rateLimited(retryAfter: nil), FakeHTTPClient(status: 429, headers: ["Retry-After": "-5"]))
    }

    @Test func http503IsNetwork() async {
        await expect(.network(retryAfter: nil), FakeHTTPClient(status: 503))
    }

    @Test func transportErrorIsNetwork() async {
        await expect(.network(retryAfter: nil), FakeHTTPClient(error: URLError(.notConnectedToInternet)))
    }

    @Test func unexpectedStatusIsUnexpectedFormat() async {
        await expect(.unexpectedFormat("HTTP 404"), FakeHTTPClient(status: 404))
    }

    @Test func badBodyPropagatesUnexpectedFormat() async {
        let p = provider([StaticCredentialSource(fresh)], FakeHTTPClient(status: 200, body: Data("nope".utf8)))
        do {
            _ = try await p.fetch()
            Issue.record("expected throw")
        } catch {
            guard case .unexpectedFormat = error else { Issue.record("wrong error \(error)"); return }
        }
    }

    @Test func deniedKeychainFallsBackToFile() async throws {
        let http = try okHTTP()
        let p = provider([ThrowingCredentialSource(.accessDenied(-128)), StaticCredentialSource(fresh)], http)
        _ = try await p.fetch()
        #expect(http.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer fresh")
    }

    @Test func deniedKeychainWithStaleFileIsKeychainDenied() async {
        let http = FakeHTTPClient(status: 200)
        let p = provider([ThrowingCredentialSource(.accessDenied(-128)), StaticCredentialSource(stale)], http)
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
        #expect(http.requests.isEmpty)
    }

    @Test func deniedKeychainWithNoFileIsKeychainDenied() async {
        let p = provider([ThrowingCredentialSource(.accessDenied(-25293)), StaticCredentialSource(nil)], FakeHTTPClient(status: 200))
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
    }

    @Test func nonDenialAccessErrorIsStillNotLoggedIn() async {
        let p = provider([ThrowingCredentialSource(.accessDenied(-25300))], FakeHTTPClient(status: 200))
        await #expect(throws: UsageError.notLoggedIn) { try await p.fetch() }
    }

    @Test func deniedKeychainSkipsKeychainForSession() async {
        let gate = KeychainAccessGate()
        let source = GatedCountingSource(gate: gate)
        let p = provider([source, StaticCredentialSource(stale)], FakeHTTPClient(status: 200))
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
        #expect(source.keychainCalls == 1)
        #expect(gate.isDenied)
        gate.reset()
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
        #expect(source.keychainCalls == 2)
    }

    @Test func unavailableKeychainWithNoFileIsNetwork() async {
        let p = provider([ThrowingCredentialSource(.unavailable), StaticCredentialSource(nil)], FakeHTTPClient(status: 200))
        await #expect(throws: UsageError.network(retryAfter: nil)) { try await p.fetch() }
    }

    @Test func unavailableKeychainWithStaleFileIsNetwork() async {
        let http = FakeHTTPClient(status: 200)
        let p = provider([ThrowingCredentialSource(.unavailable), StaticCredentialSource(stale)], http)
        await #expect(throws: UsageError.network(retryAfter: nil)) { try await p.fetch() }
        #expect(http.requests.isEmpty)
    }

    @Test func unavailableKeychainFallsBackToFreshFile() async throws {
        let http = try okHTTP()
        let p = provider([ThrowingCredentialSource(.unavailable), StaticCredentialSource(fresh)], http)
        _ = try await p.fetch()
        #expect(http.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer fresh")
    }

    @Test func deniedWinsOverUnavailable() async {
        let p = provider([ThrowingCredentialSource(.unavailable), ThrowingCredentialSource(.accessDenied(-128))],
                         FakeHTTPClient(status: 200))
        await #expect(throws: UsageError.keychainDenied) { try await p.fetch() }
    }

    @Test func cancelledCredentialReadIsNetworkNotStaleToken() async {
        let p = provider([HangingCredentialSource(), StaticCredentialSource(stale)], FakeHTTPClient(status: 200))
        let task = Task { try await p.fetch() }
        task.cancel()
        await #expect(throws: UsageError.network(retryAfter: nil)) { try await task.value }
    }

    @Test func gateStatusClassification() {
        #expect(KeychainAccessGate.isDenial(-128))
        #expect(KeychainAccessGate.isDenial(-25293))
        #expect(KeychainAccessGate.isDenial(-25308))
        #expect(!KeychainAccessGate.isDenial(-25300))
        #expect(KeychainAccessGate.remembersDenial(-128))
        #expect(KeychainAccessGate.remembersDenial(-25293))
        #expect(!KeychainAccessGate.remembersDenial(-25308))
        #expect(!KeychainAccessGate.remembersDenial(-25300))
    }

    @Test func allSourcesThrowingIsNotLoggedIn() async {
        let p = provider([ThrowingCredentialSource(.accessDenied(-25300)), ThrowingCredentialSource(.unreadable)], FakeHTTPClient(status: 200))
        await #expect(throws: UsageError.notLoggedIn) { try await p.fetch() }
    }

    func tempDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("claude-provider-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    @Test func fileSourceMissingFileIsNil() async throws {
        let d = try tempDir()
        defer { try? FileManager.default.removeItem(at: d) }
        #expect(try await FileCredentialSource(url: d.appendingPathComponent("nope.json")).load() == nil)
    }

    @Test func fileSourceReadsCredential() async throws {
        let d = try tempDir()
        defer { try? FileManager.default.removeItem(at: d) }
        let url = d.appendingPathComponent("c.json")
        try Data(#"""
        {"claudeAiOauth":{"accessToken":"tok","expiresAt":1793790000000,"subscriptionType":"pro"}}
        """#.utf8).write(to: url)
        let c = try await FileCredentialSource(url: url).load()
        #expect(c == ClaudeCredential(accessToken: "tok", expiresAt: Date(timeIntervalSince1970: 1_793_790_000), subscriptionType: "pro"))
    }

    @Test func fileSourceGarbageIsUnreadable() async throws {
        let d = try tempDir()
        defer { try? FileManager.default.removeItem(at: d) }
        let url = d.appendingPathComponent("c.json")
        try Data("garbage".utf8).write(to: url)
        await #expect(throws: CredentialSourceError.unreadable) { try await FileCredentialSource(url: url).load() }
    }
}
