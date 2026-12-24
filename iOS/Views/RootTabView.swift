import SwiftUI
import UsageCore

struct RootTabView: View {
    @Bindable var model: iOSAppModel

    var body: some View {
        TabView {
            Tab("Usage", systemImage: "chart.bar.fill") {
                UsageScreen(model: model)
            }
            Tab("Widgets", systemImage: "square.grid.2x2.fill") {
                WidgetsScreen(model: model)
            }
            Tab("Settings", systemImage: "gearshape.fill") {
                SettingsScreen(model: model)
            }
        }
        .sheet(item: $model.signInProvider) { provider in
            SignInSheet(provider: provider) {
                model.signedIn(provider)
            }
        }
        .preferredColorScheme(colorScheme)
        .background { HiddenWebViewHost() }
    }

    private var colorScheme: ColorScheme? {
        switch model.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension ProviderID: @retroactive Identifiable {
    public var id: String { rawValue }
}

/// Keeps the session WKWebViews in the hierarchy so fetches can run after sign-in.
private struct HiddenWebViewHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let host = UIView(frame: .zero)
        host.isHidden = true
        for provider in ProviderIDKey.allCases {
            let webView = WebSessionClient.shared.webView(for: provider)
            webView.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(webView)
        }
        return host
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
