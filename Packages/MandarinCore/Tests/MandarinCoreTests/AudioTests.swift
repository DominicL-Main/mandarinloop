import XCTest
@testable import MandarinCore

final class PitchMathTests: XCTestCase {
    func testSemitones() {
        XCTAssertEqual(PitchMath.hzToSemitone(440, reference: 220), 12, accuracy: 0.0001)
        XCTAssertEqual(PitchMath.hzToSemitone(220, reference: 220), 0, accuracy: 0.0001)
        XCTAssertEqual(PitchMath.hzToSemitone(110, reference: 220), -12, accuracy: 0.0001)
        XCTAssertEqual(PitchMath.semitoneToHz(12, reference: 220), 440, accuracy: 0.0001)
    }

    func testRMS() {
        XCTAssertEqual(PitchMath.rms([1, 1, 1, 1]), 1, accuracy: 0.0001)
        XCTAssertEqual(PitchMath.rms([0, 0, 0]), 0, accuracy: 0.0001)
        let sine = (0..<1600).map { Float(0.5 * sin(2 * Double.pi * 220 * Double($0) / 16000)) }
        XCTAssertEqual(PitchMath.rms(sine), 0.3535, accuracy: 0.01)
    }

    func testMedianAndFilter() {
        XCTAssertEqual(PitchMath.median([3, 1, 2]), 2)
        XCTAssertEqual(PitchMath.median([4, 1, 3, 2]), 2.5)
        let filtered = PitchMath.medianFilter([0, 100, 0, 0, 0], window: 3)
        XCTAssertEqual(filtered, [0, 0, 0, 0, 0])
        let normalized = PitchMath.normalizedToMedian([-2, 0, 2])
        XCTAssertEqual(normalized, [-2, 0, 2])
    }

    func testInterpolateShortGapOnly() {
        let values: [Double?] = [0, nil, 4, 6, nil, nil]
        let filled = PitchMath.interpolateShortGaps(values, maxGap: 2)
        XCTAssertEqual(filled[0], 0)
        XCTAssertEqual(filled[1] ?? -1, 2, accuracy: 0.0001)
        XCTAssertNil(filled[5])
    }

    func testCleanHzFixesOctaveJump() {
        let cleaned = PitchMath.cleanHz([220, 440, 220, 440], maxJumpSemitones: 6)
        for value in cleaned.compactMap({ $0 }) {
            XCTAssertEqual(value, 220, accuracy: 20)
        }
    }
}

final class PitchTrackerTests: XCTestCase {
    private func sine(hz: Double, seconds: Double, sampleRate: Double = 16000, amplitude: Double = 0.3) -> [Float] {
        (0..<Int(seconds * sampleRate)).map { index in
            Float(amplitude * sin(2 * Double.pi * hz * Double(index) / sampleRate))
        }
    }

    func testTracksASteadyTone() {
        var samples = [Float](repeating: 0, count: 1600)
        samples.append(contentsOf: sine(hz: 220, seconds: 1.0))
        let track = PitchTracker.track(samples: samples, sampleRate: 16000)
        let voiced = track.semitones.compactMap { $0 }
        XCTAssertGreaterThan(voiced.count, 30)
        if let reference = track.referenceHz {
            XCTAssertEqual(reference, 220, accuracy: 8)
        }
        let median = PitchMath.median(voiced)
        XCTAssertEqual(median, 0, accuracy: 1.5)
    }

    func testSilenceIsUnvoiced() {
        let samples = [Float](repeating: 0, count: 8000)
        let track = PitchTracker.track(samples: samples, sampleRate: 16000)
        XCTAssertTrue(track.semitones.compactMap { $0 }.isEmpty)
        XCTAssertNil(track.referenceHz)
    }

    func testTooShortInputIsSafe() {
        let track = PitchTracker.track(samples: [0.1, 0.2, 0.3], sampleRate: 16000)
        XCTAssertTrue(track.frames.isEmpty)
        XCTAssertTrue(track.semitones.isEmpty)
    }
}

final class DTWTests: XCTestCase {
    func testIdenticalSequencesHaveZeroCost() {
        let sequence = ToneClassifier.referenceContour(for: .second, points: 20)
        let result = DTW.align(reference: sequence, attempt: sequence)
        XCTAssertEqual(result.cost, 0, accuracy: 0.0001)
        XCTAssertEqual(result.path.count, sequence.count)
    }

