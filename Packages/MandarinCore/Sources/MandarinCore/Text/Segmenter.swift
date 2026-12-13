import Foundation

/// Segmentation is abstract so core tests never need `NaturalLanguage`.
public protocol TextSegmenting: Sendable {
    func segments(of text: String) -> [String]
}

/// Splits on punctuation and whitespace. Intended for tests and as a fallback.
public struct SimpleSegmenter: TextSegmenting {
    public init() {}

    public func segments(of text: String) -> [String] {
        var result: [String] = []
        var current = ""
        for character in text {
            let piece = String(character)
            if TextClassifier.isPunctuation(piece) || character.isWhitespace {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            } else {
                current += piece
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}

/// Longest-match segmentation against a known word list. Unknown runs become
/// single characters, which keeps matching honest instead of inventing words.
public struct LexiconSegmenter: TextSegmenting {
    public var lexicon: [String]
    private let maximumLength: Int

    public init(lexicon: [String]) {
        let cleaned = lexicon.filter { !$0.isEmpty }
        self.lexicon = Array(Set(cleaned)).sorted { $0.count > $1.count }
        self.maximumLength = cleaned.map(\.count).max() ?? 1
    }

    public func segments(of text: String) -> [String] {
        let characters = Array(text)
        var result: [String] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if TextClassifier.isPunctuation(String(character)) || character.isWhitespace {
                index += 1
                continue
            }
            var matched: String?
            var length = min(maximumLength, characters.count - index)
            while length > 0 {
                let candidate = String(characters[index..<(index + length)])
                if lexicon.contains(candidate) {
                    matched = candidate
                    break
                }
                length -= 1
            }
            if let match = matched {
                result.append(match)
                index += match.count
            } else {
                result.append(String(character))
                index += 1
            }
        }
        return result
    }
}
