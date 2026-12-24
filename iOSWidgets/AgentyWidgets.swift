import SwiftUI
import UsageCore
import WidgetKit

@main
struct AgentyWidgets: WidgetBundle {
    var body: some Widget {
        SmallUsageWidget()
        MediumUsageWidget()
    }
}

struct UsageEntry: TimelineEntry {
    let date: Date
    let cache: UsageCache
    let thresholds: Thresholds
}

struct UsageProviderTimeline: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: .now, cache: .empty, thresholds: Thresholds())
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        completion(UsageEntry(date: .now, cache: UsageCacheStore.load(), thresholds: Thresholds()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let entry = UsageEntry(date: .now, cache: UsageCacheStore.load(), thresholds: Thresholds())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
    }
}

struct SmallUsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AgentySmallUsage", provider: UsageProviderTimeline()) { entry in
            SmallUsageWidgetView(provider: closest(entry.cache), thresholds: entry.thresholds)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Closest Limit")
        .description("Shows the subscription closest to its limit.")
        .supportedFamilies([.systemSmall])
    }
}

struct MediumUsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AgentyMediumUsage", provider: UsageProviderTimeline()) { entry in
            MediumUsageWidgetView(providers: Array(entry.cache.providers.filter { !$0.windows.isEmpty }.prefix(3)),
                                  thresholds: entry.thresholds)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Usage Overview")
        .description("Shows Claude, Codex, and Grok usage from the latest snapshot.")
        .supportedFamilies([.systemMedium])
    }
}

private func closest(_ cache: UsageCache) -> CachedProvider? {
    cache.providers
        .filter { $0.mostConstrained != nil }
        .max { ($0.mostConstrained?.usedPercent ?? 0) < ($1.mostConstrained?.usedPercent ?? 0) }
}
