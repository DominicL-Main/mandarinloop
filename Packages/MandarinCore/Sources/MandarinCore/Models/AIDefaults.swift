import Foundation

/// Per-provider defaults. Model IDs live here (bundled or remote), never in
/// view code, so a model change does not require an app release.
public struct ProviderAIDefaults: Codable, Equatable, Sendable {
    public var recommendedFast: String
    public var recommendedStrong: String
    public var helpURL: String
    public var consoleURL: String
    public var notes: String
    public var defaultBaseURL: String?

    public init(
        recommendedFast: String = "",
        recommendedStrong: String = "",
        helpURL: String = "",
        consoleURL: String = "",
        notes: String = "",
        defaultBaseURL: String? = nil
    ) {
        self.recommendedFast = recommendedFast
        self.recommendedStrong = recommendedStrong
        self.helpURL = helpURL
        self.consoleURL = consoleURL
        self.notes = notes
        self.defaultBaseURL = defaultBaseURL
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recommendedFast = try c.decodeIfPresent(String.self, forKey: .recommendedFast) ?? ""
        recommendedStrong = try c.decodeIfPresent(String.self, forKey: .recommendedStrong) ?? ""
        helpURL = try c.decodeIfPresent(String.self, forKey: .helpURL) ?? ""
        consoleURL = try c.decodeIfPresent(String.self, forKey: .consoleURL) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        defaultBaseURL = try c.decodeIfPresent(String.self, forKey: .defaultBaseURL)
    }
}

public struct AIDefaults: Codable, Equatable, Sendable {
    public var consentTextVersion: Int
    public var providers: [String: ProviderAIDefaults]

    public init(consentTextVersion: Int = 1, providers: [String: ProviderAIDefaults] = [:]) {
        self.consentTextVersion = consentTextVersion
        self.providers = providers
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        consentTextVersion = try c.decodeIfPresent(Int.self, forKey: .consentTextVersion) ?? 1
        providers = try c.decodeIfPresent([String: ProviderAIDefaults].self, forKey: .providers) ?? [:]
    }

    public func defaults(for provider: ProviderID) -> ProviderAIDefaults {
        providers[provider.rawValue] ?? ProviderAIDefaults()
    }

    public static let empty = AIDefaults()
}

/// One syllable in a tone pair or minimal pair.
public struct TonePairSyllable: Codable, Hashable, Sendable {
    public var hanzi: String
    public var pinyin: String
    public var tone: Int
    public var en: String

    public init(hanzi: String, pinyin: String, tone: Int, en: String = "") {
        self.hanzi = hanzi
        self.pinyin = pinyin
        self.tone = tone
        self.en = en
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hanzi = try c.decodeIfPresent(String.self, forKey: .hanzi) ?? ""
        pinyin = try c.decodeIfPresent(String.self, forKey: .pinyin) ?? ""
        tone = try c.decodeIfPresent(Int.self, forKey: .tone) ?? 5
        en = try c.decodeIfPresent(String.self, forKey: .en) ?? ""
    }
}

/// A tone minimal pair set (mā má mǎ mà) or a tone-pair drill (tone 1 + tone 4).
public struct TonePair: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var kind: String
    public var title: String
    public var items: [TonePairSyllable]
    public var note: String

    public init(id: String, kind: String = "minimalPair", title: String, items: [TonePairSyllable], note: String = "") {
        self.id = id
        self.kind = kind
        self.title = title
        self.items = items
        self.note = note
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "minimalPair"
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        items = try c.decodeIfPresent([TonePairSyllable].self, forKey: .items) ?? []
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}
