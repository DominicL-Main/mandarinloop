import Foundation
import AVFoundation

/// Mandarin speech from the system voice. Runs on device; no network.
final class TTSService: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var queue: [Item] = []
    private var current: Item?
    private var finishedHandler: (() -> Void)?

    private struct Item {
        var text: String
        var rate: Float
        var language: String
        var onStart: (() -> Void)?
    }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool { synthesizer.isSpeaking }

    func speak(_ text: String, rate: Float = 0.48, language: String = "zh-CN") {
        stop()
        queue = [Item(text: text, rate: rate, language: language, onStart: nil)]
        playNext()
    }

    /// Speaks each line in order and calls `onLine` before each one. Used by
    /// text-card clips so the subtitles advance with the audio.
    func speakSequence(_ lines: [String], rate: Float = 0.46, onLine: @escaping (Int) -> Void, completion: (() -> Void)? = nil) {
        stop()
        queue = lines.enumerated().map { index, text in
            Item(text: text, rate: rate, language: "zh-CN", onStart: { onLine(index) })
        }
        finishedHandler = completion
        playNext()
    }

    func stop() {
        queue.removeAll()
        current = nil
        finishedHandler = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func playNext() {
        guard !queue.isEmpty else {
            current = nil
            let handler = finishedHandler
            finishedHandler = nil
            handler?()
            return
        }
        let item = queue.removeFirst()
        current = item
        item.onStart?()

        let utterance = AVSpeechUtterance(string: item.text)
        utterance.voice = AVSpeechSynthesisVoice(language: item.language)
        utterance.rate = min(max(item.rate, 0.3), 0.6)
        utterance.pitchMultiplier = 1.0
        utterance.postUtteranceDelay = 0.12
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard current != nil else { return }
        current = nil
        playNext()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        current = nil
    }
}
