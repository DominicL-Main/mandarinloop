import Foundation
import Speech

/// On-device only. If zh-CN on-device recognition is unavailable, the feature
/// is disabled with a clear message; audio never goes to a server.
final class SpeechRecognizerService {
    enum Availability: Equatable {
        case ready
        case notDetermined
        case denied
        case onDeviceUnavailable
        case unavailable
    }

    private let locale = Locale(identifier: "zh-CN")

    func availability() async -> Availability {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted:
            return .denied
        case .authorized:
            break
        @unknown default:
            return .unavailable
        }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            return .unavailable
        }
        guard recognizer.supportsOnDeviceRecognition else {
            return .onDeviceUnavailable
        }
        return .ready
    }

    func requestAuthorization() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        @unknown default:
            return false
        }
    }

    /// Returns recognized text, or nil if recognition is unavailable or fails.
    /// Callers must treat nil as "no transcript", never as "wrong".
    /// `contextualPhrases` hints the expected phrases so similar-sounding
    /// conclusions are more likely to be recognized correctly.
    func transcribe(
        url: URL,
        localeIdentifier: String = "zh-CN",
        contextualPhrases: [String] = []
    ) async -> String? {
        guard await requestAuthorization() else { return nil }
        let targetLocale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: targetLocale),
              recognizer.isAvailable,
              recognizer.supportsOnDeviceRecognition else {
            return nil
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        let hints = contextualPhrases
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !hints.isEmpty {
            request.contextualStrings = Array(hints.prefix(20))
        }

        let gate = ResumeGate()
        return await withCheckedContinuation { continuation in
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result = result, result.isFinal {
                    gate.finish {
                        continuation.resume(returning: result.bestTranscription.formattedString)
                    }
                } else if error != nil {
                    gate.finish { continuation.resume(returning: nil) }
                }
            }
            Task {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                gate.finish {
                    task.cancel()
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private final class ResumeGate {
        private let lock = NSLock()
        private var finished = false

        func finish(_ body: () -> Void) {
            lock.lock()
            if finished {
                lock.unlock()
                return
            }
            finished = true
            lock.unlock()
            body()
        }
    }
}
