import Foundation

/// One analysis frame. `hz` is nil when the frame is unvoiced.
public struct PitchFrame: Equatable, Sendable {
    public var timeMs: Double
    public var hz: Double?
    public var rms: Double

    public init(timeMs: Double, hz: Double?, rms: Double) {
        self.timeMs = timeMs
        self.hz = hz
        self.rms = rms
    }
}

public struct PitchTrack: Equatable, Sendable {
    public var frames: [PitchFrame]
    /// Semitone contour relative to the speaker's median voiced pitch, at 100 Hz.
    public var semitones: [Double?]
    public var referenceHz: Double?

    public init(frames: [PitchFrame], semitones: [Double?], referenceHz: Double?) {
        self.frames = frames
        self.semitones = semitones
        self.referenceHz = referenceHz
    }
}

public enum PitchMath {
    public static func hzToSemitone(_ hz: Double, reference: Double) -> Double {
        guard hz > 0, reference > 0 else { return 0 }
        return 12 * log2(hz / reference)
    }

    public static func semitoneToHz(_ semitone: Double, reference: Double) -> Double {
        reference * pow(2, semitone / 12)
    }

    public static func rms(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0 }
        var sum = 0.0
        for sample in samples {
            let value = Double(sample)
            sum += value * value
        }
        return sqrt(sum / Double(samples.count))
    }

    public static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    public static func medianFilter(_ values: [Double], window: Int = 5) -> [Double] {
        guard window > 1, !values.isEmpty else { return values }
        let radius = window / 2
        return values.indices.map { index in
            let lower = max(0, index - radius)
            let upper = min(values.count - 1, index + radius)
            var sample = Array(values[lower...upper])
            // Replicate the edge so the window stays symmetric at the ends.
            // This prevents a single spike from pulling the first/last value up.
            if sample.count < window {
                if lower == 0, let first = values.first {
                    while sample.count < window { sample.append(first) }
                } else if upper == values.count - 1, let last = values.last {
                    while sample.count < window { sample.insert(last, at: 0) }
                }
            }
            return median(sample)
        }
    }

    public static func medianFilterOptional(_ values: [Double?], window: Int = 5) -> [Double?] {
        let voiced = values.compactMap { $0 }
        guard !voiced.isEmpty else { return values }
        let filtered = medianFilter(voiced, window: window)
        var result = values
        var cursor = 0
        for index in result.indices where result[index] != nil {
            result[index] = filtered[cursor]
            cursor += 1
        }
        return result
    }

    /// Subtracts the median so contours from different voices are comparable.
    public static func normalizedToMedian(_ semitones: [Double]) -> [Double] {
        guard !semitones.isEmpty else { return [] }
        let center = median(semitones)
        return semitones.map { $0 - center }
    }

    /// Linear resampling for non-optional series.
    public static func resample(_ values: [Double], from sourceRate: Double, to targetRate: Double) -> [Double] {
        guard sourceRate > 0, targetRate > 0, !values.isEmpty else { return values }
        if abs(sourceRate - targetRate) < 0.0001 { return values }
        let duration = Double(values.count) / sourceRate
        let outputCount = max(1, Int(duration * targetRate))
        return (0..<outputCount).map { index in
            let time = Double(index) / targetRate
            let position = time * sourceRate
            let lower = min(values.count - 1, max(0, Int(position)))
            let upper = min(values.count - 1, lower + 1)
            let fraction = position - Double(lower)
            return values[lower] + (values[upper] - values[lower]) * fraction
        }
    }

    /// Fills unvoiced holes of at most `maxGap` frames by linear interpolation.
    public static func interpolateShortGaps(_ values: [Double?], maxGap: Int = 8) -> [Double?] {
        guard values.count > 2 else { return values }
        var result = values
        var index = 0
        while index < result.count {
            if result[index] != nil {
                index += 1
                continue
            }
            var end = index
            while end < result.count && result[end] == nil { end += 1 }
            let gap = end - index
            if gap <= maxGap, index > 0, end < result.count,
               let left = result[index - 1], let right = result[end] {
                for offset in 0..<gap {
                    let fraction = Double(offset + 1) / Double(gap + 1)
                    result[index + offset] = left + (right - left) * fraction
                }
            }
            index = end
        }
        return result
    }

    /// Smooths a pitch series by octave correction followed by median filtering.
    public static func cleanHz(_ values: [Double?], maxJumpSemitones: Double = 6) -> [Double?] {
        var corrected = values
        var previous: Double?
        for index in corrected.indices {
            guard var hz = corrected[index] else { continue }
            if let last = previous {
                while abs(hzToSemitone(hz, reference: last)) > maxJumpSemitones, hz > 40, hz < 1000 {
                    hz = hz > last ? hz / 2 : hz * 2
                }
            }
            corrected[index] = hz
            previous = hz
        }
        return medianFilterOptional(corrected, window: 5)
    }
}

