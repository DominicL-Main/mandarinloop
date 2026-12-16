#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation
import XCTest
@testable import MandarinCore

final class AICodecTests: XCTestCase {

    private func fixture(_ name: String, extension ext: String = "txt") throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures") else {
            XCTFail("Missing fixture \(name).\(ext)")
            return ""
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let data = try XCTUnwrap(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }

    // MARK: - Requests

    func testAnthropicRequest() throws {
        let codec = AnthropicCodec()
        let chat = ChatRequest(
            system: "You are a tutor.",
            messages: [ChatMessage(role: .user, text: "你好")],
            maxTokens: 400
        )
        let request = try codec.chatRequest(chat, model: "claude-test", baseURL: nil, apiKey: "key-123", stream: true)
        XCTAssertEqual(request.url?.path, "/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "key-123")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), AnthropicCodec.apiVersion)
        let body = try jsonBody(request)
        XCTAssertEqual(body["system"] as? String, "You are a tutor.")
        XCTAssertEqual(body["stream"] as? Bool, true)
        XCTAssertEqual(body["model"] as? String, "claude-test")
        let messages = body["messages"] as? [[String: Any]]
        XCTAssertEqual(messages?.first?["role"] as? String, "user")
        XCTAssertEqual(messages?.first?["content"] as? String, "你好")
    }

    func testOpenAIRequestDoesNotDuplicateV1() throws {
        let codec = OpenAICompatibleCodec()
        let chat = ChatRequest(system: "System", messages: [ChatMessage(role: .user, text: "Hi")], wantsJSON: true)
        let request = try codec.chatRequest(
            chat,
            model: "gpt-4o-mini",
            baseURL: URL(string: "https://api.openai.com/v1"),
            apiKey: "sk-test-12345678",
            stream: true
        )
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test-12345678")
        let body = try jsonBody(request)
        XCTAssertNotNil(body["max_tokens"])
        XCTAssertNil(body["max_completion_tokens"])
        XCTAssertEqual((body["stream_options"] as? [String: Any])?["include_usage"] as? Bool, true)
        XCTAssertEqual((body["response_format"] as? [String: Any])?["type"] as? String, "json_object")
        let messages = body["messages"] as? [[String: Any]]
        XCTAssertEqual(messages?.first?["role"] as? String, "system")
    }

    func testOpenAICompatibleBaseWithoutV1() throws {
        let codec = OpenAICompatibleCodec()
        let chat = ChatRequest(system: "", messages: [ChatMessage(role: .user, text: "Hi")])
        let request = try codec.chatRequest(
            chat,
            model: "openrouter/model",
            baseURL: URL(string: "https://openrouter.ai/api"),
            apiKey: "key",
            stream: false
        )
        XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/chat/completions")
    }

    func testOpenAIUsesMaxCompletionTokensForNewModels() throws {
        let codec = OpenAICompatibleCodec()
        let chat = ChatRequest(system: "", messages: [ChatMessage(role: .user, text: "Hi")])
        let request = try codec.chatRequest(
            chat,
            model: "o3-mini",
            baseURL: nil,
            apiKey: "key",
            stream: false
        )
        let body = try jsonBody(request)
        XCTAssertNotNil(body["max_completion_tokens"])
        XCTAssertNil(body["max_tokens"])
    }

    func testGeminiRequest() throws {
        let codec = GeminiCodec()
        let chat = ChatRequest(
            system: "Be kind.",
            messages: [
                ChatMessage(role: .user, text: "你好"),
                ChatMessage(role: .assistant, text: "你好！"),
            ],
            wantsJSON: true
        )
        let request = try codec.chatRequest(chat, model: "gemini-test", baseURL: nil, apiKey: "AIza-key", stream: true)
        let url = try XCTUnwrap(request.url?.absoluteString)
        XCTAssertTrue(url.contains(":streamGenerateContent?alt=sse"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "AIza-key")
        let body = try jsonBody(request)
        XCTAssertNotNil(body["systemInstruction"])
        let contents = body["contents"] as? [[String: Any]]
        XCTAssertEqual(contents?.count, 2)
        XCTAssertEqual(contents?.last?["role"] as? String, "model")
        let config = body["generationConfig"] as? [String: Any]
        XCTAssertEqual(config?["responseMimeType"] as? String, "application/json")
    }

    // MARK: - Streaming

    func testAnthropicStreamFixture() throws {
        let lines = try fixture("sse_anthropic").split(separator: "\n").map(String.init)
        let events = lines.flatMap { AnthropicCodec().parseStreamLine($0) }
        XCTAssertTrue(events.contains(.text("你好")))
        XCTAssertTrue(events.contains(.usage(TokenUsage(input: 12, output: 0))))
        XCTAssertTrue(events.contains(.usage(TokenUsage(input: 0, output: 7))))
        XCTAssertTrue(events.contains(.done))
    }

    func testOpenAIStreamFixture() throws {
        let lines = try fixture("sse_openai").split(separator: "\n").map(String.init)
        let events = lines.flatMap { OpenAICompatibleCodec().parseStreamLine($0) }
        XCTAssertTrue(events.contains(.text("你好")))
        XCTAssertTrue(events.contains(.usage(TokenUsage(input: 10, output: 5))))
        XCTAssertTrue(events.contains(.done))
    }

    func testGeminiStreamFixture() throws {
        let lines = try fixture("sse_gemini").split(separator: "\n").map(String.init)
        let events = lines.flatMap { GeminiCodec().parseStreamLine($0) }
        XCTAssertTrue(events.contains(.text("你好")))
        XCTAssertTrue(events.contains(.usage(TokenUsage(input: 8, output: 4))))
    }

    func testStreamIgnoresPingAndBlankLines() {
        XCTAssertTrue(AnthropicCodec().parseStreamLine("event: ping").isEmpty)
        XCTAssertTrue(OpenAICompatibleCodec().parseStreamLine("").isEmpty)
        XCTAssertTrue(GeminiCodec().parseStreamLine("data: not-json").isEmpty)
    }

    // MARK: - Models and non-streaming

    func testParseModels() throws {
        let anthropic = Data(#"{"data":[{"id":"claude-a","display_name":"Claude A"}]}"#.utf8)
        XCTAssertEqual(try AnthropicCodec().parseModels(anthropic), [ModelInfo(id: "claude-a", displayName: "Claude A")])

        let openAI = Data(#"{"data":[{"id":"gpt-a"}]}"#.utf8)
        XCTAssertEqual(try OpenAICompatibleCodec().parseModels(openAI), [ModelInfo(id: "gpt-a", displayName: nil)])

        let gemini = Data(#"{"models":[{"name":"models/gemini-a","supportedGenerationMethods":["generateContent"]},{"name":"models/embed","supportedGenerationMethods":["embedContent"]}]}"#.utf8)
        XCTAssertEqual(try GeminiCodec().parseModels(gemini), [ModelInfo(id: "gemini-a", displayName: nil)])
    }

    func testNonStreamingParsing() throws {
        let anthropic = Data(#"{"content":[{"type":"text","text":"你好"}],"usage":{"input_tokens":3,"output_tokens":2}}"#.utf8)
        let parsed = try AnthropicCodec().parseNonStreaming(anthropic)
        XCTAssertEqual(parsed.text, "你好")
        XCTAssertEqual(parsed.usage, TokenUsage(input: 3, output: 2))

        let openAI = Data(#"{"choices":[{"message":{"content":"hello"}}],"usage":{"prompt_tokens":4,"completion_tokens":1}}"#.utf8)
        XCTAssertEqual(try OpenAICompatibleCodec().parseNonStreaming(openAI).text, "hello")

        let malformed = Data(#"{"unexpected":true}"#.utf8)
        XCTAssertThrowsError(try GeminiCodec().parseNonStreaming(malformed))
    }

    // MARK: - Errors

    func testErrorMapping() {
        XCTAssertEqual(AnthropicCodec().mapError(status: 401, body: Data(), headers: [:]), .invalidKey)
        XCTAssertEqual(
            AnthropicCodec().mapError(status: 429, body: Data(), headers: ["Retry-After": "12"]),
            .rateLimited(retryAfter: 12)
        )
        XCTAssertEqual(OpenAICompatibleCodec().mapError(status: 402, body: Data(), headers: [:]), .billingOrQuota)
        XCTAssertEqual(OpenAICompatibleCodec().mapError(status: 503, body: Data(), headers: [:]), .server(503))
        let invalidGeminiKey = Data(#"{"error":{"message":"API key not valid. Please pass a valid API key."}}"#.utf8)
        XCTAssertEqual(GeminiCodec().mapError(status: 400, body: invalidGeminiKey, headers: [:]), .invalidKey)
    }
}

final class AIConsentAndValidatorTests: XCTestCase {

    func testConsentGate() {
        let record = AIConsentRecord(providerID: .anthropic, textVersion: 2, grantedAt: Date(timeIntervalSince1970: 1))
        XCTAssertTrue(AIConsentPolicy.evaluate(hasKey: true, record: record, provider: .anthropic, currentTextVersion: 2).allowed)
        let noRecord = AIConsentPolicy.evaluate(hasKey: true, record: nil, provider: .anthropic, currentTextVersion: 2)
        XCTAssertFalse(noRecord.allowed)
        XCTAssertTrue(noRecord.needsConsent)
        XCTAssertFalse(AIConsentPolicy.evaluate(hasKey: false, record: record, provider: .anthropic, currentTextVersion: 2).allowed)
        XCTAssertFalse(AIConsentPolicy.evaluate(hasKey: true, record: record, provider: .gemini, currentTextVersion: 2).allowed)
        XCTAssertFalse(AIConsentPolicy.evaluate(hasKey: true, record: record, provider: .anthropic, currentTextVersion: 3).allowed)
    }

    func testConsentDisclosureNamesTheProvider() {
        let text = AIConsentPolicy.disclosure(provider: .gemini)
        XCTAssertTrue(text.contains("Google Gemini"))
        XCTAssertTrue(text.contains("own API key"))
        XCTAssertTrue(text.contains("never leave your device"))
        XCTAssertTrue(text.contains("review"))
    }

    func testParseFencedReply() throws {
        guard let url = Bundle.module.url(forResource: "reply_sample", withExtension: "txt", subdirectory: "Fixtures") else {
            XCTFail("Missing reply fixture")
            return
        }
        let raw = try String(contentsOf: url, encoding: .utf8)
        let reply = try XCTUnwrap(ReplyValidator.parse(raw))
        XCTAssertEqual(reply.replyHanzi, "我想要一碗面条。")
        XCTAssertEqual(reply.translationEN, "I would like a bowl of noodles.")
        XCTAssertEqual(reply.corrections.count, 1)
        XCTAssertEqual(reply.corrections.first?.better, "我想要一碗面条")
        XCTAssertEqual(reply.newWords, ["碗"])
    }

    func testRejectsReplyWithoutHanzi() {
        XCTAssertNil(ReplyValidator.parse(#"{"translation_en":"hello"}"#))
        XCTAssertNil(ReplyValidator.parse("not json"))
    }

    func testUnknownWordFraction() {
        let tokens = ["我", "吃", "苹果", "，"]
        let mapping: [String: Int] = ["我": 1, "吃": 2, "苹果": 99]
        let hsk: [Int: Int] = [1: 1, 2: 1, 99: 4]
        let fraction = ReplyValidator.unknownFraction(
            tokens: tokens,
            resolve: { mapping[$0] },
            known: [1, 2],
            level: 1,
            lemmaHSK: { hsk[$0] }
        )
        XCTAssertEqual(fraction, 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertTrue(ReplyValidator.shouldRegenerate(unknownFraction: fraction))
        XCTAssertFalse(ReplyValidator.shouldRegenerate(unknownFraction: 0.1))
    }

    func testPromptCarriesRulesAndLevel() {
        let context = PromptContext(
            scenarioTitle: "Order noodles",
            npcRole: "A waiter",
            level: 2,
            traditionalCharacters: false,
            allowedWords: ["你", "好", "面条"],
            targetWords: ["面条"]
        )
        let prompt = PromptBuilder.systemPrompt(context)
        XCTAssertTrue(prompt.contains("HSK 2"))
        XCTAssertTrue(prompt.contains("Output ONLY valid JSON"))
        XCTAssertTrue(prompt.contains("Never write pinyin"))
        XCTAssertTrue(prompt.contains("Order noodles"))
    }

    func testUsagePolicy() {
        let policy = AIPolicy(maximumTurnsPerSession: 2, maximumOutputTokens: 400, dailyTokenCap: 100)
        XCTAssertEqual(AIRequestPolicy.evaluate(turnsUsed: 0, tokensUsedToday: 0, policy: policy), .allowed)
        XCTAssertEqual(AIRequestPolicy.evaluate(turnsUsed: 2, tokensUsedToday: 0, policy: policy), .turnLimitReached)
        XCTAssertEqual(AIRequestPolicy.evaluate(turnsUsed: 1, tokensUsedToday: 100, policy: policy), .dailyTokenLimitReached)
        XCTAssertEqual(AIRequestPolicy.remainingTokens(tokensUsedToday: 40, cap: 100), 60)
        XCTAssertNil(AIRequestPolicy.remainingTokens(tokensUsedToday: 40, cap: nil))
    }

    func testRedaction() {
        let secret = "sk-abcdefgh12345678"
        let redacted = Redactor.redact("Authorization: Bearer \(secret) api_key=supersecretvalue sk-zzzzzzzz99999999")
        XCTAssertFalse(redacted.contains(secret))
        XCTAssertFalse(redacted.contains("sk-zzzzzzzz99999999"))
        XCTAssertFalse(redacted.contains("supersecretvalue"))
        XCTAssertTrue(redacted.contains("[REDACTED]"))

        let url = URL(string: "https://example.com/path?key=SECRET123&x=1")!
        let redactedURL = Redactor.redactURL(url)
        XCTAssertFalse(redactedURL.contains("SECRET123"))
        XCTAssertTrue(redactedURL.contains("x=1"))

        let headers = Redactor.redactHeaders(["Authorization": "Bearer abc", "Accept": "application/json"])
        XCTAssertEqual(headers["Authorization"], "[REDACTED]")
        XCTAssertEqual(headers["Accept"], "application/json")
    }

    func testDefaultsDecoding() throws {
        let data = Data("""
        {"consentTextVersion":2,"providers":{"anthropic":{"recommendedFast":"claude-fast","recommendedStrong":"claude-strong","helpURL":"https://example.com/help","consoleURL":"https://example.com","notes":"Free tier may exist."}}}
        """.utf8)
        let defaults = try JSONDecoder().decode(AIDefaults.self, from: data)
        XCTAssertEqual(defaults.consentTextVersion, 2)
        XCTAssertEqual(defaults.defaults(for: .anthropic).recommendedFast, "claude-fast")
        XCTAssertEqual(defaults.defaults(for: .gemini).recommendedFast, "")
    }
}
