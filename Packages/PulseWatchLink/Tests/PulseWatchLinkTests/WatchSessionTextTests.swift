import Foundation
@testable import PulseWatchLink
import Testing

private let fr = Locale(identifier: "fr_FR")
private let nbsp = "\u{202F}"

private func set(
    kind: WatchSetKind = .working, load: WatchLoadKind = .external, tracksDuration: Bool = false, number: Int = 2, count: Int = 4
) -> WatchSet {
    WatchSet(
        setID: UUID(), exerciseName: "Développé couché", number: number, count: count, kind: kind, load: load,
        tracksDuration: tracksDuration, weightKg: 70, reps: 5, durationSeconds: nil, isEdited: false, incrementKg: 2.5,
        lastWeightKg: nil, lastReps: nil, lastDurationSeconds: nil
    )
}

@Suite struct WatchSessionTextTests {
    @Test func setTitleNamesTheSetAndWarmups() {
        #expect(WatchSessionText.setTitle(set(), locale: fr) == "Série 2 sur 4")
        #expect(WatchSessionText.setTitle(set(kind: .warmup, number: 1, count: 2), locale: fr) == "Échauffement · série 1 sur 2")
    }

    @Test func valuesShowLoadAndRepetitions() {
        #expect(WatchSessionText.values(set(), weightKg: 70, reps: 5, durationSeconds: nil, locale: fr) == "70 kg × 5")
        #expect(WatchSessionText.values(set(), weightKg: 72.5, reps: 5, durationSeconds: nil, locale: fr) == "72,5 kg × 5")
    }

    @Test func valuesShowAddedWeightAndAssistance() {
        #expect(WatchSessionText.values(set(load: .bodyweight), weightKg: 10, reps: 8, durationSeconds: nil, locale: fr) == "+10 kg × 8")
        #expect(WatchSessionText.values(set(load: .assisted), weightKg: 20, reps: 6, durationSeconds: nil, locale: fr) == "−20 kg × 6")
        #expect(WatchSessionText.values(set(load: .bodyweight), weightKg: nil, reps: 8, durationSeconds: nil, locale: fr) == "8 rép.")
        #expect(WatchSessionText.values(set(load: .bodyweight), weightKg: 0, reps: 8, durationSeconds: nil, locale: fr) == "8 rép.")
    }

    @Test func valuesShowDuration() {
        let timed = set(load: .bodyweight, tracksDuration: true)
        #expect(WatchSessionText.values(timed, weightKg: nil, reps: nil, durationSeconds: 45, locale: fr) == "45 s")
        #expect(WatchSessionText.values(timed, weightKg: 10, reps: nil, durationSeconds: 45, locale: fr) == "+10 kg × 45 s")
    }

    @Test func missingValuesShowADash() {
        #expect(WatchSessionText.values(set(), weightKg: nil, reps: nil, durationSeconds: nil, locale: fr) == "— kg × —")
        #expect(WatchSessionText.values(set(), weightKg: 60, reps: nil, durationSeconds: nil, locale: fr) == "60 kg × —")
    }

    @Test func valuesAreWrittenInPounds() {
        // 135 lb stockées en kilos (61,2349) se relisent « 135 lb ».
        #expect(WatchSessionText.values(set(), weightKg: 61.2349, reps: 5, durationSeconds: nil, unit: .lb, locale: fr) == "135 lb × 5")
        #expect(WatchSessionText.values(set(), weightKg: 100, reps: 5, durationSeconds: nil, unit: .lb, locale: fr) == "220,5 lb × 5")
        #expect(WatchSessionText.values(set(), weightKg: 2.5, reps: 5, durationSeconds: nil, unit: .lb, locale: fr) == "5,5 lb × 5")
    }

