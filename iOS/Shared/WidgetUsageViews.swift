import SwiftUI
import UsageCore
import WidgetKit

struct SmallUsageWidgetView: View {
    let provider: CachedProvider?
    let thresholds: Thresholds

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let provider, let window = provider.mostConstrained {
                HStack(spacing: 6) {
                    ProviderLogo.image(provider.id)
                        .resizable().scaledToFit()
                        .frame(width: 16, height: 16)
                    Text(provider.id.displayName)
                        .font(.caption.weight(.semibold))
                }
                Spacer(minLength: 0)
                Text(iOSFormatting.percent(window.usedPercent))
                    .font(.largeTitle.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(level(window).tint)
                ProgressCapsule(fraction: window.fraction, tint: level(window).tint)
                Text(smallCaption(window))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("Agenty")
                    .font(.headline)
                Spacer()
                Text("Open Agenty to sync usage.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func smallCaption(_ window: CachedWindow) -> String {
        let short = window.kind == WindowKind.session5h.storageKey ? String(localized: "5-hour") : window.title
        if let reset = iOSFormatting.compactReset(window.resetsAt) {
            return "\(short) · \(reset)"
        }
        return short
    }

    private func level(_ window: CachedWindow) -> UsageLevel {
        window.limited ? .critical : UsageLevel.of(window.usedPercent, thresholds: thresholds)
    }
}

struct MediumUsageWidgetView: View {
    let providers: [CachedProvider]
    let thresholds: Thresholds

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if providers.isEmpty {
                Text("Open Agenty to sync usage.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(providers.prefix(3)) { provider in
                    MediumProviderRow(provider: provider, thresholds: thresholds)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumProviderRow: View {
    let provider: CachedProvider
    let thresholds: Thresholds

    var body: some View {
        let window = provider.mostConstrained
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                ProviderLogo.image(provider.id)
                    .resizable().scaledToFit()
                    .frame(width: 14, height: 14)
                Text(provider.id.displayName)
                    .font(.caption.weight(.semibold))
                if let window {
                    Text("· \(window.title)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(window.map { iOSFormatting.percent($0.usedPercent) } ?? "—")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(window.map { level($0).tint } ?? .secondary)
            }
            HStack(spacing: 8) {
                ProgressCapsule(fraction: window?.fraction ?? 0, tint: window.map { level($0).tint } ?? .primary)
                    .frame(maxWidth: 160)
                Spacer(minLength: 4)
                if let reset = iOSFormatting.reset(window?.resetsAt) {
                    Text(reset)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func level(_ window: CachedWindow) -> UsageLevel {
        window.limited ? .critical : UsageLevel.of(window.usedPercent, thresholds: thresholds)
    }
}

struct ProgressCapsule: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(.quaternary)
                .overlay(alignment: .leading) {
                    Capsule().fill(tint)
                        .frame(width: geometry.size.width * fraction)
                }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
