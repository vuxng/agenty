import Foundation
import UsageCore

enum iOSFormatting {
    static func windowTitle(_ kind: WindowKind) -> String {
        switch kind {
        case .session5h: String(localized: "5-hour session")
        case .weekly: String(localized: "Weekly")
        case .weeklyModel(let name): String(localized: "Weekly · \(name)")
        case .monthly: String(localized: "Monthly")
        case .billingPeriod: String(localized: "Monthly credits")
        case .other(let minutes): minutes > 0 ? String(localized: "\(minutes / 60)h window") : String(localized: "Usage")
        }
    }

    static func reset(_ resetsAt: Date?, now: Date = .now) -> String? {
        guard let resetsAt else { return nil }
        switch ResetDescription.make(resetsAt: resetsAt, now: now) {
        case .overdue:
            return String(localized: "Resetting…")
        case .relative(let duration):
            let totalMinutes = max(1, Int(duration.components.seconds) / 60)
            let hours = totalMinutes / 60
            let minutes = totalMinutes % 60
            return hours == 0
                ? String(localized: "Resets in \(minutes)m")
                : String(localized: "Resets in \(hours)h \(minutes)m")
        case .absolute(let date):
            if date.timeIntervalSince(now) < 7 * 86_400 {
                return String(localized: "Resets \(date.formatted(Date.FormatStyle().weekday(.abbreviated).hour().minute()))")
            }
            return String(localized: "Resets \(date.formatted(Date.FormatStyle().month(.abbreviated).day().hour().minute()))")
        }
    }

    static func compactReset(_ resetsAt: Date?, now: Date = .now) -> String? {
        guard let resetsAt else { return nil }
        switch ResetDescription.make(resetsAt: resetsAt, now: now) {
        case .overdue:
            return String(localized: "now")
        case .relative(let duration):
            let totalMinutes = max(1, Int(duration.components.seconds) / 60)
            let hours = totalMinutes / 60
            let minutes = totalMinutes % 60
            return hours == 0 ? "\(minutes)m" : "\(hours)h \(minutes)m"
        case .absolute:
            return reset(resetsAt, now: now)
        }
    }

    static func updatedAgo(_ date: Date?, now: Date = .now) -> String {
        guard let date, date > .distantPast else { return String(localized: "Not updated yet") }
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes < 1 { return String(localized: "Updated just now") }
        if minutes < 60 { return String(localized: "Updated \(minutes)m ago") }
        let hours = minutes / 60
        return String(localized: "Updated \(hours)h ago")
    }

    static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }
}
