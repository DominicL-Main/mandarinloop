import Foundation

public struct AIPolicy: Equatable, Sendable {
    public var maximumTurnsPerSession: Int
    public var maximumOutputTokens: Int
    public var dailyTokenCap: Int?

    public init(maximumTurnsPerSession: Int = 20, maximumOutputTokens: Int = 400, dailyTokenCap: Int? = nil) {
        self.maximumTurnsPerSession = maximumTurnsPerSession
        self.maximumOutputTokens = maximumOutputTokens
        self.dailyTokenCap = dailyTokenCap
    }

    public static let standard = AIPolicy()
}

public enum AIPolicyResult: Equatable, Sendable {
    case allowed
    case turnLimitReached
    case dailyTokenLimitReached
}

public enum AIRequestPolicy {
    public static func evaluate(
        turnsUsed: Int,
        tokensUsedToday: Int,
        policy: AIPolicy
    ) -> AIPolicyResult {
        if turnsUsed >= policy.maximumTurnsPerSession { return .turnLimitReached }
        if let cap = policy.dailyTokenCap, cap > 0, tokensUsedToday >= cap {
            return .dailyTokenLimitReached
        }
        return .allowed
    }

    public static func remainingTokens(tokensUsedToday: Int, cap: Int?) -> Int? {
        guard let cap = cap else { return nil }
        return max(0, cap - tokensUsedToday)
    }

    public static func total(_ usage: [TokenUsage]) -> TokenUsage {
        usage.reduce(TokenUsage(), +)
    }
}

public enum Redactor {
    public static let replacement = "[REDACTED]"

    /// Removes known key formats, bearer tokens, and any explicit secret values.
    public static func redact(_ text: String, secrets: [String] = []) -> String {
        var result = text
        for secret in secrets where secret.count >= 4 {
            result = result.replacingOccurrences(of: secret, with: replacement)
        }
        result = replace(result, pattern: #"sk-[A-Za-z0-9_\-]{8,}"#)
        result = replace(result, pattern: #"AIza[0-9A-Za-z_\-]{20,}"#)
        result = replace(result, pattern: #"(?i)bearer\s+[A-Za-z0-9._\-]+"#, template: "Bearer \(replacement)")
        result = replace(result, pattern: #"(?i)(api[_-]?key|token|secret)\s*[:=]\s*[^\s,&"}]+"#, template: "$1=\(replacement)")
        return result
    }

    public static func redactURL(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return redact(url.absoluteString)
        }
        if let items = components.queryItems {
            var redacted: [URLQueryItem] = []
            for item in items {
                let name = item.name.lowercased()
                if name.contains("key") || name.contains("token") || name.contains("secret") {
                    redacted.append(URLQueryItem(name: item.name, value: replacement))
                } else {
                    redacted.append(item)
                }
            }
            components.queryItems = redacted
        }
        return redact(components.string ?? url.absoluteString)
    }

    public static func redactHeaders(_ headers: [String: String]) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in headers {
            let lowered = key.lowercased()
            if lowered.contains("authorization") || lowered.contains("key") || lowered.contains("token") {
                result[key] = replacement
            } else {
                result[key] = value
            }
        }
        return result
    }

    private static func replace(_ text: String, pattern: String, template: String = replacement) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: []) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return expression.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}
