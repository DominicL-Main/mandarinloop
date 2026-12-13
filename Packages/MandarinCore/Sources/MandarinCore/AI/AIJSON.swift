#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation

/// Small helpers so codecs can read provider JSON without a model for every field.
enum AIJSON {
    static func object(_ data: Data) -> [String: Any]? {
        guard let value = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return value as? [String: Any]
    }

    static func dictionary(_ value: Any?) -> [String: Any] {
        value as? [String: Any] ?? [:]
    }

    static func array(_ value: Any?) -> [[String: Any]] {
        value as? [[String: Any]] ?? []
    }

    static func string(_ value: Any?) -> String? {
        value as? String
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String { return Int(string) }
        return nil
    }

    static func double(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }

    static func bool(_ value: Any?) -> Bool? {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    static func usage(input: Any?, output: Any?) -> TokenUsage? {
        let inputCount = int(input) ?? 0
        let outputCount = int(output) ?? 0
        if inputCount == 0 && outputCount == 0 { return nil }
        return TokenUsage(input: inputCount, output: outputCount)
    }

    static func errorMessage(from body: Data) -> String {
        if let object = object(body) {
            if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
                return message
            }
            if let message = object["message"] as? String { return message }
            if let error = object["error"] as? String { return error }
        }
        let text = String(data: body, encoding: .utf8) ?? ""
        return String(text.prefix(200))
    }

    static func ssePayload(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("data:") {
            return String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    static func base64OrPlain(_ value: String) -> String { value }
}

enum ProviderHTTP {
    static let timeout: TimeInterval = 30

    /// Joins a user-supplied base URL and an API path without duplicating `/v1`.
    static func endpoint(base: URL?, fallback: String, path: String) -> URL? {
        let root = base ?? URL(string: fallback)
        guard var string = root?.absoluteString else { return nil }
        while string.hasSuffix("/") { string.removeLast() }
        var cleanPath = path
        while cleanPath.hasPrefix("/") { cleanPath.removeFirst() }
        if string.hasSuffix("/v1"), cleanPath.hasPrefix("v1/") {
            cleanPath = String(cleanPath.dropFirst(3))
        }
        return URL(string: string + "/" + cleanPath)
    }

    static func request(url: URL?, method: String = "POST", headers: [String: String], body: Data? = nil) throws -> URLRequest {
        guard let url = url else { throw ProviderError.badRequest("Invalid base URL") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = body
        return request
    }

    static func header(_ headers: [String: String], _ name: String) -> String? {
        for (key, value) in headers where key.lowercased() == name.lowercased() {
            return value
        }
        return nil
    }

    static func retryAfter(_ headers: [String: String]) -> Double? {
        guard let raw = header(headers, "Retry-After") else { return nil }
        if let seconds = Double(raw) { return seconds }
        return nil
    }
}
