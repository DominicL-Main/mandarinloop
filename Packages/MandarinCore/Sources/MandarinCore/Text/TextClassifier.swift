import Foundation

/// Character-level tests used by the feed, cloze builder and validators.
/// Kept here so it can be tested without `NaturalLanguage`.
public enum TextClassifier {

    public static func isHanzi(_ text: String) -> Bool {
        let scalars = text.unicodeScalars
        guard !scalars.isEmpty else { return false }
        return scalars.allSatisfy { isHanziScalar($0) }
    }

    public static func containsHanzi(_ text: String) -> Bool {
        text.unicodeScalars.contains { isHanziScalar($0) }
    }

    /// True when the whole string is punctuation or whitespace (never a learnable token).
    public static func isPunctuation(_ text: String) -> Bool {
        let scalars = text.unicodeScalars
        guard !scalars.isEmpty else { return true }
        for scalar in scalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) { continue }
            if CharacterSet.punctuationCharacters.contains(scalar) { continue }
            if CharacterSet.symbols.contains(scalar) { continue }
            if (0x3000...0x303F).contains(scalar.value) { continue }   // CJK symbols and punctuation
            if (0xFF01...0xFF65).contains(scalar.value) { continue }   // full-width forms
            if scalar.value == 0x2026 || scalar.value == 0x2014 || scalar.value == 0x201C
                || scalar.value == 0x201D || scalar.value == 0x2018 || scalar.value == 0x2019 {
                continue
            }
            return false
        }
        return true
    }

    /// True when the token can be learned and carded (hanzi, not punctuation, not a number).
    public static func isLearnable(_ text: String) -> Bool {
        !text.isEmpty && !isPunctuation(text) && containsHanzi(text)
    }

    private static func isHanziScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3400...0x4DBF,     // CJK extension A
             0x4E00...0x9FFF,     // CJK unified ideographs
             0xF900...0xFAFF,     // CJK compatibility ideographs
             0x20000...0x2FA1F:   // CJK extensions B–F
            return true
        default:
            return false
        }
    }
}
