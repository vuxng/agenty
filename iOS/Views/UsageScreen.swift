import SwiftUI
import UsageCore

struct UsageScreen: View {
    @Bindable var model: iOSAppModel

    var body: some View {
        NavigationStack {
            Group {
                if model.store.summaries.isEmpty {
                    ContentUnavailableView("No providers enabled", systemImage: "gauge")
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(model.store.summaries) { summary in
                                ProviderUsageCard(
                                    summary: summary,
                                    thresholds: model.store.configuration.thresholds,
                                    onSignIn: { model.signInProvider = summary.provider }
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Usage")
            .navigationSubtitle(iOSFormatting.updatedAgo(model.store.lastRefreshAt))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(Text("Refresh"))
                }
            }
            .refreshable { await model.refresh() }
        }
    }
}
