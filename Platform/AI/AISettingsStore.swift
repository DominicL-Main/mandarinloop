import Foundation
import Observation
import MandarinCore

/// Non-secret AI settings in UserDefaults; the key itself stays in Keychain.
@MainActor
@Observable
final class AISettingsStore {
    private enum Keys {
        static let provider = "mandarinloop.ai.provider.v1"
        static let baseURL = "mandarinloop.ai.baseURL.v1"
        static let model = "mandarinloop.ai.model.v1"
        static let strongModel = "mandarinloop.ai.strongModel.v1"
        static let consent = "mandarinloop.ai.consent.v1"
        static let consentVersion = "mandarinloop.ai.consentVersion.v1"
        static let dailyCap = "mandarinloop.ai.dailyCap.v1"
        static let tokensDay = "mandarinloop.ai.tokens.day.v1"
        static let tokensCount = "mandarinloop.ai.tokens.count.v1"
    }

    private let defaults: UserDefaults
    private let keychain: KeychainStore

    private(set) var provider: ProviderID
    private(set) var keyPresent: Bool
    private(set) var consentRecord: AIConsentRecord?
    private(set) var lastError: String?
    private(set) var tokensToday: Int = 0
    private var tokenDay: String

    var baseURLString: String {
        didSet { defaults.set(baseURLString, forKey: Keys.baseURL) }
    }
    var modelID: String {
        didSet { defaults.set(modelID, forKey: Keys.model) }
    }
    var strongModelID: String {
        didSet { defaults.set(strongModelID, forKey: Keys.strongModel) }
    }
    var consentTextVersion: Int {
        didSet { defaults.set(consentTextVersion, forKey: Keys.consentVersion) }
    }
    var dailyTokenCap: Int {
        didSet { defaults.set(dailyTokenCap, forKey: Keys.dailyCap) }
    }

    init(defaults: UserDefaults = .standard, keychain: KeychainStore = KeychainStore()) {
        self.defaults = defaults
        self.keychain = keychain
        let rawProvider = defaults.string(forKey: Keys.provider) ?? ""
        let selected = ProviderID(rawValue: rawProvider) ?? .anthropic
        self.provider = selected
        self.keyPresent = keychain.has(account: selected.rawValue)
        self.baseURLString = defaults.string(forKey: Keys.baseURL) ?? ""
        self.modelID = defaults.string(forKey: Keys.model) ?? ""
        self.strongModelID = defaults.string(forKey: Keys.strongModel) ?? ""
        self.consentTextVersion = defaults.object(forKey: Keys.consentVersion) as? Int ?? 1
        self.dailyTokenCap = defaults.object(forKey: Keys.dailyCap) as? Int ?? 0
        if let data = defaults.data(forKey: Keys.consent),
           let record = try? JSONDecoder().decode(AIConsentRecord.self, from: data) {
            self.consentRecord = record
        } else {
            self.consentRecord = nil
        }
        self.tokenDay = defaults.string(forKey: Keys.tokensDay) ?? Streak.dayKey(for: Date())
        let storedTokens = defaults.object(forKey: Keys.tokensCount) as? Int ?? 0
        self.tokensToday = defaults.string(forKey: Keys.tokensDay) == tokenDay ? storedTokens : 0
    }

    var apiKey: String? {
        keychain.read(account: provider.rawValue)
    }

    var effectiveBaseURL: URL? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https" else { return nil }
        return url
    }

    var configured: Bool {
        keyPresent && !modelID.isEmpty && canSend().allowed
    }

    func canSend() -> AIConsentDecision {
        AIConsentPolicy.evaluate(
            hasKey: keyPresent,
            record: consentRecord,
            provider: provider,
            currentTextVersion: consentTextVersion
        )
    }

    @discardableResult
    func saveKey(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            lastError = "Enter a key first."
            return false
        }
        guard keychain.save(value, account: provider.rawValue) else {
            lastError = "The Keychain refused to save the key."
            return false
        }
        keyPresent = true
        lastError = nil
        return true
    }

    func deleteKey() {
        keychain.delete(account: provider.rawValue)
        keyPresent = false
        consentRecord = nil
        defaults.removeObject(forKey: Keys.consent)
    }

    func selectProvider(_ newProvider: ProviderID, defaults aiDefaults: AIDefaults) {
        guard newProvider != provider else { return }
        provider = newProvider
        keyPresent = keychain.has(account: newProvider.rawValue)
        defaults.set(newProvider.rawValue, forKey: Keys.provider)
        let providerDefaults = aiDefaults.defaults(for: newProvider)
        modelID = providerDefaults.recommendedFast
        strongModelID = providerDefaults.recommendedStrong
        baseURLString = providerDefaults.defaultBaseURL ?? ""
        consentRecord = nil
        defaults.removeObject(forKey: Keys.consent)
    }

    func apply(defaults aiDefaults: AIDefaults) {
        consentTextVersion = aiDefaults.consentTextVersion
        let providerDefaults = aiDefaults.defaults(for: provider)
        if modelID.isEmpty { modelID = providerDefaults.recommendedFast }
        if strongModelID.isEmpty { strongModelID = providerDefaults.recommendedStrong }
        if baseURLString.isEmpty { baseURLString = providerDefaults.defaultBaseURL ?? "" }
    }

    func grantConsent() {
        let record = AIConsentRecord(providerID: provider, textVersion: consentTextVersion, grantedAt: Date())
        consentRecord = record
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: Keys.consent)
        }
    }

    func revokeConsent() {
        consentRecord = nil
        defaults.removeObject(forKey: Keys.consent)
    }

    func recordUsage(_ usage: TokenUsage) {
        refreshTokenDayIfNeeded()
        tokensToday += usage.total
        defaults.set(tokenDay, forKey: Keys.tokensDay)
        defaults.set(tokensToday, forKey: Keys.tokensCount)
    }

    func refreshTokenDayIfNeeded() {
        let today = Streak.dayKey(for: Date())
        guard today != tokenDay else { return }
        tokenDay = today
        tokensToday = 0
        defaults.set(tokenDay, forKey: Keys.tokensDay)
        defaults.set(0, forKey: Keys.tokensCount)
    }

    func remainingDailyTokens() -> Int? {
        AIRequestPolicy.remainingTokens(tokensUsedToday: tokensToday, cap: dailyTokenCap > 0 ? dailyTokenCap : nil)
    }
}
