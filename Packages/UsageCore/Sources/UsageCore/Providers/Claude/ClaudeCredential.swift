import Foundation

/// Loads a Claude credential. macOS reads Claude Code; iOS supplies a web-session token.
public protocol CredentialSource: Sendable {
    func load() async throws -> ClaudeCredential?
}

/// The OAuth access token Claude Code stores. The refresh token is deliberately never decoded.
public struct ClaudeCredential: Sendable, Equatable {
    public var accessToken: String
    public var expiresAt: Date?
    public var subscriptionType: String?
    public var rateLimitTier: String?

    private var loginEnded = false
    var isStale: Bool { accessToken.isEmpty || loginEnded }

    public init(accessToken: String, expiresAt: Date?, subscriptionType: String?, rateLimitTier: String? = nil) {
        self.accessToken = accessToken
        self.expiresAt = expiresAt
        self.subscriptionType = subscriptionType
        self.rateLimitTier = rateLimitTier
    }

    /// The plan name to show. Anthropic renamed Max 20x to Ultra, but the credential still reports
    /// subscriptionType "max", so the rate-limit tier tells the two Max-era plans apart.
    public var plan: String? {
        rateLimitTier == "default_claude_max_20x" ? "ultra" : subscriptionType
    }

    public static func decode(_ data: Data) throws -> ClaudeCredential {
        struct Root: Decodable { let claudeAiOauth: OAuth? }
        struct OAuth: Decodable {
            enum CodingKeys: String, CodingKey {
                case accessToken, expiresAt, subscriptionType, rateLimitTier, loginEnded
            }

            let accessToken: String?
            let expiresAt: Double?   // epoch milliseconds
            let subscriptionType: String?
            let rateLimitTier: String?
            let loginEnded: Bool

            init(from decoder: any Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                accessToken = try values.decodeIfPresent(String.self, forKey: .accessToken)
                expiresAt = try values.decodeIfPresent(Double.self, forKey: .expiresAt)
                subscriptionType = try values.decodeIfPresent(String.self, forKey: .subscriptionType)
                rateLimitTier = try values.decodeIfPresent(String.self, forKey: .rateLimitTier)
                loginEnded = try values.contains(.loginEnded) && !values.decodeNil(forKey: .loginEnded)
            }
        }
        let root = try JSONDecoder().decode(Root.self, from: data)
        guard let oauth = root.claudeAiOauth, oauth.accessToken != nil || oauth.loginEnded else {
            throw UsageError.unexpectedFormat("no claudeAiOauth")
        }
        var credential = ClaudeCredential(
            accessToken: oauth.accessToken ?? "",
            expiresAt: oauth.expiresAt.map { Date(timeIntervalSince1970: $0 / 1000) },
            subscriptionType: oauth.subscriptionType,
            rateLimitTier: oauth.rateLimitTier
        )
        credential.loginEnded = oauth.loginEnded
        if credential.isStale { credential.expiresAt = Date(timeIntervalSince1970: 0) }
        return credential
    }
}
