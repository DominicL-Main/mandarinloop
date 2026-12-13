#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation
import MandarinCore

/// Owns URLSession and stream cancellation. All request building and parsing
/// stays in the pure codecs.
final class ProviderClient {

    /// Consent is enforced here, not only in the setup UI.
    func stream(
        chat: ChatRequest,
        provider: ProviderID,
        model: String,
        baseURL: URL?,
        apiKey: String,
        consent: AIConsentRecord?,
        consentTextVersion: Int
    ) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let decision = AIConsentPolicy.evaluate(
                hasKey: !apiKey.isEmpty,
                record: consent,
                provider: provider,
                currentTextVersion: consentTextVersion
            )
            guard decision.allowed else {
                let error: ProviderError = apiKey.isEmpty ? .invalidKey : .badRequest(decision.reason)
                continuation.finish(throwing: error)
                return
            }

            let task = Task {
                do {
                    let codec = ProviderRegistry.codec(for: provider)
                    let urlRequest = try codec.chatRequest(
                        chat,
                        model: model,
                        baseURL: baseURL,
                        apiKey: apiKey,
                        stream: true
                    )
                    let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                    guard let http = response as? HTTPURLResponse else {
                        throw ProviderError.network
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        var body = Data()
                        for try await line in bytes.lines {
                            body.append(contentsOf: line.utf8)
                            body.append(0x0A)
                            if body.count > 8_192 { break }
                        }
                        var headers: [String: String] = [:]
                        for (key, value) in http.allHeaderFields {
                            headers[String(describing: key)] = String(describing: value)
                        }
                        throw codec.mapError(status: http.statusCode, body: body, headers: headers)
                    }

                    outer: for try await line in bytes.lines {
                        try Task.checkCancellation()
                        for event in codec.parseStreamLine(line) {
                            continuation.yield(event)
                            if case .done = event { break outer }
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: ProviderError.cancelled)
                } catch let error as ProviderError {
                    continuation.finish(throwing: error)
                } catch let error as URLError {
                    if error.code == .cancelled {
                        continuation.finish(throwing: ProviderError.cancelled)
                    } else {
                        continuation.finish(throwing: ProviderError.network)
                    }
                } catch {
                    continuation.finish(throwing: ProviderError.network)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Lists models for the "Test key" step. No tokens are spent.
    func listModels(provider: ProviderID, baseURL: URL?, apiKey: String) async throws -> [ModelInfo] {
        let codec = ProviderRegistry.codec(for: provider)
        let request = try codec.listModelsRequest(baseURL: baseURL, apiKey: apiKey)
        var urlRequest = request
        urlRequest.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else { throw ProviderError.network }
        guard (200..<300).contains(http.statusCode) else {
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                headers[String(describing: key)] = String(describing: value)
            }
            throw codec.mapError(status: http.statusCode, body: data, headers: headers)
        }
        return try codec.parseModels(data).sorted { $0.id < $1.id }
    }
}
