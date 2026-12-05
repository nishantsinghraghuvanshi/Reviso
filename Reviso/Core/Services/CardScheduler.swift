import Foundation

// Pure spaced-repetition scheduler. Foundation only, so it can be unit-tested
// on the host with no UI, no AppStore and no UserDefaults.
//
// Model (a simplification of stability/difficulty schedulers, NOT FSRS):
//   stability  S  = days until predicted recall falls to 90%
//   difficulty D  = 1...10, higher = harder for this student
//   predicted recall R(t) = 0.9 ^ (t / S)
// The growth constants below are initial guesses. Calibrate them against real
// review logs before trusting them (see REVISO_TECH_STACK_AND_SCHEDULING.md §3.7).

enum Grade: String, Codable, CaseIterable {
    case again, hard, good, easy
}

struct CardMemory: Equatable {
    var stability: Double = 0
    var difficulty: Double = 5
    var repetitions: Int = 0
    var lapses: Int = 0
    /// nil = card is in review (or brand new, see `isNew`). Non-nil = index into learning steps.
    var learningStep: Int? = nil
    var lastReviewedAt: Date? = nil
    var dueAt: Date? = nil

    var isNew: Bool { lastReviewedAt == nil && learningStep == nil }
    var isRelearning: Bool { learningStep != nil && repetitions > 0 }
}

struct SchedulePreview: Equatable {
    /// Interval in days (fractional for minute steps).
    let days: Double
    let label: String
}

enum CardScheduler {
    // MARK: Tunables
    static let learningStepMinutes: [Double] = [10, 24 * 60]
    static let graduatingStability = 3.0
    static let easyGraduatingStability = 4.0
    static let relearnStepMinutes = 10.0
    static let lapseStabilityFactor = 0.3
    static let minimumLapseStability = 0.5
    static let hardFactor = 1.2
    static let easyBonus = 1.3
    static let maxLatenessCredit = 2.0
    static let fuzzMinimumDays = 7.0
    static let fuzzFraction = 0.05
    static let maximumStability = 365.0

    // MARK: Predicted recall
    static func retrievability(_ memory: CardMemory, at now: Date) -> Double {
        guard let last = memory.lastReviewedAt, memory.stability > 0 else { return 0 }
        let t = max(0, now.timeIntervalSince(last) / 86_400)
        return pow(0.9, t / memory.stability)
    }

    static func growth(difficulty: Double) -> Double {
        let d = min(10, max(1, difficulty))
        return 1.3 + 0.2 * (10 - d) / 5
    }

    // MARK: Preview (no side effects, no fuzz)
    static func preview(_ memory: CardMemory, grade: Grade, at now: Date = Date(), calendar: Calendar = .current) -> SchedulePreview {
        let result = next(memory, grade: grade, at: now, fuzz: 0, calendar: calendar)
        let minutes = result.dueAt.map { $0.timeIntervalSince(now) / 60 } ?? 0
        if let step = result.learningStep, minutes < 24 * 60 - 1, step == 0 || result.isRelearning {
            return SchedulePreview(days: max(0, minutes) / 1440, label: "Review in \(Int(max(1, minutes.rounded()))) min")
        }
        let days = Double(calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: result.dueAt ?? now).day ?? 1)
        return SchedulePreview(days: days, label: days <= 1 ? "Review in 1 day" : "Review in \(Int(days)) days")
    }

    // MARK: Transition
    /// `fuzz` is in -1...1; callers pass `Double.random(in: -1...1)`, tests pass fixed values.
    static func next(_ memory: CardMemory, grade: Grade, at now: Date, fuzz: Double = 0, calendar: Calendar = .current) -> CardMemory {
        var m = memory
        m.lastReviewedAt = now

        // Learning (new) and relearning (after a lapse) use short steps.
        if memory.isNew || memory.learningStep != nil {
            return nextInLearning(m, previous: memory, grade: grade, now: now, calendar: calendar)
        }

        // Review phase
        let elapsed = max(0, now.timeIntervalSince(memory.lastReviewedAt ?? now) / 86_400)
        let s = max(memory.stability, 0.1)
        switch grade {
        case .again:
            m.lapses += 1
            m.difficulty = min(10, m.difficulty + 1.0)
            m.stability = max(minimumLapseStability, s * lapseStabilityFactor)
            m.learningStep = 0
            m.dueAt = now.addingTimeInterval(relearnStepMinutes * 60)
        case .hard:
            m.repetitions += 1
            m.difficulty = min(10, m.difficulty + 0.5)
            m.stability = min(maximumStability, max(s * hardFactor, s + 1))
            m.dueAt = dueDate(stability: m.stability, now: now, fuzz: fuzz, calendar: calendar)
        case .good, .easy:
            m.repetitions += 1
            let effective = min(max(elapsed, s), s * maxLatenessCredit)
            var grown = effective * growth(difficulty: memory.difficulty)
            if grade == .easy {
                grown *= easyBonus
                m.difficulty = max(1, m.difficulty - 0.4)
            }
            m.stability = min(maximumStability, max(grown, s + 1))
            m.dueAt = dueDate(stability: m.stability, now: now, fuzz: fuzz, calendar: calendar)
        }
        return m
    }

    private static func nextInLearning(_ m0: CardMemory, previous: CardMemory, grade: Grade, now: Date, calendar: Calendar) -> CardMemory {
        var m = m0
        let relearning = previous.isRelearning

        func scheduleStep(_ step: Int) {
            m.learningStep = step
            m.dueAt = now.addingTimeInterval(learningStepMinutes[step] * 60)
        }
        func graduate(stability: Double) {
            m.learningStep = nil
            m.repetitions += 1
            m.stability = stability
            m.dueAt = dueDate(stability: stability, now: now, fuzz: 0, calendar: calendar)
        }

        if relearning {
            // Memory strength was already reduced at the lapse; keep it.
            switch grade {
            case .again, .hard:
                m.learningStep = 0
                m.dueAt = now.addingTimeInterval(relearnStepMinutes * 60)
            case .good:
                graduate(stability: max(1, previous.stability))
            case .easy:
                graduate(stability: max(2, previous.stability * 1.5))
            }
            return m
        }

        let step = previous.learningStep ?? 0
        let started = previous.learningStep != nil
        switch grade {
        case .again:
            scheduleStep(0)
        case .hard:
            scheduleStep(started ? step : 0)
        case .good:
            if started && step >= learningStepMinutes.count - 1 {
                graduate(stability: graduatingStability)
            } else {
                scheduleStep(started ? step + 1 : 1)
            }
        case .easy:
            graduate(stability: easyGraduatingStability)
        }
        if grade == .again { m.difficulty = min(10, m.difficulty + 0.5) }
        return m
    }

    /// Intervals of 1+ days are anchored to the start of a day so cards and topics agree on "due today".
    private static func dueDate(stability: Double, now: Date, fuzz: Double, calendar: Calendar) -> Date {
        var days = max(1, stability.rounded())
        if days > fuzzMinimumDays {
            let clamped = min(1, max(-1, fuzz))
            days = max(fuzzMinimumDays, (days * (1 + clamped * fuzzFraction)).rounded())
        }
        let start = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: Int(days), to: start) ?? now.addingTimeInterval(days * 86_400)
    }
}