    func testShiftedSequenceCostsMore() {
        let reference = ToneClassifier.referenceContour(for: .second, points: 20)
        let flat = [Double](repeating: 0, count: 20)
        let result = DTW.align(reference: reference, attempt: flat)
        XCTAssertGreaterThan(result.cost, 1)
        XCTAssertFalse(result.path.isEmpty)
    }

    func testEmptyInputIsSafe() {
        let result = DTW.align(reference: [], attempt: [1, 2, 3])
        XCTAssertEqual(result.cost, 0)
        XCTAssertTrue(result.path.isEmpty)
    }
}

final class ToneClassifierTests: XCTestCase {
    func testClassifyShapes() {
        XCTAssertEqual(ToneClassifier.classify(contour: [0, 0.2, 0.1, 0], durationMs: 400), .first)
        XCTAssertEqual(ToneClassifier.classify(contour: [-2, -1, 0, 2, 4], durationMs: 400), .second)
        XCTAssertEqual(ToneClassifier.classify(contour: [4, 3, 1, -1, -3], durationMs: 400), .fourth)
        XCTAssertEqual(ToneClassifier.classify(contour: [-1, -2.5, -3.5, -2, -1], durationMs: 400), .third)
        XCTAssertEqual(ToneClassifier.classify(contour: [0, 0.2], durationMs: 300), .neutral)
        XCTAssertEqual(ToneClassifier.classify(contour: [0, 0.1, 0.1], durationMs: 100), .neutral)
    }

    func testVerdictGivesHint() {
        let verdict = ToneClassifier.verdict(expected: .second, contour: [0, 0.2, 0.1], durationMs: 400)
        XCTAssertFalse(verdict.isCorrect)
        XCTAssertNotNil(verdict.hint)
    }

    func testTemplatesHaveTheRightShape() {
        XCTAssertEqual(ToneClassifier.classify(contour: ToneClassifier.referenceContour(for: .first, points: 30), durationMs: 500), .first)
        XCTAssertEqual(ToneClassifier.classify(contour: ToneClassifier.referenceContour(for: .second, points: 30), durationMs: 500), .second)
        XCTAssertEqual(ToneClassifier.classify(contour: ToneClassifier.referenceContour(for: .third, points: 30), durationMs: 500), .third)
        XCTAssertEqual(ToneClassifier.classify(contour: ToneClassifier.referenceContour(for: .fourth, points: 30), durationMs: 500), .fourth)
    }
}

final class ShadowScorerTests: XCTestCase {
    func testPerfectCopyScoresHigh() {
        let tokens = [
            ShadowToken(durationMs: 500, expectedTone: .first),
            ShadowToken(durationMs: 500, expectedTone: .second),
            ShadowToken(durationMs: 500, expectedTone: .third),
            ShadowToken(durationMs: 500, expectedTone: .fourth),
        ]
        let reference = ShadowScorer.schematicReference(tokens: tokens)
        let result = ShadowScorer.score(reference: reference, attempt: reference, tokens: tokens)
        XCTAssertEqual(result.contourScore, 100, accuracy: 0.5)
        XCTAssertEqual(result.timingScore, 100, accuracy: 0.5)
        XCTAssertGreaterThan(result.overallScore, 95)
        XCTAssertEqual(result.syllables.count, 4)
        XCTAssertEqual(result.syllables.filter(\.isCorrect).count, 4)
        XCTAssertTrue(result.passed)
    }

    func testFlatAttemptScoresLower() {
        let tokens = [ShadowToken(durationMs: 600, expectedTone: .second), ShadowToken(durationMs: 600, expectedTone: .fourth)]
        let reference = ShadowScorer.schematicReference(tokens: tokens)
        let flat = [Double](repeating: 0, count: reference.count)
        let result = ShadowScorer.score(reference: reference, attempt: flat, tokens: tokens)
        XCTAssertLessThan(result.overallScore, 100)
        XCTAssertFalse(result.syllables.allSatisfy(\.isCorrect))
    }

    func testEmptyAttemptIsSafe() {
        let result = ShadowScorer.score(reference: [0, 1, 2], attempt: [], tokens: [])
        XCTAssertEqual(result.overallScore, 0)
        XCTAssertFalse(result.passed)
    }

    func testShortAttemptKeepsScoring() {
        let tokens = [ShadowToken(durationMs: 1000, expectedTone: .first)]
        let reference = ShadowScorer.schematicReference(tokens: tokens)
        let result = ShadowScorer.score(reference: reference, attempt: [0, 0.1, 0.2], tokens: tokens)
        XCTAssertFalse(result.summary.isEmpty)
        XCTAssertLessThanOrEqual(result.overallScore, 100)
    }
}
