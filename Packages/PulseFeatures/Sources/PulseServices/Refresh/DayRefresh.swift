import Foundation
import PulseDomain
import PulseRecoveryEngine

/// What the day refresh read and decided, for the Today screen.
public struct DayRefresh: Sendable, Equatable {
    public var profile: UserProfile?
    public var nights: [NightSample]
    /// When the Apple Health read that produced `nights` happened; nil if it failed (the nights then come from the cache).
    public var readAt: Date?
    public var plannedDay: PlannedDay
    /// Nil if the score computation failed.
    public var score: TodayScore?
    public var session: TodaySession
    /// Today's check-in: the one behind the estimated score, or the feel answer added to the measured score.
    public var checkIn: CheckIn?
    /// The active program, read again; `nil` with no active program or if it could not be read.
    public var program: Program?

    /// Today's cycle phase, when « Tenir compte de mon cycle » is on and a phase can be estimated (#243).
    public var cycle: CycleContext?
    /// The luteal nights older than `nights` that the score was compared to (#278); the « Pourquoi » screen reads them again
    /// to say the same thing as the score.
    public var cycleNights: [NightSample]

    /// All the nights the score read, in chronological order: `cycleNights` then `nights`.
    public var allNights: [NightSample] { cycleNights + nights }

    public init(profile: UserProfile?, nights: [NightSample], readAt: Date?, plannedDay: PlannedDay, score: TodayScore?,
                session: TodaySession, checkIn: CheckIn?, program: Program? = nil,
                cycle: CycleContext? = nil, cycleNights: [NightSample] = []) {
        self.profile = profile
        self.nights = nights
        self.readAt = readAt
        self.plannedDay = plannedDay
        self.score = score
        self.session = session
        self.checkIn = checkIn
        self.program = program
        self.cycle = cycle
        self.cycleNights = cycleNights
    }

    /// A refresh that read nothing: no nights, no program, no score.
    static func empty(profile: UserProfile?) -> DayRefresh {
        DayRefresh(profile: profile, nights: [], readAt: nil, plannedDay: .noProgram, score: nil,
                   session: TodaySession(plannedDay: .noProgram, recovery: nil), checkIn: nil)
    }
}
