import Foundation

/// Converts between numbered pinyin (`ni3 hao3`), tone-marked pinyin (`nǐ hǎo`) and
/// toneless search keys (`nihao`).
///
/// Mark placement follows the standard rules:
/// an `a` or `e` takes the mark; in `ou` the `o` takes it; otherwise the last vowel takes it.
public enum PinyinFormatter {

    // MARK: - Tables

    private static let markedVowels: [Character: [Character]] = [
        "a": ["ā", "á", "ǎ", "à"],
        "e": ["ē", "é", "ě", "è"],
        "i": ["ī", "í", "ǐ", "ì"],
        "o": ["ō", "ó", "ǒ", "ò"],
        "u": ["ū", "ú", "ǔ", "ù"],
        "ü": ["ǖ", "ǘ", "ǚ", "ǜ"],
    ]

    private static let markedToBase: [Character: (base: Character, tone: Int)] = {
        var table: [Character: (base: Character, tone: Int)] = [:]
        for (base, marks) in markedVowels {
            for (index, mark) in marks.enumerated() {
                table[mark] = (base, index + 1)
                let upperMarked = String(mark).uppercased()
                let upperBase = String(base).uppercased()
                if upperMarked.count == 1, upperBase.count == 1, let first = upperMarked.first {
                    table[first] = (Character(upperBase), index + 1)
                }
            }
        }
        return table
    }()

    private static let vowelLetters: Set<Character> = ["a", "e", "i", "o", "u", "ü"]

    // MARK: - Public API

    /// Tone-marked pinyin from numbered (or already marked) pinyin.
    /// Neutral syllables (`5` or no digit) get no mark.
    public static func marked(_ input: String) -> String {
        var source = normalizeUmlaut(input)
        if source.contains(where: { markedToBase[$0] != nil }) {
            source = numbered(source)
        }

        var output = ""
        var buffer: [Character] = []
        for character in source {
            if let digit = character.wholeNumberValue, (1...5).contains(digit) {
                if buffer.isEmpty {
                    output.append(character)
                } else {
                    output += applyMark(to: String(buffer), tone: digit)
                    buffer.removeAll()
                }
            } else if character == " " || character == "'" || character == "-" {
                if !buffer.isEmpty {
                    output += applyMark(to: String(buffer), tone: 0)
                    buffer.removeAll()
                }
                output.append(character)
            } else {
                buffer.append(character)
            }
        }
        if !buffer.isEmpty {
            output += applyMark(to: String(buffer), tone: 0)
        }
        return output
    }

    /// Numbered pinyin from tone-marked pinyin. A syllable without a mark becomes tone `5`.
    ///
    /// Splitting needs a boundary: spaces, apostrophes and hyphens separate syllables.
    /// Run-together input such as `shenme` is treated as one syllable.
    public static func numbered(_ input: String) -> String {
        let source = normalizeUmlaut(input)
        var output = ""
        var buffer: [Character] = []
        for character in source {
            let isBoundary = character == " " || character == "'" || character == "-"
            let isDigit = character.isNumber
            if isBoundary {
                output += numberedSyllable(String(buffer))
                buffer.removeAll()
                output.append(character)
            } else if isDigit {
                // Already numbered: keep the written syllable and its digit.
                output += String(buffer)
                buffer.removeAll()
                output.append(character)
            } else {
                buffer.append(character)
            }
        }
        output += numberedSyllable(String(buffer))
        return output
    }

    /// Toneless ASCII key for search: `nǐ hǎo` → `nihao`, `nǚ` → `nv`, `xī'ān` → `xian`.
    /// Tones, spaces, apostrophes, digits and punctuation are dropped.
    public static func plain(_ input: String) -> String {
        let source = normalizeUmlaut(input).lowercased()
        var output = ""
        for character in source {
            if let entry = markedToBase[character] {
                output.append(entry.base == "ü" ? "v" : entry.base)
            } else if character == "ü" {
                output.append("v")
            } else if character.isLetter {
                output.append(character)
            }
        }
        return output
    }

    /// The tone number of a single marked syllable, or `nil` when it has no mark.
    public static func toneNumber(of syllable: String) -> Int? {
        for character in normalizeUmlaut(syllable) {
            if let entry = markedToBase[character] {
                return entry.tone
            }
        }
        return nil
    }

    // MARK: - Helpers

    private static func normalizeUmlaut(_ input: String) -> String {
        input
            .replacingOccurrences(of: "u:", with: "ü")
            .replacingOccurrences(of: "U:", with: "Ü")
            .replacingOccurrences(of: "v", with: "ü")
            .replacingOccurrences(of: "V", with: "Ü")
    }

    private static func numberedSyllable(_ syllable: String) -> String {
        guard !syllable.isEmpty else { return "" }
        var tone = 0
        var baseCharacters: [Character] = []
        for character in syllable {
            if let entry = markedToBase[character] {
                tone = entry.tone
                baseCharacters.append(entry.base)
            } else {
                baseCharacters.append(character)
            }
        }
        let base = String(baseCharacters)
        return base + String(tone == 0 ? 5 : tone)
    }

    private static func applyMark(to syllable: String, tone: Int) -> String {
        guard (1...4).contains(tone), !syllable.isEmpty else { return syllable }
        var characters = Array(syllable)
        let lowered: [Character] = characters.map { character in
            let lower = String(character).lowercased()
            return lower.count == 1 ? Character(lower) : character
        }
        guard let index = markIndex(in: lowered) else { return syllable }
        guard let marks = markedVowels[lowered[index]] else { return syllable }

        var mark = marks[tone - 1]
        let original = characters[index]
        if original.isLetter, String(original) == String(original).uppercased(), String(original) != String(original).lowercased() {
            let upper = String(mark).uppercased()
            if upper.count == 1, let first = upper.first {
                mark = first
            }
        }
        characters[index] = mark
        return String(characters)
    }

    private static func markIndex(in characters: [Character]) -> Int? {
        if let index = characters.firstIndex(of: "a") { return index }
        if let index = characters.firstIndex(of: "e") { return index }
        if let index = characters.firstIndex(of: "o"),
           index + 1 < characters.count,
           characters[index + 1] == "u" {
            return index
        }
        var lastVowel: Int?
        for (index, character) in characters.enumerated() where vowelLetters.contains(character) {
            lastVowel = index
        }
        return lastVowel
    }
}
