import Foundation

public enum OpenCodeLimitsMapper {
    private static let invalid = UsageError.unexpectedFormat("invalid OpenCode Go usage response")

    public static func snapshot(from output: Data, fetchedAt: Date) throws(UsageError) -> UsageSnapshot {
        guard let data = (try? JSONDecoder().decode(JSONValue.self, from: output))?["data"] else {
            throw invalid
        }
        if data == .null { throw .notLoggedIn }
        guard case .object = data else { throw invalid }
        guard let go = data["go"], go != .null else { throw .noPlan }

        let windows = [
            try window(go["rolling"], kind: .session5h),
            try window(go["weekly"], kind: .weekly),
            try window(go["monthly"], kind: .monthly),
        ]
        let name: String? = if case .string(let name)? = data["workspace"]?["name"], !name.isEmpty { name } else { nil }
        return UsageSnapshot(provider: .opencode, plan: "Go", windows: windows, credits: nil,
                             fetchedAt: fetchedAt, accountEmail: name)
    }

    private static func window(_ meter: JSONValue?, kind: WindowKind) throws(UsageError) -> UsageWindow {
        guard case .number(let percent)? = meter?["percent"], (0...1000).contains(percent),
              case .bool(let limited)? = meter?["limited"],
              let milliseconds = meter?["resetsAt"]?.intValue else {
            throw invalid
        }
        return UsageWindow(kind: kind, usedPercent: percent,
                           resetsAt: Date(timeIntervalSince1970: Double(milliseconds) / 1_000), limited: limited)
    }
}
