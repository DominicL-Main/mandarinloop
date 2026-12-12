import Foundation

/// A dictionary entry. Lemma IDs are append-only and stable across content packs.
public struct Lemma: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var hanzi: String
    public var hanziTrad: String
    public var pinyin: String
    public var pinyinNum: String
    public var pos: String
    public var hsk: Int
    public var freq: Int
    public var defs: [String]
    public var isProper: Bool

    public init(
        id: Int,
        hanzi: String,
        hanziTrad: String? = nil,
        pinyin: String = "",
        pinyinNum: String = "",
        pos: String = "",
        hsk: Int = 0,
        freq: Int = 0,
        defs: [String] = [],
        isProper: Bool = false
    ) {
        self.id = id
        self.hanzi = hanzi
        self.hanziTrad = hanziTrad ?? hanzi
        self.pinyin = pinyin
        self.pinyinNum = pinyinNum
        self.pos = pos
        self.hsk = hsk
        self.freq = freq
        self.defs = defs
        self.isProper = isProper
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        hanzi = try c.decode(String.self, forKey: .hanzi)
        hanziTrad = try c.decodeIfPresent(String.self, forKey: .hanziTrad) ?? hanzi
        pinyin = try c.decodeIfPresent(String.self, forKey: .pinyin) ?? ""
        pinyinNum = try c.decodeIfPresent(String.self, forKey: .pinyinNum) ?? ""
        pos = try c.decodeIfPresent(String.self, forKey: .pos) ?? ""
        hsk = try c.decodeIfPresent(Int.self, forKey: .hsk) ?? 0
        freq = try c.decodeIfPresent(Int.self, forKey: .freq) ?? 0
        defs = try c.decodeIfPresent([String].self, forKey: .defs) ?? []
        isProper = try c.decodeIfPresent(Bool.self, forKey: .isProper) ?? false
    }

    /// One-line gloss for search results and word sheets.
    public var gloss: String {
        defs.joined(separator: "; ")
    }
}
