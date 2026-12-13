import Foundation

public struct PromptContext: Equatable, Sendable {
    public var scenarioTitle: String
    public var npcRole: String
    public var level: Int
    public var traditionalCharacters: Bool
    public var allowedWords: [String]
    public var targetWords: [String]

    public init(
        scenarioTitle: String,
        npcRole: String = "",
        level: Int = 1,
        traditionalCharacters: Bool = false,
        allowedWords: [String] = [],
        targetWords: [String] = []
    ) {
        self.scenarioTitle = scenarioTitle
        self.npcRole = npcRole
        self.level = level
        self.traditionalCharacters = traditionalCharacters
        self.allowedWords = allowedWords
        self.targetWords = targetWords
    }
}

public enum PromptBuilder {
    public static let outputSchema = """
    {"reply_hanzi":"","translation_en":"","corrections":[{"original":"","better":"","why":""}],"new_words":[""]}
    """

    public static func systemPrompt(_ context: PromptContext, maximumVocabulary: Int = 300) -> String {
        let allowed = context.allowedWords
            .filter { !$0.isEmpty }
            .prefix(max(10, maximumVocabulary))
            .joined(separator: "、")
        let targets = context.targetWords.filter { !$0.isEmpty }.prefix(8).joined(separator: "、")
        let charset = context.traditionalCharacters ? "Traditional" : "Simplified"
        let level = min(max(context.level, 1), 6)

        return """
        You are a friendly Mandarin conversation partner role-playing: \(context.scenarioTitle).
        Your character: \(context.npcRole.isEmpty ? "a patient local friend" : context.npcRole).
        Learner level: HSK \(level). Use \(charset) Chinese characters.
        Prefer this vocabulary: \(allowed.isEmpty ? "the most frequent everyday words" : allowed)
        Practice these words naturally (use at most 1–2): \(targets.isEmpty ? "no specific targets" : targets)
        Rules:
        - Reply in Mandarin only, 1–2 short sentences, natural spoken style.
        - Use mostly the preferred vocabulary; introduce at most 2 new words.
        - Stay in character. Do not explain grammar inside the reply.
        - If the learner's last message had a mistake, add one gentle fix to "corrections"; otherwise leave it empty.
        - Never write pinyin. The app adds pinyin itself.
        - Output ONLY valid JSON, no markdown, exactly this shape:
        \(outputSchema)
        """
    }

    public static func feedbackPrompt(sessionSummary: String, level: Int) -> String {
        """
        You are a kind Mandarin tutor. The learner just finished a short role-play at HSK \(level).
        Session: \(sessionSummary)
        Give at most three specific corrections and one thing to practise next.
        Reply in English, in plain text, no markdown, under 120 words.
        """
    }

    /// Trims older turns so the model never gets an unbounded context.
    public static func contextMessages(_ messages: [ChatMessage], maximum: Int = 8) -> [ChatMessage] {
        guard maximum > 0 else { return [] }
        return Array(messages.suffix(maximum))
    }
}
