import Foundation

/// Picks the text for a learning surface. In pinyin mode the helpers never
/// fall back to hanzi: a missing pinyin value returns an empty string, so the
/// view can hide the line instead of leaking a character.
public enum StudyText {

    public static func word(
        _ lemma: Lemma,
        script: StudyScript,
        traditional: Bool = false
    ) -> String {
        switch script {
        case .hanzi:
            return traditional ? lemma.hanziTrad : lemma.hanzi
        case .pinyin:
            return safePinyin(lemma.pinyin)
        }
    }

    public static func line(
        _ line: ClipLine,
        script: StudyScript,
        traditional: Bool = false
    ) -> String {
        switch script {
        case .hanzi:
            return traditional ? line.hanziTrad : line.hanzi
        case .pinyin:
            return safePinyin(line.pinyin)
        }
    }

    public static func token(
        _ token: Token,
        script: StudyScript,
        traditional: Bool = false
    ) -> String {
        switch script {
        case .hanzi:
            return traditional ? token.surfaceTrad : token.surface
        case .pinyin:
            if TextClassifier.isPunctuation(token.surface) {
                return token.surface
            }
            return safePinyin(token.pinyin)
        }
    }

    /// A note can mix English, pinyin and hanzi. In pinyin mode a note that
    /// still contains a character is hidden until the content is cleaned.
    public static func note(_ note: String, script: StudyScript) -> String {
        switch script {
        case .hanzi:
            return note
        case .pinyin:
            return safePinyin(note)
        }
    }

    /// A pinyin field must not carry a character. A bad content pack gets an
    /// empty string, so the view hides the line instead of leaking hanzi.
    private static func safePinyin(_ value: String) -> String {
        TextClassifier.containsHanzi(value) ? "" : value
    }
}
