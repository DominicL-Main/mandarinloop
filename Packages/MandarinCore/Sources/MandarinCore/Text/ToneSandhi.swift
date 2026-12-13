import Foundation

/// One pinyin syllable with its dictionary tone.
public struct PinyinSyllable: Equatable, Sendable {
    public var text: String
    public var tone: Int?

    public init(text: String, tone: Int?) {
        self.text = text
        self.tone = tone
    }

    /// The syllable without punctuation, e.g. `hǎo?` → `hǎo`.
    public var core: String {
        String(text.filter { !TextClassifier.isPunctuation(String($0)) })
    }
}

/// Tone sandhi used for teaching notes only. Stored pinyin is never changed.
public enum ToneSandhi {

    public struct Annotation: Equatable, Sendable {
        public var syllables: [PinyinSyllable]
        /// Effective tones after sandhi; neutral stays `nil`.
        public var effectiveTones: [Int?]
        public var explanation: String?

        public init(syllables: [PinyinSyllable], effectiveTones: [Int?], explanation: String?) {
            self.syllables = syllables
            self.effectiveTones = effectiveTones
            self.explanation = explanation
        }

        /// Marked pinyin with the effective tones applied, for a "say it like this" hint.
        public var spokenPinyin: String {
            syllables.enumerated().map { index, syllable in
                let effective = index < effectiveTones.count ? effectiveTones[index] : syllable.tone
                let core = syllable.core
                guard let tone = effective, tone != syllable.tone else { return syllable.text }
                let numbered = PinyinFormatter.plain(core) + String(tone)
                return PinyinFormatter.marked(numbered) + String(syllable.text.dropFirst(core.count))
            }.joined(separator: " ")
        }
    }

    /// Split pinyin into syllables on spaces and apostrophes, keeping punctuation.
    public static func syllables(in pinyin: String) -> [PinyinSyllable] {
        let pieces = pinyin
            .replacingOccurrences(of: "'", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
        return pieces.map { piece in
            PinyinSyllable(text: piece, tone: PinyinFormatter.toneNumber(of: piece))
        }
    }

    public static func annotate(_ pinyin: String) -> Annotation {
        let syllables = syllables(in: pinyin)
        var tones = syllables.map(\.tone)
        var notes: [String] = []

        // Third-tone runs: every syllable except the last becomes second tone.
        var index = 0
        while index < tones.count {
            if tones[index] == 3 {
                var end = index
                while end + 1 < tones.count && tones[end + 1] == 3 { end += 1 }
                if end > index {
                    for position in index..<end { tones[position] = 2 }
                    notes.append("Two or more 3rd tones: earlier ones sound like 2nd tone.")
                }
                index = end + 1
            } else {
                index += 1
            }
        }

        // 一 and 不 change tone before a fourth tone.
        for position in syllables.indices {
            let core = syllables[position].core
            let nextTone = position + 1 < tones.count ? syllables[position + 1].tone : nil
            if core == "yī" || core == "一" {
                if nextTone == 4 {
                    tones[position] = 2
                    notes.append("一 before a 4th tone sounds like yí.")
                } else if nextTone != nil {
                    tones[position] = 4
                    notes.append("一 before other tones sounds like yì.")
                }
            }
            if core.lowercased() == "bù" || core == "不" {
                if nextTone == 4 {
                    tones[position] = 2
                    notes.append("不 before a 4th tone sounds like bú.")
                }
            }
        }

        let uniqueNotes = notes.reduce(into: [String]()) { result, note in
            if !result.contains(note) { result.append(note) }
        }
        return Annotation(
            syllables: syllables,
            effectiveTones: tones,
            explanation: uniqueNotes.isEmpty ? nil : uniqueNotes.joined(separator: " ")
        )
    }
}
