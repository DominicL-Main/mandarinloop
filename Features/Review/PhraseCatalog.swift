import Foundation
import MandarinCore

extension PhraseSourceKind {
    var symbol: String {
        switch self {
        case .watchAll: return "play.rectangle"
        case .watchSaved: return "heart"
        case .watchWatched: return "eye"
        case .lessons: return "book"
        case .rolePlays: return "bubble.left.and.bubble.right"
        case .deckWords: return "rectangle.on.rectangle.angled"
        }
    }
}

/// Builds phrase decks from the content the learner already has: clips, saved
/// and watched clips, Learn lessons, role-plays and words in the word deck.
/// Phrases are full lines and are deduplicated by their simplified Hanzi text.
@MainActor
enum PhraseCatalog {
    static func merged(_ sources: [PhraseSourceKind], environment: AppEnvironment) -> [StudyPhrase] {
        let selected = Set(sources)
        var seen = Set<String>()
        var result: [StudyPhrase] = []
        for source in PhraseSourceKind.allCases where selected.contains(source) {
            for phrase in phrases(for: source, environment: environment) where seen.insert(phrase.id).inserted {
                result.append(phrase)
            }
        }
        return result
    }

    static func counts(environment: AppEnvironment) -> [PhraseSourceKind: Int] {
        var result: [PhraseSourceKind: Int] = [:]
        for source in PhraseSourceKind.allCases {
            result[source] = phrases(for: source, environment: environment).count
        }
        return result
    }

    static func phrases(for source: PhraseSourceKind, environment: AppEnvironment) -> [StudyPhrase] {
        let content = environment.content
        switch source {
        case .watchAll:
            return dedupe(content.clips.flatMap { clip in
                clip.lines.compactMap { line in
                    phrase(from: line, clip: clip, sourceTitle: "Watch · \(clip.title)")
                }
            })

        case .watchSaved:
            let saved = environment.savedClipIDs
            return dedupe(content.clips.filter { saved.contains($0.id) }.flatMap { clip in
                clip.lines.compactMap { line in
                    phrase(from: line, clip: clip, sourceTitle: "Saved · \(clip.title)")
                }
            })

        case .watchWatched:
            let watched = Set(content.clips.map(\.id).filter { environment.userData.watchedCount(clipID: $0) > 0 })
            return dedupe(content.clips.filter { watched.contains($0.id) }.flatMap { clip in
                clip.lines.compactMap { line in
                    phrase(from: line, clip: clip, sourceTitle: "Watched · \(clip.title)")
                }
            })

        case .lessons:
            return lessonPhrases(environment: environment)

        case .rolePlays:
            var result: [StudyPhrase] = []
            for rolePlay in content.rolePlays {
                let sourceTitle = "Role-play · \(rolePlay.title)"
                for key in rolePlay.nodes.keys.sorted() {
                    guard let npc = rolePlay.nodes[key]?.npc else { continue }
                    if let built = standalonePhrase(
                        hanzi: npc.hanzi,
                        pinyin: npc.pinyin,
                        english: npc.en,
                        sourceTitle: sourceTitle,
                        content: content
                    ) {
                        result.append(built)
                    }
                }
            }
            return dedupe(result)

        case .deckWords:
            let deckWordIDs = Set(environment.userData.deckCards().compactMap(\.lemmaID))
            guard !deckWordIDs.isEmpty else { return [] }
            var result: [StudyPhrase] = []
            for clip in content.clips {
                for line in clip.lines {
                    let containsDeckWord = line.tokens.contains { token in
                        guard let lemmaID = token.lemmaID else { return false }
                        return deckWordIDs.contains(lemmaID)
                    }
                    guard containsDeckWord,
                          let built = phrase(from: line, clip: clip, sourceTitle: "Deck · \(clip.title)") else { continue }
                    result.append(built)
                }
            }
            return dedupe(result)
        }
    }

    // MARK: - Builders

