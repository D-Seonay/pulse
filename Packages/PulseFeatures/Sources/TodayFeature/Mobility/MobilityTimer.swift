import Foundation

/// The timer of the mobility session: twenty minutes, pausable. Pure: every date is a parameter, no clock is read here.
struct MobilityTimer: Sendable, Equatable {
    static let duration: TimeInterval = 1200

    enum Phase: Sendable, Equatable {
        case ready
        case running(since: Date, elapsedBefore: TimeInterval)
        case paused(elapsed: TimeInterval)
        case finished
    }

    private(set) var phase: Phase

    init() {
        phase = .ready
    }

    /// Starts the timer, or resumes it after a pause; no effect in the other phases.
    mutating func start(at date: Date) {
        switch phase {
        case .ready: phase = .running(since: date, elapsedBefore: 0)
        case .paused(let elapsed): phase = .running(since: date, elapsedBefore: elapsed)
        case .running, .finished: break
        }
    }

    /// Freezes the elapsed time; no effect unless the timer is running.
    mutating func pause(at date: Date) {
        guard case .running = phase else { return }
        phase = .paused(elapsed: elapsed(at: date))
    }

    /// Finishes right away, whatever time is left.
    mutating func finish() {
        phase = .finished
    }

    /// The time left, bounded between 0 and twenty minutes.
    func remaining(at date: Date) -> TimeInterval {
        phase == .finished ? 0 : max(0, Self.duration - elapsed(at: date))
    }

    func isOver(at date: Date) -> Bool {
        phase == .finished || remaining(at: date) <= 0
    }

    /// True while the countdown runs: the sheet cannot be swiped away and the screen stays on. False when paused, before
    /// the start and once finished.
    var isRunning: Bool {
        if case .running = phase { true } else { false }
    }

    /// « 18:55 »: started seconds count in full, so 0.4 s is written « 00:01 ».
    static func clockText(_ remaining: TimeInterval) -> String {
        let seconds = Int(max(0, min(remaining, duration)).rounded(.up))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func elapsed(at date: Date) -> TimeInterval {
        switch phase {
        case .ready: 0
        case .running(let since, let elapsedBefore): elapsedBefore + max(0, date.timeIntervalSince(since))
        case .paused(let elapsed): elapsed
        case .finished: Self.duration
        }
    }
}
