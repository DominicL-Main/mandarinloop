#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

/// Works with OpenAI, OpenRouter and any compatible HTTPS endpoint. The base
/// URL is user-editable; `/v1` is not duplicated if the user included it.
public struct OpenAICompatibleCodec: ProviderCodec {
    public let id = ProviderID.openAICompatible
    /// Force the `max_tokens` spelling. `nil` lets the codec choose from the model.
    public let useMaxCompletionTokens: Bool?

    public init(useMaxCompletionTokens: Bool? = nil) {
        self.useMaxCompletionTokens = useMaxCompletionTokens
    }

    public func listModelsRequest(baseURL: URL?, apiKey: String) throws -> URLRequest {
        let url = ProviderHTTP.endpoint(base: baseURL, fallback: id.fallbackBaseURL, path: "v1/models")
        let headers = [
            "Authorization": "Bearer \(apiKey)",
            "accept": "application/json",
        ]
        return try ProviderHTTP.request(url: url, method: "GET", headers: headers)
    }

    public func parseModels(_ data: Data) throws -> [ModelInfo] {
        guard let object = AIJSON.object(data) else { throw ProviderError.malformed }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.badRequest(AIJSON.string(error["message"]) ?? "")
        }
        return AIJSON.array(object["data"]).compactMap { entry in
            guard let modelID = AIJSON.string(entry["id"]) else { return nil }
            return ModelInfo(id: modelID, displayName: AIJSON.string(entry["name"]))
        }
    }

    public func chatRequest(
        _ request: ChatRequest,
        model: String,
        baseURL: URL?,
        apiKey: String,
        stream: Bool
    ) throws -> URLRequest {
        let url = ProviderHTTP.endpoint(base: baseURL, fallback: id.fallbackBaseURL, path: "v1/chat/completions")
        let headers = [
            "Authorization": "Bearer \(apiKey)",
            "content-type": "application/json",
            "accept": stream ? "text/event-stream" : "application/json",
        ]
        var messages: [[String: Any]] = []
        if !request.system.isEmpty {
            messages.append(["role": "system", "content": request.system])
        }
        for message in request.messages {
            messages.append(["role": message.role.rawValue, "content": message.text])
        }

        var body: [String: Any] = [
            "model": model,
            "messages": messages,
            "stream": stream,
        ]
        let tokenKey = maxTokenKey(for: model)
        body[tokenKey] = max(1, min(request.maxTokens, 8192))
        if let temperature = request.temperature {
            body["temperature"] = min(max(temperature, 0), 2)
        }
        if stream {
            body["stream_options"] = ["include_usage": true]
        }
        if request.wantsJSON {
            body["response_format"] = ["type": "json_object"]
        }

        let data = try JSONSerialization.data(withJSONObject: body, options: [])
        return try ProviderHTTP.request(url: url, headers: headers, body: data)
    }

    public func parseStreamLine(_ line: String) -> [StreamEvent] {
        guard let payload = AIJSON.ssePayload(from: line) else { return [] }
        if payload == "[DONE]" { return [.done] }
        guard let data = payload.data(using: .utf8), let object = AIJSON.object(data) else { return [] }

        var events: [StreamEvent] = []
        let choices = AIJSON.array(object["choices"])
        if let first = choices.first {
            let delta = AIJSON.dictionary(first["delta"])
            if let text = AIJSON.string(delta["content"]), !text.isEmpty {
                events.append(.text(text))
            }
        }
        if let usageObject = object["usage"] as? [String: Any] {
            let input = AIJSON.int(usageObject["prompt_tokens"]) ?? AIJSON.int(usageObject["input_tokens"])
            let output = AIJSON.int(usageObject["completion_tokens"]) ?? AIJSON.int(usageObject["output_tokens"])
            if let usage = AIJSON.usage(input: input, output: output) {
                events.append(.usage(usage))
            }
        }
        if let error = object["error"] as? [String: Any], AIJSON.string(error["message"]) != nil {
            // The client turns provider-specific error bodies into `ProviderError`.
            return []
        }
        return events
    }

    public func parseNonStreaming(_ data: Data) throws -> ParsedAIResponse {
        guard let object = AIJSON.object(data) else { throw ProviderError.malformed }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.badRequest(AIJSON.string(error["message"]) ?? "")
        }
        let choices = AIJSON.array(object["choices"])
        let message = AIJSON.dictionary(choices.first?["message"])
        guard let text = AIJSON.string(message["content"]), !text.isEmpty else {
            throw ProviderError.malformed
        }
        let usageObject = AIJSON.dictionary(object["usage"])
        let input = AIJSON.int(usageObject["prompt_tokens"]) ?? AIJSON.int(usageObject["input_tokens"])
        let output = AIJSON.int(usageObject["completion_tokens"]) ?? AIJSON.int(usageObject["output_tokens"])
        return ParsedAIResponse(text: text, usage: AIJSON.usage(input: input, output: output))
    }

    public func mapError(status: Int, body: Data, headers: [String: String]) -> ProviderError {
        switch status {
        case 401:
            return .invalidKey
        case 402, 403:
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

    /// Newer OpenAI models reject `max_tokens`; compatible providers usually
    /// accept it. Auto-detection is deliberately conservative.
    func maxTokenKey(for model: String) -> String {
        if let forced = useMaxCompletionTokens {
            return forced ? "max_completion_tokens" : "max_tokens"
        }
        let lowered = model.lowercased()
        let modernPrefixes = ["o1", "o3", "o4", "gpt-5", "gpt-6"]
        return modernPrefixes.contains(where: { lowered.hasPrefix($0) }) ? "max_completion_tokens" : "max_tokens"
    }
}
