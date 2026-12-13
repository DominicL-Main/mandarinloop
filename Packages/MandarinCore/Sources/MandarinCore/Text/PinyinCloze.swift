import Foundation

/// Builds a cloze prompt from pinyin. A token with no safe pinyin is left out,
/// never replaced by its hanzi.
public enum PinyinCloze {

    /// Replaces one token by position. The Watch quick check and the Unit
    /// checkpoint store a token index.
    public static func prompt(line: ClipLine, blankTokenIndex: Int) -> String {
        let parts = line.tokens.enumerated().map { index, token -> String in
            index == blankTokenIndex ? "___" : StudyText.token(token, script: .pinyin)
        }
        return joined(parts: parts, tokens: line.tokens)
    }

    /// Replaces every token for one lemma. Review cards store a lemma, not a
    /// token position.
    public static func prompt(line: ClipLine, lemmaID: Int) -> String {
        let parts = line.tokens.map { token -> String in
            token.lemmaID == lemmaID ? "___" : StudyText.token(token, script: .pinyin)
        }
        return joined(parts: parts, tokens: line.tokens)
    }

    /// Joins pinyin with spaces and keeps punctuation next to the word before
    /// it, so "wǒ yào ___。" does not gain a space before the full stop.
    private static func joined(parts: [String], tokens: [Token]) -> String {
        var result = ""
        for (part, token) in zip(parts, tokens) where !part.isEmpty {
            let isPunctuation = TextClassifier.isPunctuation(token.surface)
            if result.isEmpty || isPunctuation {
                result += part
            } else {
                result += " " + part
            }
        }
        return result
    }
}
