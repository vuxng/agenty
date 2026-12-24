import Foundation

/// Maps the OpenCode Console `GET /console/api/go/status` document used by a browser session.
public enum OpenCodeGoStatusMapper {
    public static func snapshot(from data: Data, fetchedAt: Date, workspaceName: String? = nil) throws(UsageError) -> UsageSnapshot {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              case .object = root else {
            throw .unexpectedFormat("OpenCode Go status is not a JSON object")
        }
        guard let access = root["access"], access != .null else { throw .noPlan }
        guard case .object = access, let meters = access["meters"], case .object = meters else {
            throw .unexpectedFormat("OpenCode Go status has no meters")
        }

        let periodEnd = date(access["endsAt"])
        var windows: [UsageWindow] = []
        if let window = try meter(meters["fiveHour"], kind: .session5h, fallbackReset: nil) {
            windows.append(window)
        }
        if let window = try meter(meters["week"], kind: .weekly, fallbackReset: nil) {
            windows.append(window)
        }
        if let window = try meter(meters["month"], kind: .monthly, fallbackReset: periodEnd) {
            windows.append(window)
        }
        guard !windows.isEmpty else { throw .unexpectedFormat("OpenCode Go status has no usable meters") }

        let name: String?
        if let workspaceName, !workspaceName.isEmpty {
            name = workspaceName
        } else if case .string(let n)? = root["workspace"]?["name"], !n.isEmpty {
            name = n
        } else {
            name = nil
        }
        return UsageSnapshot(provider: .opencode, plan: "Go", windows: windows, credits: nil,
                             fetchedAt: fetchedAt, accountEmail: name)
    }

    /// Maps `GET /zen/go/v1/usage` or `/inference/go/v1/usage`.
    public static func snapshotFromUsageAPI(from data: Data, fetchedAt: Date) throws(UsageError) -> UsageSnapshot {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            throw .unexpectedFormat("OpenCode Go usage is not JSON")
        }
        let usage = root["usage"] ?? root
        guard case .object = usage else {
            throw .unexpectedFormat("OpenCode Go usage has no meters")
        }
        let windows = [
            try usageWindow(usage["rolling"], kind: .session5h),
            try usageWindow(usage["weekly"], kind: .weekly),
            try usageWindow(usage["monthly"], kind: .monthly),
        ].compactMap { $0 }
        guard !windows.isEmpty else { throw .noPlan }
        return UsageSnapshot(provider: .opencode, plan: "Go", windows: windows, credits: nil, fetchedAt: fetchedAt)
    }

    private static func meter(_ raw: JSONValue?, kind: WindowKind, fallbackReset: Date?) throws(UsageError) -> UsageWindow? {
        guard let raw, raw != .null else { return nil }
        guard case .object = raw else {
            throw .unexpectedFormat("OpenCode Go meter is not an object")
        }
        guard let used = microCents(raw["usedMicroCents"]), let limit = microCents(raw["limitMicroCents"]) else {
            throw .unexpectedFormat("OpenCode Go meter has no amounts")
        }
        let percent = limit > 0 ? min(100, max(0, (used / limit) * 100)) : 0
        let limited = percent >= 100
        return UsageWindow(kind: kind, usedPercent: percent, resetsAt: date(raw["resetsAt"]) ?? fallbackReset, limited: limited)
    }

    private static func usageWindow(_ raw: JSONValue?, kind: WindowKind) throws(UsageError) -> UsageWindow? {
        guard let raw, raw != .null else { return nil }
        guard case .number(let percent)? = raw["percent"] else {
            throw .unexpectedFormat("OpenCode Go usage meter has no percent")
        }
        let limited: Bool
        if case .string(let status)? = raw["status"] {
            limited = status == "rate-limited"
        } else if case .bool(let flag)? = raw["limited"] {
            limited = flag
        } else {
            limited = percent >= 100
        }
        return UsageWindow(kind: kind, usedPercent: percent, resetsAt: date(raw["resetsAt"]), limited: limited)
    }

    private static func microCents(_ raw: JSONValue?) -> Double? {
        switch raw {
        case .number(let n)?: n
        case .string(let s)?: Double(s)
        default: nil
        }
    }

    private static func date(_ raw: JSONValue?) -> Date? {
        switch raw {
        case .string(let s)?: parseISO8601(s)
        case .number(let n)?:
            n > 10_000_000_000 ? Date(timeIntervalSince1970: n / 1_000) : Date(timeIntervalSince1970: n)
        default: nil
        }
    }
}
