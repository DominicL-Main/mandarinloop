import Foundation

public struct AIConsentRecord: Codable, Equatable, Sendable {
    public var providerID: ProviderID
    public var textVersion: Int
    public var grantedAt: Date

    public init(providerID: ProviderID, textVersion: Int, grantedAt: Date) {
        self.providerID = providerID
        self.textVersion = textVersion
        self.grantedAt = grantedAt
    }
}

public struct AIConsentDecision: Equatable, Sendable {
    public var allowed: Bool
    public var needsConsent: Bool
    public var reason: String

    public init(allowed: Bool, needsConsent: Bool, reason: String) {
        self.allowed = allowed
        self.needsConsent = needsConsent
        self.reason = reason
    }
}

/// Consent is a hard gate for every request, not only a UI screen. The network
/// client calls this before it builds a request.
public enum AIConsentPolicy {
    public static func evaluate(
        hasKey: Bool,
        record: AIConsentRecord?,
        provider: ProviderID,
        currentTextVersion: Int
    ) -> AIConsentDecision {
        guard hasKey else {
            return AIConsentDecision(allowed: false, needsConsent: false, reason: "No API key is saved.")
        }
        guard let record = record else {
            return AIConsentDecision(allowed: false, needsConsent: true, reason: "Consent is required first.")
        }
        guard record.providerID == provider else {
            return AIConsentDecision(allowed: false, needsConsent: true, reason: "The provider changed. Ask again.")
        }
        guard record.textVersion == currentTextVersion else {
            return AIConsentDecision(allowed: false, needsConsent: true, reason: "The consent text changed. Ask again.")
        }
        return AIConsentDecision(allowed: true, needsConsent: false, reason: "")
    }

    public static func disclosure(provider: ProviderID) -> String {
        """
        Send your messages to \(provider.displayName)?

        To power AI conversation and optional second checks of close spoken review answers, Mandarin Loop will send the messages you type or speak (as text), the target phrase being practised, the chosen scenario, and your learner level to \(provider.displayName), using your own API key. Your voice recordings never leave your device. \(provider.displayName)'s terms and privacy policy apply to this data, and it may be processed on their servers. Mandarin Loop's developer does not receive this data.

        You can turn this off or delete your key anytime in Settings → AI.
        """
    }
}
