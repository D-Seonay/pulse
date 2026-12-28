import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

/// « Noter une activité »: the draft, then saving it. The clock is Monday November 2, 2026 at 9:00.
struct ActivityDraftTests {
    private let calendar = TrainClock.calendar
    private let now = TrainClock.date(day: 2, hour: 9)

    private func draft(_ type: ActivityType? = .pilates, startHour: Int = 7, minutes: Int = 60) -> ActivityDraft {
        var draft = ActivityDraft(day: now, startTime: TrainClock.date(day: 2, hour: startHour), durationMinutes: minutes)
        if let type { draft.choose(type, rpeWasPicked: false) }
        return draft
    }

    @Test func theInitialDraftEndsAtTheLastFullHourWithoutASport() {
        let draft = ActivityDraft.initial(now: now.addingTimeInterval(10 * 60), calendar: calendar)
        #expect(draft.type == nil && draft.durationMinutes == 60)
        #expect(draft.start(calendar: calendar) == TrainClock.date(day: 2, hour: 8))
        #expect(draft.problem(now: now, calendar: calendar) == "Choisis une activité.")
        #expect(draft.session(now: now, calendar: calendar) == nil)
    }

    @Test func choosingASportProposesItsEffortUntilOneIsPicked() {
        var draft = draft(nil)
        draft.choose(.pilates, rpeWasPicked: false)
        #expect(draft.rpe == 2)
        draft.choose(.football, rpeWasPicked: false)
        #expect(draft.rpe == 6)
        draft.rpe = 8
        draft.choose(.golf, rpeWasPicked: true)
        #expect(draft.type == .golf && draft.rpe == 8)
    }

    @Test func anActivityNotOverYetCannotBeSaved() {
        #expect(draft(startHour: 10).problem(now: now, calendar: calendar) == "L'heure de début doit être passée.")
        let unfinished = draft(startHour: 8, minutes: 90)
        #expect(unfinished.problem(now: now, calendar: calendar)?.hasPrefix("L'activité doit être finie") == true)
        #expect(unfinished.session(now: now, calendar: calendar) == nil)
    }

    @Test func theSessionIsAFinishedActivityWithItsEffort() throws {
        var draft = draft(.swimming, startHour: 7, minutes: 45)
        draft.rpe = 6
        draft.note = "  Crawl, 40 longueurs \n"
        let session = try #require(draft.session(now: now, calendar: calendar))
        #expect(session.kind == .activity && session.activityType == .swimming && session.source == .pulse)
        #expect(session.status == .completed && session.title == "Natation")
        #expect(session.startedAt == TrainClock.date(day: 2, hour: 7))
        #expect(session.endedAt == session.startedAt.addingTimeInterval(45 * 60) && session.durationMinutes == 45)
        #expect(session.overallRPE == 6 && session.note == "Crawl, 40 longueurs")
    }

    @Test func anOtherActivityTakesTheTypedName() throws {
        var other = draft(.other)
        other.customName = "  Paddle  "
        #expect(try #require(other.session(now: now, calendar: calendar)).title == "Paddle")
        other.customName = " "
        #expect(try #require(other.session(now: now, calendar: calendar)).title == "Autre activité")
        // The name is ignored for a sport of the list.
        var golf = draft(.golf)
        golf.customName = "Paddle"
        #expect(try #require(golf.session(now: now, calendar: calendar)).title == "Golf")
    }
}

@MainActor
struct ActivityLogTests {
    @Test func savingAnActivityStoresItWritesItToHealthAndTellsTheOtherTabs() async throws {
        let writer = StubWorkoutHealthWriter()
        let fixture = TrainFixture(healthWriter: writer)
        try await fixture.profiles.save(UserProfile(weightKg: 60, createdAt: fixture.now, updatedAt: fixture.now))
        let changes = ChangeCounter()
        let model = TrainModel(environment: changes.environment(of: fixture))
        var draft = ActivityDraft(day: fixture.now, startTime: TrainClock.date(day: 2, hour: 7), durationMinutes: 60)
        draft.choose(.pilates, rpeWasPicked: false)

        let saved = try #require(try await model.logActivity(draft))
        let stored = try #require(try await fixture.environment.workouts.session(id: saved.id))
        #expect(stored.kind == .activity && stored.activityType == .pilates && stored.overallRPE == 2)
        #expect(changes.calls == 1)
        let entry = try #require(await writer.saved.values.first)
        // 3 MET × 60 kg × 1 h, as a Pilates workout.
        #expect(entry.activityType == .pilates && entry.energyKcal == 180)
        #expect(stored.healthKitUUID != nil)
    }

    @Test func aDraftWithoutASportSavesNothing() async throws {
        let fixture = TrainFixture()
        let model = TrainModel(environment: fixture.environment)
        let draft = ActivityDraft(day: fixture.now, startTime: TrainClock.date(day: 2, hour: 7), durationMinutes: 60)
        #expect(try await model.logActivity(draft) == nil)
        #expect(try await fixture.environment.workouts.sessions(from: .distantPast, to: .distantFuture).isEmpty)
    }

    @Test func thePickerPutsTheSportsDoneLatelyFirst() async throws {
        let fixture = TrainFixture()
        let model = TrainModel(environment: fixture.environment)
        for (type, day) in [(ActivityType.golf, 1), (.climbing, 2)] {
            var draft = ActivityDraft(day: TrainClock.date(day: day, hour: 0), startTime: TrainClock.date(day: 2, hour: 7),
                                      durationMinutes: 60)
            draft.choose(type, rpeWasPicked: false)
            try await model.logActivity(draft)
        }
        let order = await model.activityPickerOrder()
        #expect(Array(order.prefix(3)) == [.climbing, .golf, .pilates])
        #expect(order.last == .other && order.count == ActivityType.allCases.count)
    }
}
