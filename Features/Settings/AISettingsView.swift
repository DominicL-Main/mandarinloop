import SwiftUI
import MandarinCore

struct AISettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var selectedProvider: ProviderID = .anthropic
    @State private var keyInput = ""
    @State private var models: [ModelInfo] = []
    @State private var testMessage: String?
    @State private var isTesting = false
    @State private var showConsent = false
    @State private var confirmDelete = false

    var body: some View {
        @Bindable var ai = environment.aiSettings
        Form {
            Section {
                Picker("Provider", selection: $selectedProvider) {
                    ForEach(ProviderID.allCases) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }
                .onChange(of: selectedProvider) { _, newValue in
                    ai.selectProvider(newValue, defaults: environment.content.aiDefaults)
                    keyInput = ""
                    models = []
                    testMessage = nil
                }
                Text("Calls go directly from this iPhone to the provider. There is no server in between and no developer key.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            } header: {
                Text("Provider")
            }

            Section {
                if ai.keyPresent {
                    Label("A key is stored in the Keychain", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Tokens.success)
                }
                SecureField(ai.keyPresent ? "Replace key" : "Paste API key", text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    guard ai.saveKey(keyInput) else {
                        testMessage = ai.lastError
                        return
                    }
                    keyInput = ""
                    testMessage = "Key saved in the Keychain. Test it to fetch the model list."
                } label: {
                    Label("Save key", systemImage: "key")
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    Task { await testKey() }
                } label: {
                    HStack {
                        Label("Test key and list models", systemImage: "checkmark.shield")
                        if isTesting { Spacer(); ProgressView() }
                    }
                }
                .disabled(!ai.keyPresent || isTesting)

                if let testMessage = testMessage {
                    Text(testMessage)
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                }
                Text("Keys never go in UserDefaults, SwiftData, analytics or logs. This app cannot read a key back into chat, only use it for a request.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            } header: {
                Text("Your API key")
            } footer: {
                Text("A test costs no tokens. Some providers have a free tier with limits; check their current terms and data-use policy.")
            }

            Section("Model") {
                if models.isEmpty {
                    Text("No model is preselected. Save a key, tap Test, then choose one of the returned models.")
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                    TextField("Model ID", text: $ai.modelID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Stronger model for feedback (optional)", text: $ai.strongModelID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    Picker("Fast model for turns", selection: $ai.modelID) {
                        ForEach(models) { model in
                            Text(model.displayName ?? model.id).tag(model.id)
                        }
                    }
                    Picker("Stronger model", selection: $ai.strongModelID) {
                        ForEach(models) { model in
                            Text(model.displayName ?? model.id).tag(model.id)
                        }
                    }
                }
                if selectedProvider == .openAICompatible {
                    TextField("Base URL (HTTPS only)", text: $ai.baseURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Text("Compatible endpoints only. LAN and plain HTTP are not supported in this version.")
                        .font(.caption2)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }

            Section("Permission") {
                if ai.canSend().allowed {
                    Label("Permission granted for \(ai.provider.displayName)", systemImage: "checkmark.shield.fill")
                        .foregroundStyle(Tokens.success)
                    Button("Revoke permission", role: .destructive) {
                        ai.revokeConsent()
                    }
                } else {
                    Text(ai.canSend().reason)
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                    Button {
                        showConsent = true
                    } label: {
                        Label("Review and allow", systemImage: "hand.raised")
                    }
                }
                Text("This is the App Store AI data-sharing permission. Changing provider or the consent text asks again.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }

            Section("Limits") {
                Stepper(value: $ai.dailyTokenCap, in: 0...200_000, step: 5_000) {
                    Text(ai.dailyTokenCap == 0 ? "No daily token cap" : "Daily cap: \(ai.dailyTokenCap) tokens")
                }
                Text("Tokens used today: \(ai.tokensToday). Your provider's dashboard has the final spend controls; set a limit there too.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }

            Section("Help") {
                let defaults = environment.content.aiDefaults.defaults(for: selectedProvider)
                if !defaults.notes.isEmpty {
                    Text(defaults.notes)
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                }
                if let url = URL(string: defaults.consoleURL), !defaults.consoleURL.isEmpty {
                    Link("Open the provider console", destination: url)
                }
                if let url = URL(string: defaults.helpURL), !defaults.helpURL.isEmpty {
                    Link("How to get a key", destination: url)
                }
            }

            Section {
                Button("Delete key", role: .destructive) {
                    confirmDelete = true
                }
                .disabled(!ai.keyPresent)
                Text("Deleting the key turns AI chat off. Scripted role-plays and all other features keep working offline.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
        .navigationTitle("AI settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedProvider = environment.aiSettings.provider
        }
        .sheet(isPresented: $showConsent) {
            AIConsentView(provider: environment.aiSettings.provider)
        }
        .alert("Delete the API key?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                environment.aiSettings.deleteKey()
                models = []
                keyInput = ""
                testMessage = "Key deleted."
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The key is removed from this device's Keychain. You can add it again later.")
        }
    }

    private func testKey() async {
        guard let key = environment.aiSettings.apiKey, !key.isEmpty else {
            testMessage = "Save a key first."
            return
        }
        isTesting = true
        testMessage = nil
        do {
            let found = try await environment.providerClient.listModels(
                provider: environment.aiSettings.provider,
                baseURL: environment.aiSettings.effectiveBaseURL,
                apiKey: key
            )
            models = found
            if !found.isEmpty {
                testMessage = "Key works. \(found.count) models available. Choose one below."
            } else {
                testMessage = "The provider answered, but returned no models. Enter a model ID manually."
            }
        } catch {
            testMessage = environment.aiErrorText(error)
        }
        isTesting = false
    }
}
