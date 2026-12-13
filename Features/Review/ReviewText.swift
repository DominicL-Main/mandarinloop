import Foundation
import MandarinCore

/// The text a review card shows on its prompt and answer sides.
struct ReviewFace: Equatable {
    var prompt: String
    var promptIsPinyin: Bool
    var answerPinyin: String
    var answerGloss: String
}

/// One row in the deck browser or the CSV export.
struct ReviewDeckRow: Equatable {
    var front: String
    var back: String
}

/// Resolves review text from content instead of the stored `front` and `back`
/// strings. The stored strings hold hanzi, so pinyin mode never reads them.
enum ReviewText {

    /// The clip line a review card came from. The card stores IDs, not text.
    @MainActor
    static func line(for card: ReviewCard, content: ContentStore) -> ClipLine? {
        guard let clip = content.clip(id: card.clipID),
              let lineID = card.lineID else { return nil }
        return clip.lines.first { $0.id == lineID }
    }

    static func face(
        kind: ReviewCardKind,
        lemma: Lemma?,
        lemmaID: Int?,
        line: ClipLine?,
        storedFront: String,
        storedBack: String,
        script: StudyScript
    ) -> ReviewFace {
        guard script == .pinyin else {
            return ReviewFace(
                prompt: storedFront,
                promptIsPinyin: false,
                answerPinyin: "",
                answerGloss: storedBack
            )
        }

        let pinyin = lemma.map { StudyText.word($0, script: .pinyin) } ?? ""
        let gloss = StudyText.note(lemma?.gloss ?? "", script: .pinyin)

        switch kind {
        case .recognize, .toneID:
            return ReviewFace(prompt: pinyin, promptIsPinyin: true, answerPinyin: "", answerGloss: gloss)
        case .listen:
            return ReviewFace(prompt: "", promptIsPinyin: false, answerPinyin: pinyin, answerGloss: gloss)
        case .produce:
            return ReviewFace(prompt: gloss, promptIsPinyin: false, answerPinyin: pinyin, answerGloss: "")
        case .cloze:
            let prompt: String
            if let line, let lemmaID {
                prompt = PinyinCloze.prompt(line: line, lemmaID: lemmaID)
            } else {
                prompt = ""
            }
            // A stale line may no longer hold the card's lemma. Show only the
            // blank then, so the sentence cannot give the answer away.
            let shown = prompt.contains("___") ? prompt : "___"
            return ReviewFace(
                prompt: shown,
                promptIsPinyin: true,
                answerPinyin: pinyin,
                answerGloss: gloss
            )
        }
    }

    static func deckRow(
        kind: ReviewCardKind,
        lemma: Lemma?,
        lemmaID: Int?,
        line: ClipLine?,
        storedFront: String,
        storedBack: String,
        script: StudyScript
    ) -> ReviewDeckRow {
        guard script == .pinyin else {
            return ReviewDeckRow(front: storedFront, back: storedBack)
        }

        let face = face(
            kind: kind,
            lemma: lemma,
            lemmaID: lemmaID,
            line: line,
            storedFront: storedFront,
            storedBack: storedBack,
            script: script
        )
        let front = kind == .listen && face.prompt.isEmpty ? "Listen" : face.prompt
        let back = [face.answerPinyin, face.answerGloss]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return ReviewDeckRow(front: front, back: back)
    }
}
