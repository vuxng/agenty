import Foundation

public struct Credits: Sendable, Hashable {
    public var balance: Decimal?
    public var unlimited: Bool

    public init(balance: Decimal?, unlimited: Bool) {
        self.balance = balance
        self.unlimited = unlimited
    }
}

public struct UsageSnapshot: Sendable, Hashable {
    public var provider: ProviderID
    public var plan: String?
    /// Lowercase plan ids ("max") get a capital; names the provider already styled ("SuperGrok Plus") stay as they are.
    public var displayPlan: String? { plan.map { $0 == $0.lowercased() ? $0.capitalized : $0 } }
    public var windows: [UsageWindow]
    public var credits: Credits?
    public var fetchedAt: Date
    /// Account email, or workspace name for OpenCode Go; nil when unavailable.
    public var accountEmail: String?
    /// Organization of the signed-in account; nil for personal accounts or when unknown.
    public var organizationName: String?

    public init(provider: ProviderID, plan: String?, windows: [UsageWindow], credits: Credits?, fetchedAt: Date,
                accountEmail: String? = nil, organizationName: String? = nil) {
        self.provider = provider
        self.plan = plan
        self.windows = windows
        self.credits = credits
        self.fetchedAt = fetchedAt
        self.accountEmail = accountEmail
        self.organizationName = organizationName
    }
}
