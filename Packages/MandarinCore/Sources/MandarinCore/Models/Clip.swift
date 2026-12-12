import Foundation

/// One tapped word inside a subtitle line.
public struct Token: Codable, Hashable, Sendable {
    public var surface: String
    public var surfaceTrad: String
    public var pinyin: String
    public var lemmaID: Int?
    public var startMs: Int
    public var endMs: Int

    enum CodingKeys: String, CodingKey {
        case surface = "s"
        case surfaceTrad = "st"
        case pinyin = "p"
        case lemmaID = "lemma"
        case startMs = "t"
        case endMs = "e"
    }

    public init(
        surface: String,
        surfaceTrad: String? = nil,
        pinyin: String = "",
        lemmaID: Int? = nil,
        startMs: Int = 0,
        endMs: Int = 0
    ) {
        self.surface = surface
        self.surfaceTrad = surfaceTrad ?? surface
        self.pinyin = pinyin
        self.lemmaID = lemmaID
        self.startMs = startMs
        self.endMs = endMs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        surface = try c.decode(String.self, forKey: .surface)
        surfaceTrad = try c.decodeIfPresent(String.self, forKey: .surfaceTrad) ?? surface
        pinyin = try c.decodeIfPresent(String.self, forKey: .pinyin) ?? ""
        lemmaID = try c.decodeIfPresent(Int.self, forKey: .lemmaID)
        startMs = try c.decodeIfPresent(Int.self, forKey: .startMs) ?? 0
        endMs = try c.decodeIfPresent(Int.self, forKey: .endMs) ?? 0
    }
}

/// One subtitle line with its canonical tokens.
public struct ClipLine: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var idx: Int
    public var startMs: Int
    public var endMs: Int
    public var hanzi: String
    public var hanziTrad: String
    public var pinyin: String
    public var en: String
    public var tokens: [Token]
    /// Optional semitone contour at 100 Hz for the native audio.
    public var refF0: [Double]?
    public var needsReview: Bool

    public init(
        id: String,
        idx: Int,
        startMs: Int,
        endMs: Int,
        hanzi: String,
        hanziTrad: String? = nil,
        pinyin: String = "",
        en: String = "",
        tokens: [Token] = [],
        refF0: [Double]? = nil,
        needsReview: Bool = false
    ) {
        self.id = id
        self.idx = idx
        self.startMs = startMs
        self.endMs = endMs
        self.hanzi = hanzi
        self.hanziTrad = hanziTrad ?? hanzi
        self.pinyin = pinyin
        self.en = en
        self.tokens = tokens
        self.refF0 = refF0
        self.needsReview = needsReview
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        idx = try c.decodeIfPresent(Int.self, forKey: .idx) ?? 0
        startMs = try c.decodeIfPresent(Int.self, forKey: .startMs) ?? 0
        endMs = try c.decodeIfPresent(Int.self, forKey: .endMs) ?? 0
        hanzi = try c.decode(String.self, forKey: .hanzi)
        hanziTrad = try c.decodeIfPresent(String.self, forKey: .hanziTrad) ?? hanzi
        pinyin = try c.decodeIfPresent(String.self, forKey: .pinyin) ?? ""
        en = try c.decodeIfPresent(String.self, forKey: .en) ?? ""
        tokens = try c.decodeIfPresent([Token].self, forKey: .tokens) ?? []
        refF0 = try c.decodeIfPresent([Double].self, forKey: .refF0)
        needsReview = try c.decodeIfPresent(Bool.self, forKey: .needsReview) ?? false
    }

    public var durationMs: Int { max(0, endMs - startMs) }
}

public struct ClipMedia: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case video
        case textCard
    }

    public var kind: Kind
    public var url: String?
    public var sha256: String?
    public var bytes: Int

    public init(kind: Kind = .textCard, url: String? = nil, sha256: String? = nil, bytes: Int = 0) {
        self.kind = kind
        self.url = url
        self.sha256 = sha256
        self.bytes = bytes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawKind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "textCard"
        kind = Kind(rawValue: rawKind) ?? .textCard
        url = try c.decodeIfPresent(String.self, forKey: .url)
        sha256 = try c.decodeIfPresent(String.self, forKey: .sha256)
        bytes = try c.decodeIfPresent(Int.self, forKey: .bytes) ?? 0
    }
}

public struct ClipLicense: Codable, Hashable, Sendable {
    public var id: String
    public var attribution: String

    public init(id: String, attribution: String = "") {
        self.id = id
        self.attribution = attribution
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        attribution = try c.decodeIfPresent(String.self, forKey: .attribution) ?? ""
    }
}

public struct QuizItem: Codable, Hashable, Sendable {
    public var type: String
    public var lineID: String?
    public var tokenIndex: Int?
    public var distractors: [Int]

    public init(type: String, lineID: String? = nil, tokenIndex: Int? = nil, distractors: [Int] = []) {
        self.type = type
        self.lineID = lineID
        self.tokenIndex = tokenIndex
        self.distractors = distractors
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        lineID = try c.decodeIfPresent(String.self, forKey: .lineID)
        tokenIndex = try c.decodeIfPresent(Int.self, forKey: .tokenIndex)
        distractors = try c.decodeIfPresent([Int].self, forKey: .distractors) ?? []
    }
}

/// A 15–30 s video clip or a text card with synchronized subtitles.
public struct Clip: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var version: Int
    public var title: String
    public var level: Int
    public var topic: String
    public var durationMs: Int
    public var media: ClipMedia
    public var creator: String
    public var license: ClipLicense
    public var lines: [ClipLine]
    public var quiz: [QuizItem]
    public var isSeed: Bool

    public init(
        id: String,
        version: Int = 1,
        title: String,
        level: Int = 1,
        topic: String = "",
        durationMs: Int = 0,
        media: ClipMedia = ClipMedia(),
        creator: String = "",
        license: ClipLicense = ClipLicense(id: "own"),
        lines: [ClipLine] = [],
        quiz: [QuizItem] = [],
        isSeed: Bool = true
    ) {
        self.id = id
        self.version = version
        self.title = title
        self.level = level
        self.topic = topic
        self.durationMs = durationMs
        self.media = media
        self.creator = creator
        self.license = license
        self.lines = lines
        self.quiz = quiz
        self.isSeed = isSeed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        level = try c.decodeIfPresent(Int.self, forKey: .level) ?? 1
        topic = try c.decodeIfPresent(String.self, forKey: .topic) ?? ""
        durationMs = try c.decodeIfPresent(Int.self, forKey: .durationMs) ?? 0
        media = try c.decodeIfPresent(ClipMedia.self, forKey: .media) ?? ClipMedia()
        creator = try c.decodeIfPresent(String.self, forKey: .creator) ?? ""
        license = try c.decodeIfPresent(ClipLicense.self, forKey: .license) ?? ClipLicense(id: "own")
        lines = try c.decodeIfPresent([ClipLine].self, forKey: .lines) ?? []
        quiz = try c.decodeIfPresent([QuizItem].self, forKey: .quiz) ?? []
        isSeed = try c.decodeIfPresent(Bool.self, forKey: .isSeed) ?? false
    }

    /// Distinct lemma IDs in this clip, in no particular order.
    public var lemmaIDs: Set<Int> {
        Set(lines.flatMap { $0.tokens.compactMap(\.lemmaID) })
    }

    public var isTextCard: Bool { media.kind == .textCard }
}
