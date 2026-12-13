import Foundation

public struct ReplyCorrection: Codable, Equatable, Sendable {
    public var original: String
    public var better: String
    public var why: String

    public init(original: String, better: String, why: String) {
        self.original = original
        self.better = better
        self.why = why
    }
}

public struct ParsedReply: Equatable, Sendable {
    public var replyHanzi: String
    public var translationEN: String
    public var corrections: [ReplyCorrection]
    public var newWords: [String]

    public init(replyHanzi: String, translationEN: String, corrections: [ReplyCorrection] = [], newWords: [String] = []) {
        self.replyHanzi = replyHanzi
        self.translationEN = translationEN
        self.corrections = corrections
        self.newWords = newWords
    }
}

/// Parses and checks model output. Model pinyin is never trusted: the shell has
/// no pinyin field, and the app generates pinyin locally.
public enum ReplyValidator {
    public static let maximumUnknownFraction = 0.15

    public static func extractJSON(from raw: String) -> String? {
        var text = raw
        text = text.replacingOccurrences(of: "```json", with: "")
        text = text.replacingOccurrences(of: "```JSON", with: "")
        text = text.replacingOccurrences(of: "```", with: "")
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else {
            return nil
        }
        return String(text[start...end])
    }

    public static func parse(_ raw: String) -> ParsedReply? {
        guard let json = extractJSON(from: raw),
              let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        guard let hanzi = object["reply_hanzi"] as? String,
              !hanzi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let translation = object["translation_en"] as? String ?? ""
        var corrections: [ReplyCorrection] = []
        if let list = object["corrections"] as? [[String: Any]] {
            corrections = list.compactMap { entry in
                guard let original = entry["original"] as? String,
                      let better = entry["better"] as? String else { return nil }
                return ReplyCorrection(original: original, better: better, why: entry["why"] as? String ?? "")
            }
        }
        let newWords = (object["new_words"] as? [String] ?? []).filter { !$0.isEmpty }
        return ParsedReply(
            replyHanzi: hanzi,
            translationEN: translation,
            corrections: Array(corrections.prefix(3)),
            newWords: Array(newWords.prefix(4))
        )
    }

    /// Fraction of content tokens that are neither known, target, nor within
    /// the learner's HSK plus one. `resolve` maps a surface token to a lemma ID.
    public static func unknownFraction(
        tokens: [String],
        resolve: (String) -> Int?,
        known: Set<Int>,
        target: Set<Int> = [],
        level: Int,
        lemmaHSK: (Int) -> Int?
    ) -> Double {
        var content = 0
        var unknown = 0
        for token in tokens {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !TextClassifier.isPunctuation(trimmed), TextClassifier.containsHanzi(trimmed) else {
                continue
            }
            content += 1
            guard let lemmaID = resolve(trimmed) else {
                unknown += 1
                continue
            }
            if known.contains(lemmaID) || target.contains(lemmaID) { continue }
            let hsk = lemmaHSK(lemmaID) ?? 99
            if hsk <= level + 1 { continue }
            unknown += 1
        }
        guard content > 0 else { return 0 }
        return Double(unknown) / Double(content)
    }

    public static func shouldRegenerate(unknownFraction: Double) -> Bool {
        unknownFraction > maximumUnknownFraction
    }
}
