import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseLocaleTesting
import PulseRecoveryEngine
import PulseServices
import Testing

/// Les textes de l'écran de séance, construits par des fonctions pures : colonnes, étiquettes VoiceOver, en-tête et repos.
@Suite struct LiveSessionTextTests {
    private func set(weight: Double? = nil, reps: Int? = nil, seconds: Int? = nil, type: SetType = .working) -> LiveSet {
        var set = LiveSet(proposed: ProposedSet(weightKg: weight, reps: reps, durationSeconds: seconds), previous: nil)
        set.setType = type
        return set
    }

    // MARK: Colonne de charge

    @Test func weightColumnFollowsTheLoadKind() {
        #expect(LiveSetRow.weightColumnTitle(for: .external) == "kg")
        #expect(LiveSetRow.weightColumnTitle(for: .bodyweight) == "+kg")
        #expect(LiveSetRow.weightColumnTitle(for: .assisted) == "\u{2212}kg")
    }

    @Test func weightIsWrittenTheFrenchWay() {
        #expect(LiveSetRow.weightText(62.5, loadKind: .external) == "62,5")
        #expect(LiveSetRow.weightText(70, loadKind: .external) == "70")
        #expect(LiveSetRow.weightText(nil, loadKind: .external) == "\u{2013}")
        #expect(LiveSetRow.weightText(nil, loadKind: .bodyweight) == "0")
        #expect(LiveSetRow.weightText(nil, loadKind: .assisted) == "0")
    }

    @Test func setBadgeShowsTheTypeLetter() {
        #expect(LiveSetRow.badge(for: .working, index: 2) == "3")
        #expect(LiveSetRow.badge(for: .warmup, index: 0) == "É")
        #expect(LiveSetRow.badge(for: .drop, index: 3) == "D")
        #expect(LiveSetRow.badge(for: .failure, index: 3) == "X")
    }

    /// Issue #267 : en anglais, la pastille d'échauffement est « W » (warm-up), l'échec « F » (failure).
    @Test func setBadgeFollowsTheAppLanguage() {
        AppLanguage.inEnglish {
            #expect(LiveSetRow.badge(for: .working, index: 2) == "3")
            #expect(LiveSetRow.badge(for: .warmup, index: 0) == "W")
            #expect(LiveSetRow.badge(for: .drop, index: 3) == "D")
            #expect(LiveSetRow.badge(for: .failure, index: 3) == "F")
        }
    }

    // MARK: VoiceOver

    @Test func aProposedSetIsReadInFull() {
        let text = LiveSetRow.accessibilityText(for: set(weight: 70, reps: 5), index: 1, loadKind: .external)
        #expect(text == "Série 2, proposé 70 kilos, 5 répétitions, non validée")
    }

    @Test func anEditedSetDropsTheWordProposed() {
        var edited = set(weight: 70, reps: 5)
        edited.weightKg = 72.5
        edited.isEdited = true
        let text = LiveSetRow.accessibilityText(for: edited, index: 0, loadKind: .external)
        #expect(text == "Série 1, 72,5 kilos, 5 répétitions, non validée")
    }

    @Test func aValidatedSetSaysItsRPE() {
        var done = set(weight: 70, reps: 5)
        done.rpe = 8.5
        done.completedAt = LiveClock.date("2026-11-02T08:30")
        let text = LiveSetRow.accessibilityText(for: done, index: 2, loadKind: .external)
        #expect(text == "Série 3, 70 kilos, 5 répétitions, RPE 8,5, validée")
    }

    @Test func aSetThatReachesItsGoalSaysSo() {
        var done = set(weight: 70, reps: 5)
        done.completedAt = LiveClock.date("2026-11-02T08:30")
        let text = LiveSetRow.accessibilityText(for: done, index: 0, loadKind: .external, reachesGoal: true)
        #expect(text == "Série 1, 70 kilos, 5 répétitions, validée, objectif atteint")
    }

    @Test func aSetThatReachesTheLongTermGoalSaysSo() {
        var done = set(weight: 100, reps: 5)
        done.completedAt = LiveClock.date("2026-11-02T08:30")
        let text = LiveSetRow.accessibilityText(for: done, index: 1, loadKind: .external, reachesLongTermGoal: true)
        #expect(text == "Série 2, 100 kilos, 5 répétitions, validée, objectif à long terme atteint")
        let both = LiveSetRow.accessibilityText(for: done, index: 1, loadKind: .external, reachesGoal: true,
                                                reachesLongTermGoal: true)
        #expect(both == "Série 2, 100 kilos, 5 répétitions, validée, objectif atteint, objectif à long terme atteint")
    }

