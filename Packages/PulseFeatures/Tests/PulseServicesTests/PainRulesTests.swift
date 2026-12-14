import Foundation
import PulseDomain
import PulseServices
import Testing

/// Les règles des douleurs en cours d'année (#245) : zones à ménager, question tous les trois jours, conseil de consulter,
/// reprise allégée après la guérison.
struct PainRulesTests {
    private let calendar = TestClock.calendar

    private func date(_ text: String) -> Date { TestClock.date(text) }

    private func episode(_ area: PainArea, _ intensity: PainIntensity = .pain, started: String = "2026-11-02T08:00",
                         asked: String? = nil, healed: String? = nil) -> PainEpisode {
        PainEpisode(area: area, intensity: intensity, startedAt: date(started), lastAskedAt: asked.map(date),
                    healedAt: healed.map(date), createdAt: date(started), updatedAt: date(started))
    }

    @Test func theEffectiveAreasAddTheActiveEpisodesToTheProfile() {
        let profile = UserProfile(painAreas: [.knees], createdAt: .t0, updatedAt: .t0)
        let episodes = [episode(.shoulders), episode(.wrists, healed: "2026-11-03T08:00")]
        #expect(PainRules.activeAreas(episodes) == [.shoulders])
        #expect(PainRules.effectiveAreas(profile: profile, episodes: episodes) == [.knees, .shoulders])
        #expect(PainRules.effectiveAreas(profile: nil, episodes: []) == [])
    }

    @Test func theQuestionComesBackEveryThreeCalendarDays() {
        let fresh = episode(.shoulders, started: "2026-11-02T21:00")
        #expect(PainRules.followUpDue([fresh], now: date("2026-11-04T23:00"), calendar: calendar) == nil)
        // Trois jours de calendrier, même si 72 heures ne sont pas tout à fait passées.
        #expect(PainRules.followUpDue([fresh], now: date("2026-11-05T07:00"), calendar: calendar)?.id == fresh.id)
        let answered = PainRules.answering(fresh, with: .better, now: date("2026-11-05T07:00"))
        #expect(answered.isActive && answered.lastAskedAt == date("2026-11-05T07:00"))
        #expect(PainRules.followUpDue([answered], now: date("2026-11-07T07:00"), calendar: calendar) == nil)
        #expect(PainRules.followUpDue([answered], now: date("2026-11-08T07:00"), calendar: calendar)?.id == fresh.id)
    }

    @Test func theOldestActiveEpisodeIsAskedFirstAndAHealedOneNever() {
        let knee = episode(.knees, started: "2026-11-01T08:00")
        let shoulder = episode(.shoulders, started: "2026-10-30T08:00", healed: "2026-11-01T08:00")
        let wrist = episode(.wrists, started: "2026-10-31T08:00")
        #expect(PainRules.followUpDue([knee, shoulder, wrist], now: date("2026-11-10T08:00"), calendar: calendar)?.id == wrist.id)
        #expect(PainRules.followUpDue([shoulder], now: date("2026-11-10T08:00"), calendar: calendar) == nil)
    }

    @Test func healedClosesTheEpisode() {
        let healed = PainRules.answering(episode(.knees), with: .healed, now: date("2026-11-05T08:00"))
        #expect(!healed.isActive && healed.healedAt == date("2026-11-05T08:00") && healed.lastAskedAt == healed.healedAt)
        #expect(PainRules.answering(episode(.knees), with: .same, now: date("2026-11-05T08:00")).healedAt == nil)
    }

    @Test func pulseAdvisesToConsultWhenTheZoneIsUnusableOrAfterTwoWeeks() {
        let now = date("2026-11-15T08:00")
        #expect(PainRules.advisesConsulting(episode(.knees, .unusable, started: "2026-11-15T07:00"), now: now, calendar: calendar))
        #expect(!PainRules.advisesConsulting(episode(.knees, started: "2026-11-02T08:00"), now: now, calendar: calendar))
        #expect(PainRules.advisesConsulting(episode(.knees, started: "2026-11-01T08:00"), now: now, calendar: calendar))
        #expect(!PainRules.advisesConsulting(episode(.knees, .unusable, started: "2026-11-01T08:00", healed: "2026-11-10T08:00"),
                                             now: now, calendar: calendar))
        #expect(PainRules.days(of: episode(.knees, started: "2026-11-01T08:00", healed: "2026-11-07T20:00"), now: now,
                               calendar: calendar) == 6)
    }

    @Test func anExerciseSetAsideReturnsLighterOnceAfterTheHealing() {
        let healed = episode(.shoulders, started: "2026-10-25T08:00", healed: "2026-10-30T08:00")
        let now = date("2026-11-02T08:00")
        func area(_ risks: [PainArea], lastDone: String?, episodes: [PainEpisode]? = nil, at: Date? = nil) -> PainArea? {
            PainRules.returningArea(riskAreas: risks, episodes: episodes ?? [healed], lastDoneAt: lastDone.map(date),
                                    now: at ?? now, calendar: calendar)
        }
        #expect(area([.shoulders], lastDone: "2026-10-20T08:00") == .shoulders)
        #expect(area([.shoulders], lastDone: nil) == .shoulders)
        // Déjà refait depuis la guérison : la reprise a eu lieu.
        #expect(area([.shoulders], lastDone: "2026-10-31T08:00") == nil)
        // Un exercice qui ne sollicite pas la zone, une guérison trop ancienne, une zone de nouveau douloureuse : pas de reprise.
        #expect(area([.knees], lastDone: "2026-10-20T08:00") == nil)
        #expect(area([.shoulders], lastDone: "2026-10-20T08:00", at: date("2026-11-28T08:00")) == nil)
        #expect(area([.shoulders], lastDone: "2026-10-20T08:00", episodes: [healed, episode(.shoulders)]) == nil)
    }
}
