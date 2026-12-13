import Foundation

/// A deterministic random number generator (SplitMix64). Tests pass a seed so
/// cloze options are repeatable.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed &+ 0x9E3779B97F4A7C15
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public struct ClozeQuestion: Equatable, Sendable {
    public var lineID: String
    public var prompt: String
    public var answer: Lemma
    public var options: [Lemma]
    public var blankTokenIndex: Int
    /// The same question in pinyin. Empty when the line has no usable pinyin.
    public var pinyinPrompt: String

    public init(
        lineID: String,
        prompt: String,
        answer: Lemma,
        options: [Lemma],
        blankTokenIndex: Int,
        pinyinPrompt: String = ""
    ) {
        self.lineID = lineID
        self.prompt = prompt
        self.answer = answer
        self.options = options
        self.blankTokenIndex = blankTokenIndex
        self.pinyinPrompt = pinyinPrompt
    }

    public var answerIndex: Int {
        options.firstIndex(of: answer) ?? 0
    }
}

public enum ClozeBuilder {

    /// Build one cloze question from a line. Returns `nil` when the line has no
    /// suitable content word.
    public static func build<G: RandomNumberGenerator>(
        line: ClipLine,
        lemmas: [Int: Lemma],
        known: Set<Int> = [],
        rng: inout G
    ) -> ClozeQuestion? {
        let candidates = line.tokens.enumerated().filter { _, token in
            guard let id = token.lemmaID, let lemma = lemmas[id] else { return false }
            return isContentWord(lemma)
        }
        guard let chosen = candidates.randomElement(using: &rng) else { return nil }
        guard let answer = lemmas[chosen.element.lemmaID ?? -1] else { return nil }

        let lineLemmas = Set(line.tokens.compactMap(\.lemmaID))
        let samePOS = lemmas.values.filter { lemma in
            lemma.id != answer.id
                && !lineLemmas.contains(lemma.id)
                && lemma.pos == answer.pos
                && !lemma.isProper
                && !lemma.hanzi.isEmpty
        }
        var pool = samePOS.sorted {
            if abs($0.hsk - answer.hsk) != abs($1.hsk - answer.hsk) {
                return abs($0.hsk - answer.hsk) < abs($1.hsk - answer.hsk)
            }
            return $0.freq < $1.freq
        }

        if pool.count < 3 {
            let fillers = lemmas.values.filter { lemma in
                lemma.id != answer.id && !lineLemmas.contains(lemma.id) && !lemma.isProper
            }.sorted { $0.freq < $1.freq }
            for filler in fillers where !pool.contains(where: { $0.id == filler.id }) {
                pool.append(filler)
                if pool.count >= 6 { break }
            }
        }

        // Prefer seen words for distractors; fall back to the frequency-ranked pool.
        let preferred = pool.filter { known.contains($0.id) }
        let ordered = preferred.isEmpty ? pool : preferred
        let shuffled = ordered.shuffled(using: &rng)
        let distractors = Array(shuffled.prefix(3))
        guard distractors.count == 3 else { return nil }

        var options = distractors
        options.append(answer)
        options.shuffle(using: &rng)

        let prompt = line.tokens.enumerated().map { index, token in
            index == chosen.offset ? "___" : display(token)
        }.joined(separator: chosen.offset == 0 ? "" : spacingFallback(for: line))

        return ClozeQuestion(
            lineID: line.id,
            prompt: prompt,
            answer: answer,
            options: options,
            blankTokenIndex: chosen.offset,
            pinyinPrompt: PinyinCloze.prompt(line: line, blankTokenIndex: chosen.offset)
        )
    }

    static func isContentWord(_ lemma: Lemma) -> Bool {
        guard !lemma.isProper else { return false }
        let excluded: Set<String> = ["particle", "punct", "num", "classifier"]
        return !excluded.contains(lemma.pos) && TextClassifier.isLearnable(lemma.hanzi)
    }

    private static func display(_ token: Token) -> String {
        token.surface
    }

    /// Hanzi subtitles usually have no spaces; Latin text needs them.
    private static func spacingFallback(for line: ClipLine) -> String {
        TextClassifier.containsHanzi(line.hanzi) ? "" : " "
    }
}
