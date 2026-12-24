import SwiftUI
import UsageCore

struct SettingsScreen: View {
    @Bindable var model: iOSAppModel
    @AppStorage(iOSSettingsKey.refreshMinutes) private var refreshMinutes = 5
    @AppStorage(iOSSettingsKey.refreshOnOpen) private var refreshOnOpen = true
    @AppStorage(iOSSettingsKey.warningThreshold) private var warning = 80
    @AppStorage(iOSSettingsKey.criticalThreshold) private var critical = 95
    @AppStorage(iOSSettingsKey.appearance) private var appearance = AppearanceMode.system.rawValue

    var body: some View {
        NavigationStack {
            Form {
                Section("Providers") {
                    ForEach(ProviderID.allCases, id: \.self) { provider in
                        ProviderSettingsRow(provider: provider, model: model)
                    }
                }
                Section("Refresh") {
                    Picker("Refresh Interval", selection: $refreshMinutes) {
                        ForEach(iOSDefaults.refreshChoices, id: \.self) { minutes in
                            Text(minutes == 1 ? "1 minute" : "\(minutes) minutes").tag(minutes)
                        }
                    }
                    Toggle("Refresh on Open", isOn: $refreshOnOpen)
                    Picker("Warning Level", selection: $warning) {
                        ForEach([50, 60, 70, 75, 80, 85, 90], id: \.self) { value in
                            Text("\(value)%").tag(value)
                        }
                    }
                    Picker("Critical Level", selection: $critical) {
                        ForEach([80, 85, 90, 95, 99], id: \.self) { value in
                            Text("\(value)%").tag(value)
                        }
                    }
                }
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("About") {
                    LabeledContent("Agenty for iPhone", value: version)
                }
            }
            .navigationTitle("Settings")
            .onChange(of: refreshMinutes) { _, _ in model.applySettings() }
            .onChange(of: warning) { _, _ in model.applySettings() }
            .onChange(of: critical) { _, _ in model.applySettings() }
            .onChange(of: appearance) { _, new in
                model.appearance = AppearanceMode(rawValue: new) ?? .system
            }
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

private struct ProviderSettingsRow: View {
    let provider: ProviderID
    @Bindable var model: iOSAppModel
    @AppStorage private var enabled: Bool

    init(provider: ProviderID, model: iOSAppModel) {
        self.provider = provider
        self.model = model
        _enabled = AppStorage(wrappedValue: true, iOSSettingsKey.providerEnabled(provider))
    }

    var body: some View {
        HStack(spacing: 12) {
            ProviderLogo.image(provider)
                .resizable().scaledToFit()
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.displayName)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(needsSignIn ? Color.orange : Color.secondary)
            }
            Spacer()
            if needsSignIn {
                Button("Sign In") { model.signInProvider = provider }
            } else {
                Toggle(provider.displayName, isOn: $enabled)
                    .labelsHidden()
            }
        }
        .onChange(of: enabled) { _, _ in
            model.applySettings()
            Task { await model.refresh() }
        }
    }

    private var needsSignIn: Bool {
        switch model.store.displayError(provider) {
        case .notLoggedIn, .tokenExpired: true
        default: false
        }
    }

    private var subtitle: String {
        if needsSignIn { return String(localized: "Session expired") }
        return model.store.states[provider]?.snapshot?.displayPlan ?? String(localized: "Not signed in")
    }
}
