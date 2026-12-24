import Foundation
import UsageCore

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

enum iOSSettingsKey {
    static let refreshMinutes = "ios.refreshMinutes"
    static let refreshOnOpen = "ios.refreshOnOpen"
    static let warningThreshold = "ios.warningThreshold"
    static let criticalThreshold = "ios.criticalThreshold"
    static let appearance = "ios.appearance"
    static func providerEnabled(_ id: ProviderID) -> String { "ios.provider.\(id.rawValue).enabled" }
}

enum iOSDefaults {
    static let refreshChoices = [1, 2, 5, 10, 15, 30]

    static func register(in defaults: UserDefaults = .standard) {
        var values: [String: Any] = [
            iOSSettingsKey.refreshMinutes: 5,
            iOSSettingsKey.refreshOnOpen: true,
            iOSSettingsKey.warningThreshold: 80,
            iOSSettingsKey.criticalThreshold: 95,
            iOSSettingsKey.appearance: AppearanceMode.system.rawValue,
        ]
        for id in ProviderID.allCases {
            values[iOSSettingsKey.providerEnabled(id)] = true
        }
        defaults.register(defaults: values)
    }

    static func configuration(from defaults: UserDefaults = .standard) -> StoreConfiguration {
        let enabled = Set(ProviderID.allCases.filter { defaults.bool(forKey: iOSSettingsKey.providerEnabled($0)) })
        let minutes = defaults.integer(forKey: iOSSettingsKey.refreshMinutes)
        let interval = Duration.seconds(60 * (refreshChoices.contains(minutes) ? minutes : 5))
        var warning = min(max(defaults.integer(forKey: iOSSettingsKey.warningThreshold), 1), 100)
        var critical = min(max(defaults.integer(forKey: iOSSettingsKey.criticalThreshold), 1), 100)
        if warning >= critical { (warning, critical) = (80, 95) }
        return StoreConfiguration(
            enabled: enabled,
            refreshInterval: interval,
            thresholds: Thresholds(warning: warning, critical: critical),
            notificationsEnabled: false,
            notifyOnReset: false
        )
    }
}
