import SwiftUI
import UsageCore

struct ProviderUsageCard: View {
    let summary: ProviderSummary
    let thresholds: Thresholds
    var onSignIn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().padding(.leading, 16)
            if needsSignIn {
                expiredRow
            } else if let snapshot = summary.state.snapshot {
                ForEach(Array(snapshot.windows.enumerated()), id: \.element.kind) { index, window in
                    if index > 0 { Divider().padding(.leading, 16) }
                    metric(window)
                }
            } else if summary.displayError != nil {
                errorRow
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 8) {
            ProviderLogo.image(summary.provider)
                .resizable().scaledToFit()
                .frame(width: 20, height: 20)
            Text(summary.provider.displayName)
                .font(.headline)
            Spacer()
            if let plan = summary.state.snapshot?.displayPlan {
                Text(plan)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
    }

    private func metric(_ window: UsageWindow) -> some View {
        let level = UsageLevel.of(window, thresholds: thresholds)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(iOSFormatting.windowTitle(window.kind))
                    .font(.subheadline)
                if let reset = iOSFormatting.reset(window.resetsAt) {
                    Text(reset)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(iOSFormatting.percent(window.usedPercent))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(level.tint)
            }
            ProgressCapsule(fraction: window.fraction, tint: level.tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var needsSignIn: Bool {
        switch summary.displayError {
        case .notLoggedIn, .tokenExpired: true
        default: false
        }
    }

    private var expiredRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.displayError == .notLoggedIn ? "Sign in required" : "Session expired")
                    .font(.subheadline.weight(.semibold))
                Text("Sign in again to refresh usage.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Sign In", action: onSignIn)
                .buttonStyle(.bordered)
                .tint(.accentColor)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var errorRow: some View {
        Text(errorText)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(16)
    }

    private var errorText: String {
        switch summary.displayError {
        case .network: String(localized: "Can't reach the network.")
        case .rateLimited: String(localized: "Rate limited. Try again later.")
        case .noPlan: String(localized: "No Go plan on this account.")
        default: String(localized: "Couldn't refresh usage.")
        }
    }
}
