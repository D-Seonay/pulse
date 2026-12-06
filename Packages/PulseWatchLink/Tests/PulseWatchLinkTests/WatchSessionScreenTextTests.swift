import Foundation
@testable import PulseWatchLink
import Testing

private let fr = Locale(identifier: "fr_FR")
private let en = Locale(identifier: "en_US")

private func set(load: WatchLoadKind = .external, tracksDuration: Bool = false) -> WatchSet {
    WatchSet(
        setID: UUID(), exerciseName: "Développé couché", number: 2, count: 4, kind: .working, load: load,
        tracksDuration: tracksDuration, weightKg: 70, reps: 5, durationSeconds: nil, isEdited: false, incrementKg: 2.5,
        lastWeightKg: nil, lastReps: nil, lastDurationSeconds: nil
    )
}

/// Les textes des écrans de la montre : titres, boutons, valeurs une à une et leurs étiquettes VoiceOver.
@Suite struct WatchSessionScreenTextTests {
    @Test func fieldsFollowTheExercise() {
        #expect(WatchCrownStepper.fields(in: set()) == [.weight, .reps])
        #expect(WatchCrownStepper.fields(in: set(load: .bodyweight, tracksDuration: true)) == [.weight, .duration])
    }

    @Test func fieldTextWritesOneValue() {
        let bench = set()
        #expect(WatchSessionText.fieldText(.weight, in: bench, weightKg: 72.5, reps: nil, durationSeconds: nil, locale: fr) == "72,5 kg")
        #expect(WatchSessionText.fieldText(.weight, in: bench, weightKg: nil, reps: nil, durationSeconds: nil, locale: fr) == "— kg")
        #expect(WatchSessionText.fieldText(.reps, in: bench, weightKg: nil, reps: 5, durationSeconds: nil, locale: fr) == "5")
        #expect(WatchSessionText.fieldText(.reps, in: bench, weightKg: nil, reps: nil, durationSeconds: nil, locale: fr) == "—")
        let timed = set(load: .bodyweight, tracksDuration: true)
        #expect(WatchSessionText.fieldText(.duration, in: timed, weightKg: nil, reps: nil, durationSeconds: 45, locale: fr) == "45 s")
        #expect(WatchSessionText.fieldText(.weight, in: timed, weightKg: nil, reps: nil, durationSeconds: 45, locale: fr) == "+0 kg")
        let assisted = set(load: .assisted)
        #expect(WatchSessionText.fieldText(.weight, in: assisted, weightKg: 20, reps: nil, durationSeconds: nil, locale: fr) == "−20 kg")
        #expect(
            WatchSessionText.fieldText(.weight, in: bench, weightKg: 61.2349, reps: nil, durationSeconds: nil, unit: .lb, locale: fr)
                == "135 lb"
        )
    }

    @Test func fieldNamesAndSpokenValues() {
        let bench = set()
        #expect(WatchSessionText.fieldName(.weight, in: bench, locale: fr) == "Charge")
        #expect(WatchSessionText.fieldName(.weight, in: set(load: .bodyweight), locale: fr) == "Lest")
        #expect(WatchSessionText.fieldName(.weight, in: set(load: .assisted), locale: fr) == "Assistance")
        #expect(WatchSessionText.fieldName(.reps, in: bench, locale: fr) == "Répétitions")
        #expect(WatchSessionText.fieldName(.duration, in: bench, locale: fr) == "Durée")
        let spoken = { (field: WatchValueField, set: WatchSet, weight: Double?, reps: Int?, duration: Int?) in
            WatchSessionText.spokenFieldValue(field, in: set, weightKg: weight, reps: reps, durationSeconds: duration, locale: fr)
        }
        #expect(spoken(.weight, bench, 70, nil, nil) == "70 kilos")
        #expect(spoken(.weight, bench, nil, nil, nil) == "à renseigner")
        #expect(spoken(.weight, set(load: .bodyweight), nil, nil, nil) == "0 kilo")
        #expect(spoken(.reps, bench, nil, 1, nil) == "1 répétition")
        #expect(spoken(.reps, bench, nil, nil, nil) == "à renseigner")
        #expect(spoken(.duration, bench, nil, nil, 90) == "1 minute 30")
    }

    @Test func buttonsAndTitles() {
        #expect(WatchSessionText.sessionEnded(in: fr) == "Séance terminée")
        #expect(WatchSessionText.rest(in: fr) == "Repos")
        #expect(WatchSessionText.next(in: fr) == "Ensuite")
        #expect(WatchSessionText.validate(in: fr) == "Valider")
        #expect(WatchSessionText.sending(in: fr) == "Envoi…")
        #expect(WatchSessionText.skip(in: fr) == "Passer")
        #expect(WatchSessionText.spokenSkip(in: fr) == "Passer le repos")
        #expect(WatchSessionText.spokenMinus30(in: fr) == "Retirer 30 secondes de repos")
        #expect(WatchSessionText.spokenPlus30(in: fr) == "Ajouter 30 secondes de repos")
        #expect(WatchSessionText.minus30 == "−30")
        #expect(WatchSessionText.healthContinue(in: fr) == "Continuer")
        #expect(WatchSessionText.healthDenied(in: fr) == "Sans Santé, la montre ne vibre pas poignet baissé")
        #expect(WatchSessionText.unreachableReason(in: fr) == "Rapproche-toi de ton iPhone pour envoyer")
        #expect(WatchSessionText.sessionDuration(in: fr) == "Durée de la séance")
        #expect(WatchSessionText.setValidated(in: fr) == "Série validée")
        #expect(WatchSessionText.proposedHint(in: fr) == "Proposé par l'iPhone")
    }

    @Test func restEndTimeAndHeartRate() throws {
        let date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 18, minute: 42)))
        #expect(WatchSessionText.restEndsAt(date, locale: fr) == "fin à 18:42")
        #expect(WatchSessionText.restEndsAt(date, locale: en).hasPrefix("ends at 6:42"))
        #expect(WatchSessionText.heartRate(127.6, locale: fr) == "♥ 128")
        #expect(WatchSessionText.spokenHeartRate(128, locale: fr) == "Fréquence cardiaque, 128 battements par minute")
        #expect(WatchSessionText.spokenHeartRate(128, locale: en) == "Heart rate, 128 beats per minute")
    }

    @Test func screenTextsFollowTheEnglishLocale() {
        #expect(WatchSessionText.sessionEnded(in: en) == "Workout complete")
        #expect(WatchSessionText.validate(in: en) == "Validate")
        #expect(WatchSessionText.setValidated(in: en) == "Set completed")
        #expect(WatchSessionText.proposedHint(in: en) == "Suggested by your iPhone")
        #expect(WatchSessionText.fieldName(.weight, in: set(load: .bodyweight), locale: en) == "Added weight")
        #expect(
            WatchSessionText.spokenFieldValue(.weight, in: set(), weightKg: nil, reps: nil, durationSeconds: nil, locale: en)
                == "to fill in"
        )
    }
}
