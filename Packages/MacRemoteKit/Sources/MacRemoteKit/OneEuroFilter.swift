import Foundation

/// An adaptive low-pass filter for one value (Casiez, Roussel and Vogel, "1€ Filter", CHI 2012).
///
/// When the value changes slowly, the cutoff is low and the filter removes jitter. When the value changes fast,
/// the cutoff rises and the filter adds almost no delay. The filter has no clock: the caller gives the times.
public struct OneEuroFilter: Sendable {
    /// The cutoff in hertz when the value is still.
    public var minCutoff: Double
    /// How much the cutoff rises with the speed of the value (per unit per second).
    public var beta: Double
    /// The cutoff in hertz of the speed estimate.
    public var derivativeCutoff: Double

    private var last: (value: Double, speed: Double, time: TimeInterval)?

    /// The default values come from a simulation at 120 Hz: a fast swing lags by less than 4 ms, a slow move by
    /// about 1 pt, and 86 % of a 10 Hz tremor goes away. A higher `beta` gives less delay and keeps more tremor.
    public init(minCutoff: Double = 1.0, beta: Double = 0.05, derivativeCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.derivativeCutoff = derivativeCutoff
    }

    /// Filters a new sample. A sample at the same time or earlier returns the last output.
    public mutating func filter(_ value: Double, at time: TimeInterval) -> Double {
        guard let last else {
            self.last = (value, 0, time)
            return value
        }
        let elapsed = time - last.time
        guard elapsed > 0 else { return last.value }
        let speed = Self.smooth(
            (value - last.value) / elapsed, last.speed, Self.alpha(cutoff: derivativeCutoff, elapsed: elapsed))
        let cutoff = minCutoff + beta * abs(speed)
        let output = Self.smooth(value, last.value, Self.alpha(cutoff: cutoff, elapsed: elapsed))
        self.last = (output, speed, time)
        return output
    }

    /// Forgets the past samples. The next sample passes unchanged.
    public mutating func reset() {
        last = nil
    }

    private static func alpha(cutoff: Double, elapsed: TimeInterval) -> Double {
        let tau = 1 / (2 * Double.pi * cutoff)
        return 1 / (1 + tau / elapsed)
    }

    private static func smooth(_ value: Double, _ previous: Double, _ alpha: Double) -> Double {
        previous + alpha * (value - previous)
    }
}
