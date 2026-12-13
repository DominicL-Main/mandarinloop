import Foundation

/// Persisted progress through a lesson. The app writes this after every step,
/// so killing the app does not lose the learner's place.
public struct LessonRunState: Codable, Equatable, Sendable {
    public var lessonID: String
    public var stepIndex: Int
    public var skippedTypes: [String]
    public var startedAt: Date
    public var finishedAt: Date?

    public init(
        lessonID: String,
        stepIndex: Int = 0,
        skippedTypes: [String] = [],
        startedAt: Date = Date(),
        finishedAt: Date? = nil
    ) {
        self.lessonID = lessonID
        self.stepIndex = stepIndex
        self.skippedTypes = skippedTypes
        self.startedAt = startedAt
        self.finishedAt = finishedAt
    }

    public var isFinished: Bool {
        finishedAt != nil
    }
}

/// Every step type v1 understands. Unknown types are skipped, never faked.
public enum LessonRunner {
    public static let supportedTypes: Set<String> = [
        "watch", "chunkCard", "listenMatch", "toneDiscrim", "speakRepeat", "buildSentence", "recap",
    ]

    public static func isSupported(_ step: LessonStep) -> Bool {
        supportedTypes.contains(step.type)
    }

    public static func initialState(lessonID: String, now: Date = Date()) -> LessonRunState {
        LessonRunState(lessonID: lessonID, startedAt: now)
    }

    public static func currentStep(_ lesson: Lesson, state: LessonRunState) -> LessonStep? {
        guard state.stepIndex >= 0, state.stepIndex < lesson.steps.count, !state.isFinished else { return nil }
        return lesson.steps[state.stepIndex]
    }

    /// Moves to the next supported step, skipping unknown ones. Returns `nil`
    /// when the lesson is finished.
    @discardableResult
    public static func advance(
        _ lesson: Lesson,
        state: inout LessonRunState,
        now: Date = Date()
    ) -> LessonStep? {
        var index = state.stepIndex + 1
        while index < lesson.steps.count {
            let step = lesson.steps[index]
            if isSupported(step) {
                state.stepIndex = index
                return step
            }
            if !state.skippedTypes.contains(step.type) {
                state.skippedTypes.append(step.type)
            }
            index += 1
        }
        state.stepIndex = lesson.steps.count
        state.finishedAt = now
        return nil
    }

    /// Score for a completed lesson: completed steps out of supported steps.
    public static func completionRatio(_ lesson: Lesson, state: LessonRunState) -> Double {
        let supported = lesson.steps.filter(isSupported).count
        guard supported > 0 else { return 1 }
        let index = min(max(state.stepIndex, 0), lesson.steps.count)
        let completed = lesson.steps.prefix(index).filter(isSupported).count
        return Double(completed) / Double(supported)
    }
}
