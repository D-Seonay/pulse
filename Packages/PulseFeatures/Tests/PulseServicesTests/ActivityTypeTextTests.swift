import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing

/// The sports of « Noter une activité »: names, picker order, and how a logged activity weighs in the load and in Apple Health.
struct ActivityTypeTextTests {
    private let start = TestClock.date("2026-11-02T08:00")

    private func activity(_ type: ActivityType, daysAgo: Int = 0, rpe: Double? = nil) -> WorkoutSession {
        let begin = start.addingTimeInterval(-Double(daysAgo) * 86_400)
        return WorkoutSession(startedAt: begin, endedAt: begin.addingTimeInterval(3_600), kind: .activity, source: .pulse,
                              status: .completed, title: type.localizedName, overallRPE: rpe ?? type.defaultRPE,
                              durationMinutes: 60, activityType: type, createdAt: begin, updatedAt: begin)
    }

    @Test func everySportHasANameAndASymbol() {
        for type in ActivityType.allCases {
            #expect(!type.localizedName.isEmpty && type.systemImage.hasPrefix("figure."))
        }
        #expect(ActivityType.swimming.localizedName == "Natation")
        #expect(AppLanguage.inEnglish { ActivityType.swimming.localizedName } == "Swimming")
        #expect(AppLanguage.inEnglish { ActivityType.football.localizedName } == "Soccer")
    }

    @Test func thePickerStartsWithTheSportsDoneLatelyAndEndsWithOther() {
        let sessions = [activity(.golf, daysAgo: 5), activity(.tennis, daysAgo: 1), activity(.golf, daysAgo: 2), activity(.other)]
        let order = ActivityType.pickerOrder(recent: sessions)
        #expect(Array(order.prefix(3)) == [.tennis, .golf, .pilates])
        #expect(order.last == .other && Set(order) == Set(ActivityType.allCases) && order.count == ActivityType.allCases.count)
    }

    @Test func aSessionShowsItsSportSymbol() {
        #expect(activity(.yoga).systemImage == "figure.yoga")
        var unknown = activity(.yoga)
        unknown.activityType = nil
        #expect(unknown.systemImage == ActivityType.other.systemImage)
    }

    /// Minutes × the felt effort, with no cap: a Pilates hour at its default effort weighs 120, a football hour at 8 weighs 480.
    @Test func anActivityCountsInTheLoadWithItsEffort() throws {
        let historyStart = start.addingTimeInterval(-40 * 86_400)
        let pilates = (0..<28).map { activity(.pilates, daysAgo: $0) }
        let result = try #require(TrainingLoad.acwr(sessions: pilates, historyStart: historyStart, now: start,
                                                     calendar: TestClock.calendar))
        #expect(result.acute > 0)
        let football = (0..<28).map { activity(.football, daysAgo: $0, rpe: 8) }
        let harder = try #require(TrainingLoad.acwr(sessions: football, historyStart: historyStart, now: start,
                                                     calendar: TestClock.calendar))
        #expect(abs(harder.acute / result.acute - 4) < 0.001)
    }
}
