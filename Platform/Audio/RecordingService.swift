import Foundation
import Observation
import AVFoundation
import MandarinCore

struct RecordedTake: Sendable {
    var fileURL: URL
    var samples: [Float]
    var sampleRate: Double
    var pitch: PitchTrack
    var durationMs: Double
}

/// Records a short take to a temporary file, then analyses it with the pure
/// YIN tracker. Hardware failures become a friendly state, never a crash.
@MainActor
@Observable
final class RecordingService {
    enum State: Equatable {
        case idle
        case denied
        case unavailable
        case recording
        case processing
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var elapsedSeconds: Double = 0
    private(set) var level: Double = 0

    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var timer: Timer?
    private var startedAt: Date?

    var isRecording: Bool { state == .recording }

    static func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func start() async -> Bool {
        guard await Self.requestPermission() else {
            state = .denied
            return false
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            state = .unavailable
            return false
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("mandarinloop-take-\(UUID().uuidString).caf")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
        ]
        do {
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else {
                state = .unavailable
                return false
            }
            self.recorder = recorder
            self.recordingURL = url
            self.startedAt = Date()
            self.elapsedSeconds = 0
            self.level = 0
            self.state = .recording
            startTimer()
            return true
        } catch {
            state = .unavailable
            return false
        }
    }

    func stop() async -> RecordedTake? {
        timer?.invalidate()
        timer = nil
        guard let url = recordingURL else {
            state = .idle
            return nil
        }
        recorder?.stop()
        recorder = nil
        recordingURL = nil
        let duration = Date().timeIntervalSince(startedAt ?? Date())
        startedAt = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        state = .processing
        let take = await Task.detached(priority: .userInitiated) {
            Self.loadTake(url: url, durationMs: max(0, duration * 1000))
        }.value
        state = take == nil ? .failed("No microphone audio was captured. Check the microphone in Settings.") : .idle
        return take
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
        state = .idle
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func resetError() {
        if case .failed = state { state = .idle }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.updateMeter()
        }
    }

    private func updateMeter() {
        guard let recorder = recorder, recorder.isRecording else { return }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)
        level = max(0, min(1, (Double(power) + 50) / 50))
        elapsedSeconds = max(0, Date().timeIntervalSince(startedAt ?? Date()))
        if elapsedSeconds > 12 {
            // Keep takes short; the line-level scoring is designed for a few seconds.
            state = .processing
        }
    }

    private nonisolated static func loadTake(url: URL, durationMs: Double) -> RecordedTake? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let capacity = AVAudioFrameCount(min(file.length, Int64(format.sampleRate * 15)))
        guard capacity > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            return nil
        }
        do {
            try file.read(into: buffer)
        } catch {
            return nil
        }
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        guard !samples.isEmpty else { return nil }
        let track = PitchTracker.track(samples: samples, sampleRate: format.sampleRate)
        return RecordedTake(
            fileURL: url,
            samples: samples,
            sampleRate: format.sampleRate,
            pitch: track,
            durationMs: durationMs
        )
    }
}
