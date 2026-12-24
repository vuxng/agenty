import Foundation
import Observation
import UsageCore
import WidgetKit

@Observable @MainActor
final class iOSAppModel {
    let store: UsageStore
    var signInProvider: ProviderID?
    var appearance: AppearanceMode

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var observer: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        iOSDefaults.register(in: defaults)
        appearance = AppearanceMode(rawValue: defaults.string(forKey: iOSSettingsKey.appearance) ?? "") ?? .system
        #if DEBUG
        let preview = ProcessInfo.processInfo.arguments.contains("-previewSampleData")
        let providers: [any UsageProvider] = preview
            ? SampleUsageProvider.previewProviders()
            : [ClaudeWebProvider(), CodexWebProvider(), GrokWebProvider(), OpenCodeWebProvider()]
        #else
        let providers: [any UsageProvider] = [ClaudeWebProvider(), CodexWebProvider(), GrokWebProvider(), OpenCodeWebProvider()]
        #endif
        store = UsageStore(
            providers: providers,
            configuration: iOSDefaults.configuration(from: defaults),
            defaults: defaults
        )
        start()
    }

    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            await SessionVault.restoreIntoWebKit()
            guard let self else { return }
            if self.defaults.bool(forKey: iOSSettingsKey.refreshOnOpen) {
                await self.refresh()
            }
            while !Task.isCancelled {
                let minutes = max(1, self.defaults.integer(forKey: iOSSettingsKey.refreshMinutes))
                try? await Task.sleep(for: .seconds(minutes * 60))
                guard !Task.isCancelled else { return }
                await self.refresh()
            }
        }
        observer?.cancel()
        observer = Task { [weak self] in
            let changes = NotificationCenter.default.notifications(named: UserDefaults.didChangeNotification).map { _ in () }
            for await _ in changes {
                self?.applySettings()
            }
        }
    }

    func refresh() async {
        applySettings()
        await store.refreshAll(force: true)
        persistCache()
    }

    func applySettings() {
        appearance = AppearanceMode(rawValue: defaults.string(forKey: iOSSettingsKey.appearance) ?? "") ?? .system
        let new = iOSDefaults.configuration(from: defaults)
        guard new != store.configuration else { return }
        store.configuration = new
    }

    func persistCache() {
        let items = store.summaries.map { summary -> CachedProvider in
            let windows = (summary.state.snapshot?.windows ?? []).map { window in
                CachedWindow(
                    kind: window.kind.storageKey,
                    title: iOSFormatting.windowTitle(window.kind),
                    usedPercent: window.usedPercent,
                    resetsAt: window.resetsAt,
                    limited: window.limited
                )
            }
            let error: String?
            switch summary.displayError {
            case .notLoggedIn: error = "notLoggedIn"
            case .tokenExpired: error = "tokenExpired"
            case .some: error = "error"
            case nil: error = nil
            }
            return CachedProvider(
                id: summary.provider,
                plan: summary.state.snapshot?.displayPlan,
                error: error,
                windows: windows
            )
        }
        UsageCacheStore.save(UsageCache(updatedAt: store.lastRefreshAt ?? Date(), providers: items))
        WidgetCenter.shared.reloadAllTimelines()
    }

    func signedIn(_ provider: ProviderID) {
        Task {
            await SessionVault.persistFromWebKit(for: ProviderIDKey(rawValue: provider.rawValue) ?? .claude)
            await refresh()
        }
    }

}

#if DEBUG
private struct SampleUsageProvider: UsageProvider {
    let id: ProviderID
    let snapshot: UsageSnapshot?
    let error: UsageError?

    func fetch() async throws(UsageError) -> UsageSnapshot {
        if let error { throw error }
        if let snapshot { return snapshot }
        throw .notLoggedIn
    }

    static func previewProviders() -> [any UsageProvider] {
        let now = Date()
        return [
            SampleUsageProvider(id: .claude, snapshot: UsageSnapshot(provider: .claude, plan: "max", windows: [
                UsageWindow(kind: .session5h, usedPercent: 42, resetsAt: now.addingTimeInterval(2 * 3600 + 14 * 60)),
                UsageWindow(kind: .weekly, usedPercent: 64, resetsAt: now.addingTimeInterval(3 * 86_400)),
            ], credits: nil, fetchedAt: now), error: nil),
            SampleUsageProvider(id: .codex, snapshot: UsageSnapshot(provider: .codex, plan: "plus", windows: [
                UsageWindow(kind: .session5h, usedPercent: 28, resetsAt: now.addingTimeInterval(4 * 3600 + 2 * 60)),
                UsageWindow(kind: .weekly, usedPercent: 83, resetsAt: now.addingTimeInterval(5 * 86_400)),
            ], credits: nil, fetchedAt: now), error: nil),
            SampleUsageProvider(id: .grok, snapshot: UsageSnapshot(provider: .grok, plan: "SuperGrok", windows: [
                UsageWindow(kind: .billingPeriod, usedPercent: 57, resetsAt: now.addingTimeInterval(20 * 86_400)),
            ], credits: nil, fetchedAt: now), error: nil),
            SampleUsageProvider(id: .opencode, snapshot: nil, error: .tokenExpired),
        ]
    }
}
#endif