    @Test func singularsAndTypes() {
        let text = LiveSetRow.accessibilityText(for: set(weight: 1, reps: 1, type: .warmup), index: 0, loadKind: .external)
        #expect(text == "Série 1, échauffement, proposé 1 kilo, 1 répétition, non validée")
        let drop = LiveSetRow.accessibilityText(for: set(weight: 15, reps: 10, type: .drop), index: 3, loadKind: .external)
        #expect(drop == "Série 4, dégressive, proposé 15 kilos, 10 répétitions, non validée")
        let failure = LiveSetRow.accessibilityText(for: set(weight: 15, reps: 10, type: .failure), index: 3, loadKind: .external)
        #expect(failure == "Série 4, à l'échec, proposé 15 kilos, 10 répétitions, non validée")
    }

    @Test func bodyweightAndAssistedLoadsAreNamed() {
        let weighted = LiveSetRow.accessibilityText(for: set(weight: 10, reps: 8), index: 0, loadKind: .bodyweight)
        #expect(weighted == "Série 1, proposé lest de 10 kilos, 8 répétitions, non validée")
        let bare = LiveSetRow.accessibilityText(for: set(weight: 0, reps: 12), index: 0, loadKind: .bodyweight)
        #expect(bare == "Série 1, proposé 12 répétitions, non validée")
        let assisted = LiveSetRow.accessibilityText(for: set(weight: 20, reps: 6), index: 0, loadKind: .assisted)
        #expect(assisted == "Série 1, proposé assistance de 20 kilos, 6 répétitions, non validée")
    }

    @Test func durationsAreReadInSeconds() {
        let text = LiveSetRow.accessibilityText(for: set(seconds: 30), index: 0, loadKind: .bodyweight, tracksDuration: true)
        #expect(text == "Série 1, proposé 30 secondes, non validée")
        let single = LiveSetRow.accessibilityText(for: set(seconds: 1), index: 0, loadKind: .bodyweight, tracksDuration: true)
        #expect(single == "Série 1, proposé 1 seconde, non validée")
    }

    @Test func missingValuesAreAskedFor() {
        let text = LiveSetRow.accessibilityText(for: set(), index: 0, loadKind: .external)
        #expect(text == "Série 1, charge à saisir, répétitions à saisir, non validée")
    }

    // MARK: En-tête

    @Test func headerShowsTheProgressAndTheTonnage() {
        #expect(LiveHeader.progressText(done: 4, planned: 14) == "4 / 14")
        #expect(LiveHeader.progressAccessibilityText(done: 4, planned: 14) == "4 séries faites sur 14")
        #expect(LiveHeader.progressAccessibilityText(done: 1, planned: 1) == "1 série faite sur 1")
        // Les milliers sont séparés comme ailleurs dans l'app (espace fine insécable en français).
        #expect(LiveHeader.tonnageText(kg: 1_240).replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ") == "1 240 kg")
        #expect(LiveHeader.tonnageText(kg: 62.5) == "62,5 kg")
        #expect(LiveHeader.tonnageText(kg: 0) == "0 kg")
    }

    // MARK: Carte d'exercice

