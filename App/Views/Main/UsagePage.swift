import SwiftUI
import UsageCore

struct UsagePage: View {
    let store: UsageStore
    let onRetryKeychain: @MainActor () -> Void

    var body: some View {
        let summaries = store.summaries
        Group {
            if summaries.isEmpty {
                ContentUnavailableView("No providers enabled", systemImage: "gauge")
            } else {
                ScrollView {
                    Group {
                        if summaries.count == 4 {
                            let column = GridItem(.flexible(), spacing: 24, alignment: .top)
                            LazyVGrid(columns: [column, column], spacing: 24) {
                                cards(summaries)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 24) {
                                cards(summaries)
                            }
                        }
                    }
                    .frame(maxWidth: 960)
                    .padding(24)
                    .frame(maxWidth: .infinity)
                }
                .scrollEdgeEffectStyle(.hard, for: .top)
                .defaultScrollAnchor(.center, for: .alignment)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { Task { await store.refreshIfOlder(than: .seconds(60)) } }
    }

    private func cards(_ summaries: [ProviderSummary]) -> some View {
        ForEach(summaries) { summary in
            UsageProviderCard(summary: summary, store: store, onRetryKeychain: onRetryKeychain)
                .frame(maxWidth: summaries.count == 1 ? 468 : .infinity)
        }
    }
}

#if DEBUG
private struct UsagePagePreview: View {
    var enabled: Set<ProviderID> = Set(ProviderID.allCases)
    @State private var store: UsageStore?

    var body: some View {
        Group {
            if let store {
                UsagePage(store: store, onRetryKeychain: {})
            } else {
                ProgressView()
            }
        }
        .background { AmbientField(page: .usage, selected: .claude) }
        .task {
            let results: [ProviderID: Result<UsageSnapshot, UsageError>] = [
                .claude: .success(.preview(.claude, percent: 62, plan: "max")),
                .codex: .success(.preview(.codex, percent: 18, plan: "plus")),
                .grok: .success(.preview(.grok, percent: 7, plan: "SuperGrok Plus")),
                .opencode: .success(.openCodePreview),
            ]
            store = await previewStore(results.filter { enabled.contains($0.key) })
        }
    }
}

#Preview("Four providers — minimum window") { UsagePagePreview().frame(width: 860, height: 580) }
#Preview("Four providers — large window") { UsagePagePreview().frame(width: 1400, height: 900) }
#Preview("One provider — fixed width") { UsagePagePreview(enabled: [.claude]).frame(width: 980, height: 640) }
#Preview("No providers enabled") {
    UsagePage(store: UsageStore(providers: [], configuration: StoreConfiguration(enabled: [])), onRetryKeychain: {})
}
#endif
