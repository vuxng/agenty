import Foundation

/// Maps `GET https://chatgpt.com/backend-api/wham/usage` to a `UsageSnapshot`.
public enum CodexWhamUsageMapper {
    public static func snapshot(from data: Data, fetchedAt: Date) throws(UsageError) -> UsageSnapshot {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object = root else {
            throw .unexpectedFormat("codex usage is not a JSON object")
        }
        guard let limits = root["rate_limit"] ?? root["rateLimits"] else {
            throw .unexpectedFormat("codex usage has no rate_limit")
        }
        if limits == .null { throw .notLoggedIn }
        guard case .object = limits else {
            throw .unexpectedFormat("codex rate_limit is not an object")
        }

        var windows: [UsageWindow] = []
        if let primary = limits["primary_window"] ?? limits["primary"], primary != .null {
            windows.append(try window(from: primary, fallbackMinutes: 300, now: fetchedAt))
        }
        if let secondary = limits["secondary_window"] ?? limits["secondary"], secondary != .null {
            windows.append(try window(from: secondary, fallbackMinutes: 10080, now: fetchedAt))
        }

        var plan: String?
        if case .string(let p)? = root["plan_type"] ?? root["planType"] { plan = p }
        var email: String?
        if case .string(let e)? = root["email"], !e.isEmpty { email = e }

        return UsageSnapshot(
            provider: .codex, plan: plan, windows: windows,
            credits: credits(from: root["credits"] ?? limits["credits"]),
            fetchedAt: fetchedAt, accountEmail: email
        )
    }

    private static func window(from raw: JSONValue, fallbackMinutes: Int, now: Date) throws(UsageError) -> UsageWindow {
        guard case .object = raw else {
            throw .unexpectedFormat("codex window is not an object")
        }
        let used: Double
        if case .number(let n)? = raw["used_percent"] ?? raw["usedPercent"] {
            used = n
        } else {
            throw .unexpectedFormat("codex window has no used_percent")
        }
        let seconds = (raw["limit_window_seconds"] ?? raw["limitWindowSeconds"])?.intValue
        let minutes = seconds.map { $0 / 60 } ?? fallbackMinutes
        let kind: WindowKind = switch minutes {
        case 300: .session5h
        case 10080: .weekly
        default: .other(minutes: minutes)
        }
        let resetsAt: Date?
        if let epoch = (raw["reset_at"] ?? raw["resetsAt"])?.intValue {
            resetsAt = Date(timeIntervalSince1970: TimeInterval(epoch))
        } else if let after = (raw["reset_after_seconds"] ?? raw["resetAfterSeconds"])?.intValue {
            resetsAt = now.addingTimeInterval(TimeInterval(after))
        } else {
            resetsAt = nil
        }
        return UsageWindow(kind: kind, usedPercent: used, resetsAt: resetsAt)
    }

    private static func credits(from raw: JSONValue?) -> Credits? {
        guard let raw, case .object = raw else { return nil }
        let has = raw["has_credits"] ?? raw["hasCredits"]
        guard case .bool(true)? = has else { return nil }
        var balance: Decimal?
        if case .string(let s)? = raw["balance"] { balance = Decimal(string: s) }
        if case .number(let n)? = raw["balance"] { balance = Decimal(n) }
        var unlimited = false
        if case .bool(let u)? = raw["unlimited"] { unlimited = u }
        return Credits(balance: balance, unlimited: unlimited)
    }
}