    @Test func exerciseCardTexts() {
        #expect(LiveExerciseCard.rpeCapText(7.5) == "RPE 7,5 max")
        #expect(LiveExerciseCard.rpeCapText(8) == "RPE 8 max")
        #expect(LiveExerciseCard.supersetText(label: "A1") == "Super set A1")
        #expect(LiveExerciseCard.supersetText(label: "B3") == "Super set B3")
        #expect(LiveExerciseCard.supersetPartnersText([]) == nil)
        #expect(LiveExerciseCard.supersetPartnersText(["Curl"]) == "avec Curl")
        #expect(LiveExerciseCard.supersetPartnersText(["Curl", "Dips"]) == "avec Curl et Dips")
        let place = SupersetPlace(label: "A1", isFirst: true, isLast: false, partners: ["Curl"])
        #expect(LiveExerciseCard.supersetSpokenText(place) == "Super set A1, avec Curl")
        #expect(LiveExerciseCard.spacingAfter(place) == LiveExerciseCard.joinedSpacing)
        #expect(LiveExerciseCard.spacingAfter(SupersetPlace(label: "A2", isFirst: false, isLast: true, partners: ["Dips"]))
            == LiveExerciseCard.cardSpacing)
        #expect(LiveExerciseCard.spacingAfter(nil) == LiveExerciseCard.cardSpacing)
        #expect(LiveExerciseCard.incrementText(2.5) == "2,5 kg")
        #expect(LiveExerciseCard.incrementText(5) == "5 kg")
    }

    @Test func theRestoreButtonNamesTheLoadOfLastTime() {
        let same = LiveLoadDrop(text: "", originalSets: [ProposedSet(weightKg: 82.5, reps: 8), ProposedSet(weightKg: 82.5, reps: 8)])
        #expect(LiveExerciseDetails.restoreText(same) == "Remettre 82,5 kg")
        let ramp = LiveLoadDrop(text: "", originalSets: [ProposedSet(weightKg: 60, reps: 10), ProposedSet(weightKg: 70, reps: 5)])
        #expect(LiveExerciseDetails.restoreText(ramp) == "Remettre les charges")
    }

    // MARK: Repos

    private func session() -> LiveSession {
        let bench = LiveExercise(
            exercise: .content(id: "bench-press-barbell"), name: "Développé couché", loadKind: .external, tracksDuration: false,
            isBarbell: true,
            incrementKg: 2.5, restSeconds: 120,
            sets: [LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), previous: nil),
                   LiveSet(proposed: ProposedSet(weightKg: 72.5, reps: 5), previous: nil)])
        let plank = LiveExercise(
            exercise: .content(id: "plank"), name: "Gainage", loadKind: .bodyweight, tracksDuration: true, isBarbell: false,
            incrementKg: 2.5, restSeconds: 60, sets: [LiveSet(proposed: ProposedSet(durationSeconds: 45), previous: nil)])
        return LiveSession(title: "Push", startedAt: LiveClock.date("2026-11-02T08:00"),
                           lastActionAt: LiveClock.date("2026-11-02T08:00"), exercises: [bench, plank])
    }

    @Test func nextSetNamesTheExerciseTheSetAndItsValues() {
        var live = session()
        live.exercises[0].sets[0].completedAt = LiveClock.date("2026-11-02T08:10")
        #expect(RestBanner.nextSetText(in: live) == "Développé couché, série 2 : 72,5 kg × 5")
        live.exercises[0].sets[1].completedAt = LiveClock.date("2026-11-02T08:15")
        #expect(RestBanner.nextSetText(in: live) == "Gainage, série 1 : 0:45")
        live.exercises[1].sets[0].completedAt = LiveClock.date("2026-11-02T08:20")
        #expect(RestBanner.nextSetText(in: live) == nil)
    }

    /// Issue #203 : dans un super set, l'échauffement d'un exercice passe avant le premier tour. Le bandeau et la surbrillance
    /// restent sur cet exercice, puis le tour alterne sur les séries de travail.
    @Test func aSupersetWarmupKeepsTheBannerOnItsExercise() {
        var live = session()
        live.exercises[0].supersetGroup = 1
        live.exercises[1].supersetGroup = 1
        live.exercises[0].sets.insert(set(weight: 40, reps: 8, type: .warmup), at: 0)
        live.exercises[0].sets[0].completedAt = LiveClock.date("2026-11-02T08:05")
        #expect(RestBanner.nextSetText(in: live) == "Développé couché, série 2 : 70 kg × 5")
        #expect(RestBanner.nextSetSpokenText(in: live) == "Développé couché, série 2 : 70 kilos, 5 répétitions")
        #expect(live.upcomingSetID == live.exercises[0].sets[1].id)
        live.exercises[0].sets[1].completedAt = LiveClock.date("2026-11-02T08:10")
        #expect(RestBanner.nextSetText(in: live) == "Gainage, série 1 : 0:45")
        #expect(live.upcomingSetID == live.exercises[1].sets[0].id)
    }

    @Test func nextSetStartsFromTheLastSetChecked() {
        var live = session()
        live.exercises[1].sets.append(LiveSet(proposed: ProposedSet(durationSeconds: 60), previous: nil))
        // Bench 2 sauté, gainage 1 validé : la suite est le gainage 2, puis le bench 2 laissé de côté.
        live.exercises[0].sets[0].completedAt = LiveClock.date("2026-11-02T08:10")
        live.exercises[1].sets[0].completedAt = LiveClock.date("2026-11-02T08:15")
        #expect(RestBanner.nextSetText(in: live) == "Gainage, série 2 : 1:00")
        live.exercises[1].sets[1].completedAt = LiveClock.date("2026-11-02T08:20")
        #expect(RestBanner.nextSetText(in: live) == "Développé couché, série 2 : 72,5 kg × 5")
    }

    @Test func restRingEmptiesWithTheTime() {
        let start = LiveClock.date("2026-11-02T08:10")
        let rest = LiveRest(startedAt: start, endsAt: start.addingTimeInterval(120), exerciseID: UUID())
        #expect(RestBanner.remainingFraction(of: rest, at: start) == 1)
        #expect(RestBanner.remainingFraction(of: rest, at: start.addingTimeInterval(30)) == 0.75)
        #expect(RestBanner.remainingFraction(of: rest, at: start.addingTimeInterval(500)) == 0)
        #expect(RestBanner.remainingFraction(of: rest, at: start.addingTimeInterval(-10)) == 1)
    }

    @Test func restPlus30StillHasAFractionBelowOne() {
        // +30 s repousse la fin sans toucher au début : l'anneau garde la durée de départ comme référence.
        let start = LiveClock.date("2026-11-02T08:10")
        let rest = LiveRest(startedAt: start, endsAt: start.addingTimeInterval(150), exerciseID: UUID())
        #expect(RestBanner.remainingFraction(of: rest, at: start.addingTimeInterval(75)) == 0.5)
    }

    // MARK: Valeurs proposées, clavier, RPE

    @Test func onlyTheChangedValueLosesTheAccent() {
        var edited = set(weight: 70, reps: 5)
        #expect(LiveSetRow.isProposed(.weight, in: edited))
        edited.weightKg = 72.5
        edited.isEdited = true
        #expect(!LiveSetRow.isProposed(.weight, in: edited))
        #expect(LiveSetRow.isProposed(.reps, in: edited))
    }

    @Test func keypadTitleAndStepsFollowTheField() {
        #expect(NumericKeypad.title(exercise: "Dips", setIndex: 1, field: .weight, loadKind: .bodyweight) == "Dips · Série 2 · +kg")
        #expect(NumericKeypad.title(exercise: "Dips", setIndex: 0, field: .reps, loadKind: .bodyweight) == "Dips · Série 1 · Répétitions")
        // Une durée se tape en minutes et secondes : le clavier dit « Durée », comme la colonne.
        #expect(NumericKeypad.title(exercise: "Gainage", setIndex: 2, field: .duration, loadKind: .bodyweight)
                == "Gainage · Série 3 · Durée")
        #expect(LiveSetRow.valueLabel(tracksDuration: true) == "Durée")
        #expect(LiveSetRow.valueLabel(tracksDuration: false) == "Répétitions")
        #expect(NumericKeypad.stepText(for: .weight, increment: 2.5, sign: 1) == "+2,5")
        #expect(NumericKeypad.stepText(for: .reps, increment: 2.5, sign: -1) == "\u{2212}1")
        #expect(NumericKeypad.stepText(for: .duration, increment: 2.5, sign: 1) == "+5")
        #expect(NumericKeypad.stepSpokenText(for: .weight, increment: 2.5, sign: -1) == "Retirer 2,5 kilos")
        #expect(NumericKeypad.identifier(for: .digit(7)) == "live.key.7")
        #expect(NumericKeypad.identifier(for: .next) == "live.key.next")
    }

    @MainActor @Test func rpePillsGoFromSixToTenByHalves() {
        #expect(RPEPicker.values.count == 9)
        #expect(RPEPicker.values.first == 6)
        #expect(RPEPicker.values.last == 10)
        #expect(RPEPicker.label(for: 7.5) == "7,5")
        #expect(RPEPicker.label(for: 8) == "8")
        #expect(RPEPicker.title(exercise: "Squat", setIndex: 2) == "Squat · Série 3 · RPE")
        // Neuf valeurs puis « — », avec les identifiants que les tests d'interface touchent.
        #expect(RPEPicker.options.count == 10)
        #expect(RPEPicker.options[3].identifier == "live.rpe.7,5")
        #expect(RPEPicker.options.last?.value == .clear)
        #expect(RPEPicker.options.last?.identifier == "live.rpe.clear")
    }

    @Test func identifiersFollowTheBrief() {
        #expect(LiveSessionIdentifiers.check(exercise: 0, set: 1) == "live.exercise.0.set.1.check")
        #expect(LiveSessionIdentifiers.weight(exercise: 2, set: 0) == "live.exercise.2.set.0.weight")
        #expect(LiveSessionIdentifiers.restSkip == "live.rest.skip")
        #expect(LiveSessionIdentifiers.menuButton == "live.menu")
        #expect(LiveSessionIdentifiers.abandonButton == "live.abandon")
        #expect(LiveSessionIdentifiers.finishButton == "live.finish")
    }

    @Test func untitledSessionsAreCalledSeance() {
        #expect(LiveHeader.titleText("") == "Séance")
        #expect(LiveHeader.titleText("Push") == "Push")
    }

    // MARK: Livres

    @Test func inPoundsTheLiveTextsUsePounds() {
        let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)
        #expect(LiveSetRow.weightColumnTitle(for: .external, units: pounds) == "lb")
        #expect(LiveSetRow.weightColumnTitle(for: .bodyweight, units: pounds) == "+lb")
        #expect(LiveSetRow.weightColumnTitle(for: .assisted, units: pounds) == "\u{2212}lb")
        #expect(LiveSetRow.cellTitle(for: .weight, loadKind: .external, units: pounds) == "Charge (lb)")
        #expect(LiveSetRow.weightSpokenTitle(for: .bodyweight, units: pounds) == "Lest en livres")
        #expect(LiveSetRow.weightText(61.23, loadKind: .external, units: pounds) == "135")
        let fivePounds = pounds.kilograms(displayed: 5)
        #expect(NumericKeypad.stepText(for: .weight, increment: fivePounds, sign: 1, units: pounds) == "+5")
        #expect(NumericKeypad.stepSpokenText(for: .weight, increment: fivePounds, sign: -1, units: pounds) == "Retirer 5 livres")
        #expect(LiveExerciseCard.incrementText(fivePounds, units: pounds) == "5 lb")
        #expect(LiveExerciseCard.selectedIncrement(fivePounds, units: pounds) == fivePounds)
        // Un pas resté en kilos se lit tel que le moteur l'ajoute : 2,5 kg font 5,5 lb, pas 5.
        #expect(NumericKeypad.stepText(for: .weight, increment: 2.5, sign: 1, units: pounds) == "+5,5")
        #expect(LiveExerciseCard.incrementText(2.5, units: pounds) == "5,5 lb")
        let same = LiveLoadDrop(text: "", originalSets: [ProposedSet(weightKg: pounds.kilograms(displayed: 175), reps: 8)])
        #expect(LiveExerciseDetails.restoreText(same, units: pounds) == "Remettre 175 lb")
        let loading = PlateLoading(totalKg: pounds.kilograms(displayed: 135), perSide: [pounds.kilograms(displayed: 45)])
        #expect(PlateCalculatorSheet.perSideText(loading, units: pounds) == "Par côté : 45 lb")
        #expect(PlateCalculatorSheet.stepSpokenText(sign: 1, units: pounds) == "Plus 5 livres")
        #expect(PlateCalculatorSheet.stepSpokenText(sign: -1) == "Moins 2,5 kilos")
        #expect(abs(PlateCalculatorSheet.stepped(61.23, sign: 1, units: pounds) - pounds.kilograms(displayed: 140)) < 0.000_001)
        #expect(PlateCalculatorSheet.stepped(70, sign: -1) == 67.5)
        PulseUnits.$scoped.withValue(pounds) {
            // Le tampon est déjà en livres : il se dit tel quel, sans seconde conversion.
            #expect(NumericKeypad.valueAnnouncement(field: .weight, text: "135") == "135 livres")
            #expect(NumericKeypad.spokenTitle(exercise: "Squat", setIndex: 0, field: .weight, loadKind: .external)
                    == "Squat, série 1, charge en livres")
        }
    }
}
