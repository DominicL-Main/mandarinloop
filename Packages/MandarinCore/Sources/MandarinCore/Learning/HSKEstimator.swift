import Foundation

/// A rough HSK estimate from known-lemma coverage. It never claims a level the
/// learner has not covered: the highest level with at least `threshold` known.
public enum HSKEstimator {

    public static func estimatedLevel(
        knownIDs: Set<Int>,
        lemmas: [Lemma],
        levels: ClosedRange<Int> = 1...6,
        threshold: Double = 0.8
    ) -> Int {
        var best = 0
        for level in levels {
            let atLevel = lemmas.filter { $0.hsk == level && !$0.isProper }
            guard atLevel.count >= 10 else { continue }
            let known = atLevel.filter { knownIDs.contains($0.id) }.count
            let coverage = Double(known) / Double(atLevel.count)
            if coverage >= threshold {
                best = max(best, level)
            }
        }
        return best
    }

    public static func coverage(
        knownIDs: Set<Int>,
        lemmas: [Lemma],
        level: Int
    ) -> Double {
        let atLevel = lemmas.filter { $0.hsk == level && !$0.isProper }
        guard !atLevel.isEmpty else { return 0 }
        let known = atLevel.filter { knownIDs.contains($0.id) }.count
        return Double(known) / Double(atLevel.count)
    }
}

/// A local-only daily goal ring. Minutes are estimated from completed activity,
/// never from time the app spends in the background.
public enum DailyGoal {
    public static func fraction(minutes: Int, goalMinutes: Int) -> Double {
        guard goalMinutes > 0 else { return 0 }
        return min(max(Double(minutes) / Double(goalMinutes), 0), 1)
    }

    public static func remaining(minutes: Int, goalMinutes: Int) -> Int {
        max(0, goalMinutes - minutes)
    }
}