/// YIN pitch tracker. Pure Swift so it runs and is tested anywhere.
public enum PitchTracker {
    public static func track(
        samples: [Float],
        sampleRate: Double,
        frameMilliseconds: Int = 40,
        hopMilliseconds: Int = 10,
        minimumHz: Double = 70,
        maximumHz: Double = 400
    ) -> PitchTrack {
        guard sampleRate > 0, samples.count > 64 else {
            return PitchTrack(frames: [], semitones: [], referenceHz: nil)
        }
        let frameLength = max(128, Int(sampleRate * Double(frameMilliseconds) / 1000))
        let hop = max(1, Int(sampleRate * Double(hopMilliseconds) / 1000))
        guard samples.count >= frameLength else {
            return PitchTrack(frames: [], semitones: [], referenceHz: nil)
        }

        let minimumLag = max(2, Int(sampleRate / maximumHz))
        let maximumLag = min(frameLength / 2, Int(sampleRate / minimumHz))
        guard maximumLag > minimumLag else {
            return PitchTrack(frames: [], semitones: [], referenceHz: nil)
        }

        var frames: [PitchFrame] = []
        var start = 0
        while start + frameLength <= samples.count {
            let frame = Array(samples[start..<(start + frameLength)])
            let level = PitchMath.rms(frame)
            let hz = yinPitch(
                frame: frame,
                sampleRate: sampleRate,
                minimumLag: minimumLag,
                maximumLag: maximumLag
            )
            let time = Double(start) / sampleRate * 1000
            frames.append(PitchFrame(timeMs: time, hz: hz, rms: level))
            start += hop
        }

        let rmsValues = frames.map(\.rms)
        let quietSample = Array(rmsValues.prefix(30))
        let quietGate = 3 * PitchMath.median(quietSample.isEmpty ? rmsValues : quietSample)
        // Never gate above a third of the overall level: otherwise a steady
        // tone that starts immediately would be treated as silence.
        let levelGate = 0.35 * PitchMath.median(rmsValues)
        let gate = max(0.002, min(quietGate, levelGate))
        for index in frames.indices where frames[index].rms < gate {
            frames[index].hz = nil
        }

        let hzValues = frames.map(\.hz)
        let cleaned = PitchMath.cleanHz(hzValues)
        let voiced = cleaned.compactMap { $0 }
        guard !voiced.isEmpty else {
            return PitchTrack(frames: frames, semitones: cleaned.map { _ in nil }, referenceHz: nil)
        }
        let reference = PitchMath.median(voiced)
        var semitones = cleaned.map { value -> Double? in
            guard let value = value else { return nil }
            return PitchMath.hzToSemitone(value, reference: reference)
        }
        semitones = PitchMath.interpolateShortGaps(semitones, maxGap: 8)
        for index in frames.indices {
            frames[index].hz = cleaned[index]
        }
        return PitchTrack(frames: frames, semitones: semitones, referenceHz: reference)
    }

    /// The YIN difference function with cumulative mean normalization.
    static func yinPitch(
        frame: [Float],
        sampleRate: Double,
        minimumLag: Int,
        maximumLag: Int
    ) -> Double? {
        let window = frame.count - maximumLag
        guard window > 16, maximumLag > minimumLag else { return nil }

        var difference = [Double](repeating: 0, count: maximumLag + 1)
        for tau in minimumLag...maximumLag {
            var sum = 0.0
            for index in 0..<window {
                let delta = Double(frame[index]) - Double(frame[index + tau])
                sum += delta * delta
            }
            difference[tau] = sum
        }

        var normalized = [Double](repeating: 1, count: maximumLag + 1)
        var running = 0.0
        for tau in 1...maximumLag {
            running += difference[tau]
            if tau >= minimumLag, running > 0 {
                normalized[tau] = difference[tau] * Double(tau) / running
            }
        }

        var bestLag = -1
        var bestValue = 1.0
        for tau in minimumLag...maximumLag where normalized[tau] < 0.15 {
            if tau + 1 <= maximumLag,
               normalized[tau] <= normalized[tau + 1],
               tau > minimumLag,
               normalized[tau] < normalized[tau - 1] {
                bestLag = tau
                bestValue = normalized[tau]
                break
            }
        }
        if bestLag < 0 {
            for tau in minimumLag...maximumLag where normalized[tau] < bestValue {
                bestValue = normalized[tau]
                bestLag = tau
            }
        }
        guard bestLag > 0, bestValue < 0.30 else { return nil }

        var refined = Double(bestLag)
        if bestLag > minimumLag, bestLag < maximumLag {
            let left = normalized[bestLag - 1]
            let center = normalized[bestLag]
            let right = normalized[bestLag + 1]
            let denominator = 2 * (2 * center - left - right)
            if abs(denominator) > 0.0000001 {
                refined = Double(bestLag) + (right - left) / denominator
            }
        }
        guard refined > 0 else { return nil }
        let hz = sampleRate / refined
        guard hz >= 60, hz <= 500 else { return nil }
        return hz
    }
}