    private static func lessonPhrases(environment: AppEnvironment) -> [StudyPhrase] {
        let content = environment.content
        var result: [StudyPhrase] = []
        for lesson in content.lessons {
            let sourceTitle = "Learn · \(lesson.title)"
            for step in lesson.steps {
                if let clipID = step.clipID, let clip = content.clip(id: clipID) {
                    for line in clip.lines {
                        if let built = phrase(from: line, clip: clip, sourceTitle: sourceTitle) {
                            result.append(built)
                        }
                    }
                }

                switch step.type {
                case "listenMatch":
                    guard let hanzi = step.payload["audioText"]?.stringValue else { continue }
                    let options = (step.payload["options"]?.arrayValue ?? []).compactMap(\.stringValue)
                    let answer = step.payload["answer"]?.intValue ?? 0
                    guard options.indices.contains(answer) else { continue }
                    if let built = standalonePhrase(
                        hanzi: hanzi,
                        pinyin: "",
                        english: options[answer],
                        sourceTitle: sourceTitle,
                        content: content
                    ) {
                        result.append(built)
                    }

                case "speakRepeat":
                    guard let text = step.payload["text"]?.stringValue else { continue }
                    if let built = standalonePhrase(
                        hanzi: text,
                        pinyin: step.payload["pinyin"]?.stringValue ?? "",
                        english: "",
                        sourceTitle: sourceTitle,
                        content: content
                    ) {
                        result.append(built)
                    }

                case "chunkCard":
                    guard let chunk = step.payload["chunk"]?.objectValue,
                          let hanzi = chunk["hanzi"]?.stringValue else { continue }
                    if let built = standalonePhrase(
                        hanzi: hanzi,
                        pinyin: chunk["pinyin"]?.stringValue ?? "",
                        english: chunk["en"]?.stringValue ?? "",
                        sourceTitle: sourceTitle,
                        content: content
                    ) {
                        result.append(built)
                    }

                case "buildSentence":
                    let rawParts = step.payload["answer"]?.arrayValue ?? step.payload["tiles"]?.arrayValue ?? []
                    let parts: [String] = rawParts.compactMap(\.stringValue)
                    guard !parts.isEmpty else { continue }
                    if let built = standalonePhrase(
                        hanzi: parts.joined(),
                        pinyin: "",
                        english: "",
                        sourceTitle: sourceTitle,
                        content: content
                    ) {
                        result.append(built)
                    }

                default:
                    break
                }
            }
        }
        return dedupe(result)
    }

    private static func phrase(from line: ClipLine, clip: Clip, sourceTitle: String) -> StudyPhrase? {
        let hanzi = line.hanzi.trimmingCharacters(in: .whitespacesAndNewlines)
        let english = line.en.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = PhraseAnswerChecker.normalizeChinese(hanzi)
        guard !normalized.isEmpty, !english.isEmpty else { return nil }
        return StudyPhrase(
            id: "p_\(normalized)",
            hanzi: hanzi,
            pinyin: line.pinyin,
            english: english,
            sourceTitle: sourceTitle,
            clipID: clip.id,
            lineID: line.id
        )
    }

    private static func standalonePhrase(
        hanzi: String,
        pinyin: String,
        english: String,
        sourceTitle: String,
        content: ContentStore
    ) -> StudyPhrase? {
        let trimmedHanzi = hanzi.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = PhraseAnswerChecker.normalizeChinese(trimmedHanzi)
        guard !normalized.isEmpty else { return nil }

        if let match = matchingLine(hanzi: trimmedHanzi, content: content),
           let built = phrase(from: match.1, clip: match.0, sourceTitle: sourceTitle) {
            return built
        }

        let trimmedEnglish = english.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEnglish.isEmpty else { return nil }
        let trimmedPinyin = pinyin.trimmingCharacters(in: .whitespacesAndNewlines)
        let safePinyin = trimmedPinyin.isEmpty || TextClassifier.containsHanzi(trimmedPinyin)
            ? inferredPinyin(for: trimmedHanzi, content: content)
            : trimmedPinyin
        return StudyPhrase(
            id: "p_\(normalized)",
            hanzi: trimmedHanzi,
            pinyin: safePinyin,
            english: trimmedEnglish,
            sourceTitle: sourceTitle
        )
    }

    /// Builds tone-marked pinyin from the lemma list when a lesson step does
    /// not store pinyin. Unknown characters are skipped so a phrase can never
    /// leak Hanzi into a pinyin field in Listen and speak mode.
    private static func inferredPinyin(for hanzi: String, content: ContentStore) -> String {
        let entries = content.lemmas.compactMap { lemma -> (word: String, pinyin: String)? in
            guard !lemma.pinyin.isEmpty, !TextClassifier.containsHanzi(lemma.pinyin) else { return nil }
            return (word: lemma.hanzi, pinyin: lemma.pinyin)
        }.sorted { $0.word.count > $1.word.count }
        let characters = Array(hanzi)
        var parts: [String] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            let piece = String(character)
            if character.isWhitespace {
                index += 1
                continue
            }
            if TextClassifier.isPunctuation(piece) {
                if parts.isEmpty {
                    parts.append(piece)
                } else {
                    parts[parts.count - 1] += piece
                }
                index += 1
                continue
            }
            var matched: (length: Int, pinyin: String)?
            for entry in entries where entry.word.count <= characters.count - index {
                let end = index + entry.word.count
                if String(characters[index..<end]) == entry.word {
                    matched = (length: end - index, pinyin: entry.pinyin)
                    break
                }
            }
            if let matched = matched {
                parts.append(matched.pinyin)
                index += matched.length
            } else {
                index += 1
            }
        }
        return parts.joined(separator: " ")
    }

    private static func matchingLine(hanzi: String, content: ContentStore) -> (Clip, ClipLine)? {
        let target = PhraseAnswerChecker.normalizeChinese(hanzi)
        guard !target.isEmpty else { return nil }
        for clip in content.clips {
            if let line = clip.lines.first(where: { PhraseAnswerChecker.normalizeChinese($0.hanzi) == target }) {
                return (clip, line)
            }
        }
        return nil
    }

    private static func dedupe(_ phrases: [StudyPhrase]) -> [StudyPhrase] {
        var seen = Set<String>()
        return phrases.filter { seen.insert($0.id).inserted }
    }
}
