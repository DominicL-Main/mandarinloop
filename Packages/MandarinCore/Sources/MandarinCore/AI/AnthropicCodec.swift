#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

/// Anthropic Messages API. The API version is pinned in one place and must be
/// checked against the provider's current docs before a release.
public struct AnthropicCodec: ProviderCodec {
    public static let apiVersion = "2023-06-01"   // [VERIFY] current value before shipping
    public let id = ProviderID.anthropic

    public init() {}

    public func listModelsRequest(baseURL: URL?, apiKey: String) throws -> URLRequest {
        let url = ProviderHTTP.endpoint(base: baseURL, fallback: id.fallbackBaseURL, path: "v1/models")
        let headers = [
            "x-api-key": apiKey,
            "anthropic-version": Self.apiVersion,
            "accept": "application/json",
        ]
        return try ProviderHTTP.request(url: url, method: "GET", headers: headers)
    }

    public func parseModels(_ data: Data) throws -> [ModelInfo] {
        guard let object = AIJSON.object(data) else { throw ProviderError.malformed }
        if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
            throw ProviderError.badRequest(message)
        }
        return AIJSON.array(object["data"]).compactMap { entry in
            guard let modelID = AIJSON.string(entry["id"]) else { return nil }
            return ModelInfo(id: modelID, displayName: AIJSON.string(entry["display_name"]))
        }
    }

    public func chatRequest(
        _ request: ChatRequest,
        model: String,
        baseURL: URL?,
        apiKey: String,
        stream: Bool
    ) throws -> URLRequest {
        let url = ProviderHTTP.endpoint(base: baseURL, fallback: id.fallbackBaseURL, path: "v1/messages")
        let headers = [
            "x-api-key": apiKey,
            "anthropic-version": Self.apiVersion,
            "content-type": "application/json",
            "accept": stream ? "text/event-stream" : "application/json",
        ]
        var body: [String: Any] = [
            "model": model,
            "max_tokens": max(1, min(request.maxTokens, 8192)),
            "system": request.system,
            "messages": request.messages.map { message in
                ["role": message.role.rawValue, "content": message.text]
            },
            "stream": stream,
        ]
        if let temperature = request.temperature {
            body["temperature"] = min(max(temperature, 0), 1)
        }
        let data = try JSONSerialization.data(withJSONObject: body, options: [])
        return try ProviderHTTP.request(url: url, headers: headers, body: data)
    }

    public func parseStreamLine(_ line: String) -> [StreamEvent] {
        guard let payload = AIJSON.ssePayload(from: line),
              payload != "[DONE]",
              let data = payload.data(using: .utf8),
              let object = AIJSON.object(data) else { return [] }
        let type = AIJSON.string(object["type"]) ?? ""

        switch type {
        case "message_start":
            let message = AIJSON.dictionary(object["message"])
            let usage = AIJSON.dictionary(message["usage"])
            // message_start reports a placeholder output count; output usage
            // arrives later in message_delta. Count input only here.
            if let tokens = AIJSON.usage(input: usage["input_tokens"], output: nil) {
                return [.usage(tokens)]
            }
            return []

        case "content_block_delta":
            let delta = AIJSON.dictionary(object["delta"])
            if AIJSON.string(delta["type"]) == "text_delta", let text = AIJSON.string(delta["text"]), !text.isEmpty {
                return [.text(text)]
            }
            return []

        case "message_delta":
            let usage = AIJSON.dictionary(object["usage"])
            if let tokens = AIJSON.usage(input: nil, output: usage["output_tokens"]) {
                return [.usage(tokens)]
            }
            return []

        case "message_stop":
            return [.done]

        case "error":
            return []

        default:
            return []
        }
    }

    public func parseNonStreaming(_ data: Data) throws -> ParsedAIResponse {
        guard let object = AIJSON.object(data) else { throw ProviderError.malformed }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.badRequest(AIJSON.string(error["message"]) ?? "")
        }
        let content = AIJSON.array(object["content"])
        let text = content.compactMap { AIJSON.string($0["text"]) }.joined()
        let usage = AIJSON.dictionary(object["usage"])
        let tokens = AIJSON.usage(input: usage["input_tokens"], output: usage["output_tokens"])
        guard !text.isEmpty else { throw ProviderError.malformed }
        return ParsedAIResponse(text: text, usage: tokens)
    }

    public func mapError(status: Int, body: Data, headers: [String: String]) -> ProviderError {
        switch status {
        case 401, 403:
            return .invalidKey
        case 402:
            return .billingOrQuota
        case 429:
            return .rateLimited(retryAfter: ProviderHTTP.retryAfter(headers))
        case 400...499:
            return .badRequest(AIJSON.errorMessage(from: body))
        case 500...599:
            return .server(status)
        default:
            return .badRequest(AIJSON.errorMessage(from: body))
        }
    }
}
