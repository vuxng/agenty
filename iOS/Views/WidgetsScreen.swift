import SwiftUI
import UsageCore

struct WidgetsScreen: View {
    @Bindable var model: iOSAppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    previewCard {
                        HStack(alignment: .center, spacing: 24) {
                            SmallUsageWidgetView(provider: smallProvider, thresholds: thresholds)
                                .frame(width: 158, height: 158)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Small").font(.headline)
                                Text("158 × 158 pt").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    previewCard {
                        VStack(spacing: 12) {
                            MediumUsageWidgetView(providers: mediumProviders, thresholds: thresholds)
                                .frame(maxWidth: .infinity)
                                .frame(height: 158)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            Text("Medium · 338 × 158 pt")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("Widgets show the latest snapshot synced when you open Agenty.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Widgets")
        }
    }

    private var cache: UsageCache {
        let live = UsageCache(
            updatedAt: model.store.lastRefreshAt ?? .now,
            providers: model.store.summaries.map { summary in
                CachedProvider(
                    id: summary.provider,
                    plan: summary.state.snapshot?.displayPlan,
                    error: nil,
                    windows: (summary.state.snapshot?.windows ?? []).map {
                        CachedWindow(kind: $0.kind.storageKey, title: iOSFormatting.windowTitle($0.kind),
                                     usedPercent: $0.usedPercent, resetsAt: $0.resetsAt, limited: $0.limited)
                    }
                )
            }
        )
        return live.providers.contains(where: { !$0.windows.isEmpty }) ? live : UsageCacheStore.load()
    }

    private var thresholds: Thresholds { model.store.configuration.thresholds }

    private var smallProvider: CachedProvider? {
        cache.providers
            .filter { $0.mostConstrained != nil }
            .max { ($0.mostConstrained?.usedPercent ?? 0) < ($1.mostConstrained?.usedPercent ?? 0) }
    }

    private var mediumProviders: [CachedProvider] {
        Array(cache.providers.filter { !$0.windows.isEmpty }.prefix(3))
    }

    private func previewCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
