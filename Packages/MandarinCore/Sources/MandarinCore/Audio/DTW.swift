import Foundation

public struct DTWStep: Equatable, Sendable {
    public var referenceIndex: Int
    public var attemptIndex: Int

    public init(referenceIndex: Int, attemptIndex: Int) {
        self.referenceIndex = referenceIndex
        self.attemptIndex = attemptIndex
    }
}

public struct DTWResult: Equatable, Sendable {
    public var cost: Double
    public var path: [DTWStep]

    public init(cost: Double, path: [DTWStep]) {
        self.cost = cost
        self.path = path
    }
}

/// Dynamic time warping on semitone sequences, with a Sakoe-Chiba band so the
/// path cannot stretch arbitrarily. Cost is the absolute pitch difference.
public enum DTW {
    public static func align(
        reference: [Double],
        attempt: [Double],
        bandFraction: Double = 0.2
    ) -> DTWResult {
        guard !reference.isEmpty, !attempt.isEmpty else { return DTWResult(cost: 0, path: []) }
        let n = reference.count
        let m = attempt.count
        let band = max(Int(ceil(bandFraction * Double(max(n, m)))), abs(n - m))

        var cost = [Double](repeating: .infinity, count: (n + 1) * (m + 1))
        let width = m + 1
        cost[0] = 0

        for i in 1...n {
            let lower = max(1, i - band)
            let upper = min(m, i + band)
            guard lower <= upper else { continue }
            for j in lower...upper {
                let difference = abs(reference[i - 1] - attempt[j - 1])
                let previous = min(
                    cost[(i - 1) * width + j],
                    cost[i * width + (j - 1)],
                    cost[(i - 1) * width + (j - 1)]
                )
                cost[i * width + j] = difference + previous
            }
        }

        let finalCost = cost[n * width + m]
        guard finalCost.isFinite else {
            return DTWResult(cost: .infinity, path: [])
        }

        var path: [DTWStep] = []
        var i = n
        var j = m
        while i > 0, j > 0 {
            path.append(DTWStep(referenceIndex: i - 1, attemptIndex: j - 1))
            let diagonal = cost[(i - 1) * width + (j - 1)]
            let up = cost[(i - 1) * width + j]
            let left = cost[i * width + (j - 1)]
            if diagonal <= up, diagonal <= left {
                i -= 1
                j -= 1
            } else if up <= left {
                i -= 1
            } else {
                j -= 1
            }
        }
        path.reverse()
        return DTWResult(cost: finalCost, path: path)
    }
}
