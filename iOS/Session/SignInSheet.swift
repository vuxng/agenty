import SwiftUI
import WebKit
import UsageCore

struct SignInSheet: View {
    let provider: ProviderID
    var onFinished: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reloadToken = 0
    @State private var isChecking = false

    private var key: ProviderIDKey { ProviderIDKey(rawValue: provider.rawValue) ?? .claude }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SignInWebView(url: key.loginURL, reloadToken: reloadToken)
                Divider()
                Label("Your session is stored in Keychain on this iPhone.", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Label(key.displayDomain, systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        reloadToken += 1
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(Text("Reload"))
                }
            }
        }
        .presentationDetents([.large])
        .task(id: reloadToken) {
            await watchForSession()
        }
    }

    private func watchForSession() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1.5))
            guard !isChecking else { continue }
            isChecking = true
            let signedIn = await SessionProbe.isSignedIn(key)
            isChecking = false
            if signedIn {
                await SessionVault.persistFromWebKit(for: key)
                onFinished()
                dismiss()
                return
            }
        }
    }
}

private struct SignInWebView: UIViewRepresentable {
    let url: URL
    let reloadToken: Int

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        if context.coordinator.reloadToken != reloadToken {
            context.coordinator.reloadToken = reloadToken
            view.reload()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(reloadToken: reloadToken) }

    final class Coordinator {
        var reloadToken: Int
        init(reloadToken: Int) { self.reloadToken = reloadToken }
    }
}
