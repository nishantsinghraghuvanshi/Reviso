import Foundation

/// Measures time actually spent studying. A student who walks away mid-session must not be credited with the break:
/// the gap between two touches counts at most `idleCap` seconds.
struct SessionClock {
    private(set) var activeSeconds: Double = 0
    private var last: Date
    let idleCap: Double

    init(start: Date = Date(), idleCap: Double = 90) {
        last = start
        self.idleCap = idleCap
    }

    /// Call on every real interaction (flip, rate, answer, open a branch).
    mutating func touch(at now: Date = Date()) {
        activeSeconds += min(max(0, now.timeIntervalSince(last)), idleCap)
        last = now
    }

    /// Whole minutes, rounded; 0 for a glance under 5 seconds, otherwise at least 1.
    func minutes(at now: Date = Date()) -> Int {
        let total = activeSeconds + min(max(0, now.timeIntervalSince(last)), idleCap)
        return total < 5 ? 0 : max(1, Int((total / 60).rounded()))
    }
}
