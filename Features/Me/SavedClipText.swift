import Foundation
import MandarinCore

/// The text one saved clip row shows.
struct SavedClipText: Equatable {
    var title: String
    var meta: String
    var line: String
    var english: String
}

/// Resolves saved clip text from content. Pinyin mode never shows a Chinese
/// character, so a title or line with no safe pinyin comes back empty and the
/// view hides it.
enum SavedClipDisplay {
    static func text(for clip: Clip, script: StudyScript) -> SavedClipText {
        let first = clip.lines.first
        let topic = StudyText.note(clip.topic, script: script)
        let meta = ["HSK \(clip.level)", topic, "\(clip.lines.count) lines"]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return SavedClipText(
            title: StudyText.note(clip.title, script: script),
            meta: meta,
            line: first.map { StudyText.line($0, script: script) } ?? "",
            english: first.map { StudyText.note($0.en, script: script) } ?? ""
        )
    }
}
