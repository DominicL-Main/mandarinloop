#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

/// Google Gemini generateContent / streamGenerateContent. The API key goes in
/// a header, never in the URL, so it cannot leak through request logs.
public struct GeminiCodec: ProviderCodec {
    public let id = ProviderID.gemini

    public init() {}

    public func listModelsRequest(baseURL: URL?, apiKey: String) throws -> URLRequest {
        let url = ProviderHTTP.endpoint(base: baseURL, fallback: id.fallbackBaseURL, path: "v1beta/models")
        let headers = [
            "x-goog-api-key": apiKey,
            "accept": "application/json",
        ]
        return try ProviderHTTP.request(url: url, method: "GET", headers: headers)
    }

    public func parseModels(_ data: Data) throws -> [ModelInfo] {
        guard let object = AIJSON.object(data) else { throw ProviderError.malformed }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.badRequest(AIJSON.string(error["message"]) ?? "")
        }
        return AIJSON.array(object["models"]).compactMap { entry in
            guard let name = AIJSON.string(entry["name"]) else { return nil }
            let methods = (entry["supportedGenerationMethods"] as? [String]) ?? []
            if !methods.isEmpty && !methods.contains("generateContent") { return nil }
            let modelID = name.hasPrefix("models/") ? String(name.dropFirst("models/".count)) : name
            return ModelInfo(id: modelID, displayName: AIJSON.string(entry["displayName"]))
        }
    }

    public func chatRequest(
        _ request: ChatRequest,
        model: String,
        baseURL: URL?,
        apiKey: String,
        stream: Bool
    ) throws -> URLRequest {
        let method = stream ? "streamGenerateContent" : "generateContent"
        let query = stream ? "?alt=sse" : ""
        let cleanModel = model.hasPrefix("models/") ? String(model.dropFirst("models/".count)) : model
        let url = ProviderHTTP.endpoint(
            base: baseURL,
            fallback: id.fallbackBaseURL,
            path: "v1beta/models/\(cleanModel):\(method)\(query)"
        )
        let headers = [
            "x-goog-api-key": apiKey,
            "content-type": "application/json",
            "accept": stream ? "text/event-stream" : "application/json",
        ]
        var contents: [[String: Any]] = []
        for message in request.messages {
            contents.append([
                "role": message.role == .assistant ? "model" : "user",
                "parts": [["text": message.text]],
            ])
        }
        var generationConfig: [String: Any] = [
            "maxOutputTokens": max(1, min(request.maxTokens, 8192)),
        ]
        if let temperature = request.temperature {
            generationConfig["temperature"] = min(max(temperature, 0), 2)
        }
        if request.wantsJSON {
            generationConfig["responseMimeType"] = "application/json"
        }
        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": generationConfig,
        ]
        if !request.system.isEmpty {
            body["systemInstruction"] = ["parts": [["text": request.system]]]
        }
        let data = try JSONSerialization.data(withJSONObject: body, options: [])
        return try ProviderHTTP.request(url: url, headers: headers, body: data)
    }

    public func parseStreamLine(_ line: String) -> [StreamEvent] {
        guard let payload = AIJSON.ssePayload(from: line),
              let data = payload.data(using: .utf8),
              let object = AIJSON.object(data) else { return [] }

        var events: [StreamEvent] = []
        let candidates = AIJSON.array(object["candidates"])
        if let first = candidates.first {
            let content = AIJSON.dictionary(first["content"])
            let parts = AIJSON.array(content["parts"])
            let text = parts.compactMap { AIJSON.string($0["text"]) }.joined()
            if !text.isEmpty { events.append(.text(text)) }
        }
        let usage = AIJSON.dictionary(object["usageMetadata"])
        let tokens = AIJSON.usage(
            input: usage["promptTokenCount"],
            output: usage["candidatesTokenCount"]
        )
        if let tokens = tokens { events.append(.usage(tokens)) }
        return events
    }

    public func parseNonStreaming(_ data: Data) throws -> ParsedAIResponse {
        guard let object = AIJSON.object(data) else { throw ProviderError.malformed }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.badRequest(AIJSON.string(error["message"]) ?? "")
        }
        let candidates = AIJSON.array(object["candidates"])
        let content = AIJSON.dictionary(candidates.first?["content"])
        let text = AIJSON.array(content["parts"]).compactMap { AIJSON.string($0["text"]) }.joined()
        guard !text.isEmpty else { throw ProviderError.malformed }
        let usage = AIJSON.dictionary(object["usageMetadata"])
        let tokens = AIJSON.usage(
            input: usage["promptTokenCount"],
            output: usage["candidatesTokenCount"]
        )
        return ParsedAIResponse(text: text, usage: tokens)
    }

    public func mapError(status: Int, body: Data, headers: [String: String]) -> ProviderError {
        let message = AIJSON.errorMessage(from: body)
        switch status {
        case 400:
            if message.lowercased().contains("api key") {
                return .invalidKey
            }
            return .badRequest(message)
        case 401:
            return .invalidKey
        case 403:
            return .billingOrQuota
        case 429:
            return .rateLimited(retryAfter: ProviderHTTP.retryAfter(headers))
        case 402:
            return .billingOrQuota
        case 404:
            return .badRequest(message)
        case 500...599:
            return .server(status)
        default:
            return .badRequest(message)
        }
    }
}
