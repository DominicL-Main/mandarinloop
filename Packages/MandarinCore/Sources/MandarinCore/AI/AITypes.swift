#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

public enum ProviderID: String, Codable, CaseIterable, Sendable, Identifiable {
    case anthropic
    case openAICompatible
    case gemini

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .anthropic: return "Anthropic (Claude)"
        case .openAICompatible: return "OpenAI-compatible"
        case .gemini: return "Google Gemini"
        }
    }

    public var shortName: String {
        switch self {
        case .anthropic: return "Anthropic"
        case .openAICompatible: return "OpenAI-compatible"
        case .gemini: return "Google"
        }
    }

    public var fallbackBaseURL: String {
        switch self {
        case .anthropic: return "https://api.anthropic.com"
        case .openAICompatible: return "https://api.openai.com"
        case .gemini: return "https://generativelanguage.googleapis.com"
        }
    }
}

public struct ChatMessage: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable {
        case user
        case assistant
    }

    public var role: Role
    public var text: String

    public init(role: Role, text: String) {
        self.role = role
        self.text = text
    }
}

public struct ChatRequest: Equatable, Sendable {
    public var system: String
    public var messages: [ChatMessage]
    public var maxTokens: Int
    public var temperature: Double?
    public var wantsJSON: Bool

    public init(
        system: String,
        messages: [ChatMessage],
        maxTokens: Int = 400,
        temperature: Double? = 0.7,
        wantsJSON: Bool = true
    ) {
        self.system = system
        self.messages = messages
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.wantsJSON = wantsJSON
    }
}

public struct ModelInfo: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var displayName: String?

    public init(id: String, displayName: String? = nil) {
        self.id = id
        self.displayName = displayName
    }
}

public struct TokenUsage: Codable, Equatable, Sendable {
    public var input: Int
    public var output: Int

    public init(input: Int = 0, output: Int = 0) {
        self.input = input
        self.output = output
    }

    public var total: Int { input + output }

    public static func + (lhs: TokenUsage, rhs: TokenUsage) -> TokenUsage {
        TokenUsage(input: lhs.input + rhs.input, output: lhs.output + rhs.output)
    }
}

public enum StreamEvent: Equatable, Sendable {
    case text(String)
    case usage(TokenUsage)
    case done
}

public enum ProviderError: Error, Equatable, Sendable {
    case invalidKey
    case rateLimited(retryAfter: Double?)
    case billingOrQuota
    case badRequest(String)
    case server(Int)
    case network
    case cancelled
    case malformed

    public var userMessage: String {
        switch self {
        case .invalidKey:
            return "The provider rejected this key. Check it or replace it in Settings → AI."
        case .rateLimited(let seconds):
            if let seconds = seconds {
                return "Rate limited. Try again in about \(Int(ceil(seconds))) seconds, or use a scripted role-play."
            }
            return "Rate limited. Try again later, or use a scripted role-play."
        case .billingOrQuota:
            return "This key has no remaining quota. Check the provider's billing page."
        case .badRequest(let detail):
            return detail.isEmpty ? "The provider did not accept the request." : detail
        case .server(let status):
            return "The provider had a server problem (\(status)). Try again later."
        case .network:
            return "No connection. AI chat needs a network; scripted role-plays work offline."
        case .cancelled:
            return "Request stopped."
        case .malformed:
            return "The provider sent a reply the app could not read. Try again."
        }
    }
}

public struct ParsedAIResponse: Equatable, Sendable {
    public var text: String
    public var usage: TokenUsage?

    public init(text: String, usage: TokenUsage?) {
        self.text = text
        self.usage = usage
    }
}

/// All request building and response parsing lives here, so it is testable with
/// recorded fixtures and the network client stays thin.
public protocol ProviderCodec: Sendable {
    var id: ProviderID { get }
    func listModelsRequest(baseURL: URL?, apiKey: String) throws -> URLRequest
    func parseModels(_ data: Data) throws -> [ModelInfo]
    func chatRequest(
        _ request: ChatRequest,
        model: String,
        baseURL: URL?,
        apiKey: String,
        stream: Bool
    ) throws -> URLRequest
    func parseStreamLine(_ line: String) -> [StreamEvent]
    func parseNonStreaming(_ data: Data) throws -> ParsedAIResponse
    func mapError(status: Int, body: Data, headers: [String: String]) -> ProviderError
}

public enum ProviderRegistry {
    public static func codec(for provider: ProviderID) -> ProviderCodec {
        switch provider {
        case .anthropic: return AnthropicCodec()
        case .openAICompatible: return OpenAICompatibleCodec()
        case .gemini: return GeminiCodec()
        }
    }

    public static var all: [ProviderCodec] {
        ProviderID.allCases.map(codec(for:))
    }
}
