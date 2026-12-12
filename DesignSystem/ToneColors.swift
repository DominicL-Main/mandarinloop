import SwiftUI

/// Tone colors. Never the only signal: pinyin diacritics are always shown too.
enum ToneColors {
    static let tone1 = Color("Tone1")
    static let tone2 = Color("Tone2")
    static let tone3 = Color("Tone3")
    static let tone4 = Color("Tone4")
    static let neutral = Color("ToneNeutral")

    static func color(forTone tone: Int?) -> Color {
        switch tone {
        case 1: return tone1
        case 2: return tone2
        case 3: return tone3
        case 4: return tone4
        default: return neutral
        }
    }

    /// Colors a pinyin syllable by the tone mark it carries.
    static func color(forPinyin pinyin: String) -> Color {
        color(forTone: toneNumber(in: pinyin))
    }

    /// Extracts the first tone number from marked pinyin without a dictionary.
    static func toneNumber(in pinyin: String) -> Int? {
        let table: [Character: Int] = [
            "ā": 1, "ē": 1, "ī": 1, "ō": 1, "ū": 1, "ǖ": 1,
            "á": 2, "é": 2, "í": 2, "ó": 2, "ú": 2, "ǘ": 2,
            "ǎ": 3, "ě": 3, "ǐ": 3, "ǒ": 3, "ǔ": 3, "ǚ": 3,
            "à": 4, "è": 4, "ì": 4, "ò": 4, "ù": 4, "ǜ": 4,
        ]
        for character in pinyin.lowercased() {
            if let tone = table[character] { return tone }
        }
        return nil
    }
}