    @Test func spokenSetReadsEverythingInWords() {
        #expect(
            WatchSessionText.spokenSet(set(), weightKg: 70, reps: 5, durationSeconds: nil, locale: fr)
                == "Développé couché, série 2 sur 4, 70 kilos, 5 répétitions"
        )
        #expect(
            WatchSessionText.spokenSet(set(), weightKg: 1, reps: 1, durationSeconds: nil, locale: fr)
                == "Développé couché, série 2 sur 4, 1 kilo, 1 répétition"
        )
        #expect(
            WatchSessionText.spokenSet(set(kind: .warmup, number: 1, count: 2), weightKg: 40, reps: 8, durationSeconds: nil, locale: fr)
                == "Développé couché, échauffement, série 1 sur 2, 40 kilos, 8 répétitions"
        )
    }

    @Test func spokenSetHandlesPoundsAndThousands() {
        #expect(
            WatchSessionText.spokenSet(set(), weightKg: 61.2349, reps: 5, durationSeconds: nil, unit: .lb, locale: fr)
                == "Développé couché, série 2 sur 4, 135 livres, 5 répétitions"
        )
        #expect(
            WatchSessionText.spokenSet(set(), weightKg: 0.4536, reps: 5, durationSeconds: nil, unit: .lb, locale: fr)
                == "Développé couché, série 2 sur 4, 1 livre, 5 répétitions"
        )
        #expect(
            WatchSessionText.spokenSet(set(), weightKg: 1_250, reps: 1, durationSeconds: nil, locale: fr)
                == "Développé couché, série 2 sur 4, 1\(nbsp)250 kilos, 1 répétition"
        )
    }

    @Test func spokenSetNamesAddedWeightAssistanceAndDuration() {
        let timed = set(load: .bodyweight, tracksDuration: true)
        #expect(
            WatchSessionText.spokenSet(set(load: .bodyweight), weightKg: 10, reps: 8, durationSeconds: nil, locale: fr)
                == "Développé couché, série 2 sur 4, lest de 10 kilos, 8 répétitions"
        )
        #expect(
            WatchSessionText.spokenSet(set(load: .assisted), weightKg: 20, reps: 6, durationSeconds: nil, locale: fr)
                == "Développé couché, série 2 sur 4, assistance de 20 kilos, 6 répétitions"
        )
        #expect(
            WatchSessionText.spokenSet(timed, weightKg: nil, reps: nil, durationSeconds: 90, locale: fr)
                == "Développé couché, série 2 sur 4, 1 minute 30"
        )
        #expect(
            WatchSessionText.spokenSet(timed, weightKg: nil, reps: nil, durationSeconds: 1, locale: fr)
                == "Développé couché, série 2 sur 4, 1 seconde"
        )
    }

    @Test func spokenSetSaysWhatIsMissing() {
        #expect(
            WatchSessionText.spokenSet(set(), weightKg: nil, reps: nil, durationSeconds: nil, locale: fr)
                == "Développé couché, série 2 sur 4, charge à renseigner, répétitions à renseigner"
        )
    }

    @Test func spokenValidateAndRest() {
        #expect(WatchSessionText.spokenValidate(set(), locale: fr) == "Valider la série 2")
        #expect(WatchSessionText.spokenRest(remaining: 102, locale: fr) == "Repos, 1 minute 42 restantes")
        #expect(WatchSessionText.spokenRest(remaining: 45, locale: fr) == "Repos, 45 secondes restantes")
        #expect(WatchSessionText.spokenRest(remaining: 60, locale: fr) == "Repos, 1 minute restante")
        #expect(WatchSessionText.spokenRest(remaining: 120, locale: fr) == "Repos, 2 minutes restantes")
        #expect(WatchSessionText.spokenRest(remaining: 0.4, locale: fr) == "Repos, 0 seconde restante")
    }

    @Test func restEndedAnnouncementNamesTheNextSet() {
        let next = "Développé couché, série 3"
        #expect(WatchSessionText.restEndedAnnouncement(nextSet: next, locale: fr) == "Repos terminé. \(next)")
        #expect(WatchSessionText.restEndedAnnouncement(nextSet: nil, locale: fr) == "Repos terminé")
    }

    @Test func fixedMessages() {
        #expect(WatchSessionText.unreachable(in: fr) == "iPhone injoignable")
        #expect(WatchSessionText.notSent(in: fr) == "Non envoyé")
        #expect(WatchSessionText.noSession(in: fr) == "Aucune séance en cours")
        #expect(WatchSessionText.startOnPhone(in: fr) == "Démarre ta séance sur l'iPhone")
        #expect(WatchSessionText.allSetsDone(in: fr) == "Toutes les séries sont faites")
        #expect(WatchSessionText.finishOnPhone(in: fr) == "Termine la séance sur l'iPhone")
        #expect(WatchSessionText.updateBothApps(in: fr) == "Mets Pulse à jour sur tes deux appareils")
        #expect(WatchSessionText.sessionWaitingOnPhone(in: fr) == "Séance en attente sur l'iPhone")
    }

    @Test func textsFollowTheEnglishLocale() {
        let en = Locale(identifier: "en_US")
        #expect(WatchSessionText.setTitle(set(), locale: en) == "Set 2 of 4")
        let spoken = WatchSessionText.spokenSet(set(), weightKg: 1, reps: 1, durationSeconds: nil, locale: en)
        #expect(spoken == "Développé couché, set 2 of 4, 1 kilogram, 1 rep")
        #expect(WatchSessionText.spokenRest(remaining: 102, locale: en) == "Rest, 1 minute 42 remaining")
        #expect(WatchSessionText.unreachable(in: en) == "iPhone unreachable")
        #expect(WatchSessionText.sessionWaitingOnPhone(in: en) == "Session waiting on iPhone")
        #expect(WatchSessionText.startOnPhone(in: en) == "Start your session on your iPhone")
        #expect(WatchSessionText.values(set(), weightKg: 72.5, reps: 5, durationSeconds: nil, locale: en) == "72.5 kg × 5")
    }
}
