import Foundation
import PulseDesignSystem
import PulseDomain
import PulseLocaleTesting
import PulseServices
@testable import RunFeature
import Testing

struct RunTextTests {
    @Test func kilometerSentenceUsesSpokenUnits() {
        let expected = """
            \(PulseSpoken.count(3, singular: "kilomètre", plural: "kilomètres")). \(PulseSpoken.duration(seconds: 1000)). \
            Allure \(PulseSpoken.pace(secondsPerKilometer: 332)).
            """
        let text = RunText.spokenText(for: .kilometer(3, movingSeconds: 1000, splitSeconds: 332))
        #expect(text == expected)
        #expect(text == "3 kilomètres. 16 minutes 40. Allure 5 minutes 32 par kilomètre.")
    }

    @Test func singleKilometreIsSingular() {
        let text = RunText.spokenText(for: .kilometer(1, movingSeconds: 330, splitSeconds: 330))
        #expect(text.hasPrefix("1 kilomètre. "))
    }

    @Test func targetMilestones() {
        #expect(RunText.spokenText(for: .halfTarget) == "Mi-objectif.")
        #expect(RunText.spokenText(for: .targetReached) == "Objectif atteint.")
    }

    @Test func intervalBlocksAreSpokenWithThePaceOfTheEffortJustRun() {
        let effort = IntervalBlock(kind: .effort, repetition: 3, length: .meters(400))
        #expect(RunText.spokenText(for: .intervalBlock(effort, repetitions: 8, effortPace: nil)) == "Effort 3 sur 8, 400 mètres.")
        let recovery = IntervalBlock(kind: .recovery, repetition: 3, length: .seconds(90))
        #expect(RunText.spokenText(for: .intervalBlock(recovery, repetitions: 8, effortPace: 225))
            == "Allure de l'effort : 3 minutes 45 par kilomètre. Récupération, 1 minute 30.")
        let warmup = IntervalBlock(kind: .warmup, repetition: 0, length: .seconds(600))
        #expect(RunText.spokenText(for: .intervalBlock(warmup, repetitions: 8, effortPace: nil)) == "Échauffement, 10 minutes.")
        #expect(RunText.spokenText(for: .intervalsFinished(effortPace: nil)) == "Fractionné terminé.")
    }

    @Test func paceAlertsSayTheTargetRange() {
        let easy = RunPaceRange(fastest: 370, slowest: 400)
        #expect(RunText.spokenText(for: .pace(.slowDown(easy)))
            == "Ralentis, allure cible 6 minutes 10 à 6 minutes 40 par kilomètre.")
        let effort = RunPaceRange(fastest: 290, slowest: 300)
        #expect(RunText.spokenText(for: .pace(.tooFast(effort))) == "Trop rapide, vise 4 minutes 50 à 5 minutes par kilomètre.")
        #expect(RunText.spokenText(for: .pace(.tooSlow(effort))) == "Trop lent, vise 4 minutes 50 à 5 minutes par kilomètre.")
        let miles = PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .us)) {
            RunText.spokenText(for: .pace(.slowDown(easy)))
        }
        #expect(miles == "Ralentis, allure cible 9 minutes 55 à 10 minutes 44 par mile.")
    }

    @Test func paceAlertsReadInEnglish() {
        let said = AppLanguage.inEnglish {
            PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .metric, locale: AppLanguage.english)) {
                [RunAnnouncementEvent.pace(.slowDown(RunPaceRange(fastest: 370, slowest: 400))),
                 .pace(.tooFast(RunPaceRange(fastest: 290, slowest: 300))),
                 .pace(.tooSlow(RunPaceRange(fastest: 290, slowest: 300)))].map(RunText.spokenText(for:))
            }
        }
        #expect(said == ["Slow down, target pace 6 minutes 10 to 6 minutes 40 per kilometer.",
                         "Too fast, aim for 4 minutes 50 to 5 minutes per kilometer.",
                         "Too slow, aim for 4 minutes 50 to 5 minutes per kilometer."])
    }

    @Test func liveScreenShowsThePaceTargetUnderThePaces() {
        let source = RunPaceEffort(meters: 5_000, seconds: 1_500, date: Date(timeIntervalSince1970: 0))
        let easy = RunPaceTarget(kind: .steady, range: RunPaceRange(fastest: 370, slowest: 400), source: source)
        #expect(RunText.paceTargetLine(easy) == "cible 6:10\u{2013}6:40 /km")
        #expect(RunText.paceTargetSpoken(easy) == "Allure cible, 6 minutes 10 à 6 minutes 40 par kilomètre")
        let efforts = RunPaceTarget(kind: .effort, range: RunPaceRange(fastest: 290, slowest: 300), source: source)
        #expect(RunText.paceTargetLine(efforts) == "efforts 4:50\u{2013}5:00 /km")
        let english = AppLanguage.inEnglish {
            PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .metric, locale: AppLanguage.english)) {
                (RunText.paceTargetLine(easy), RunText.paceTargetSpoken(efforts))
            }
        }
        #expect(english.0 == "target 6:10\u{2013}6:40 /km")
        #expect(english.1 == "Effort pace, 4 minutes 50 to 5 minutes per kilometer")
    }

    @Test func guidedIntervalsReplaceTheGoal() {
        let launch = RunLaunch(title: "Fractionné", runType: .intervals, intervals: .standard)
        #expect(RunText.goalLine(launch) == "Fractionné · 10 min + 6 × 400 m, récup 1 min 30 + 10 min")
        #expect(RunText.goal(launch) == "10 min + 6 × 400 m, récup 1 min 30 + 10 min")
        #expect(RunText.goalSpoken(launch)
            == "Échauffement 10 minutes, 6 fois 400 mètres, récupération 1 minute 30, retour au calme 10 minutes")
    }

    @Test func effortsOfTheRecapShowTimeAndPace() {
        let effort = RunIntervalEffort(repetition: 3, seconds: 92, distanceMeters: 400)
        let line = RunText.effortLine(effort)
        #expect(line.label == "Effort 3" && line.time == "1'32\"" && line.pace == "3'50\"/km")
        #expect(RunText.effortSpoken(effort)
            == "Effort 3, 400 mètres en 1 minute 32 secondes, allure 3 minutes 50 par kilomètre")
        #expect(RunText.effortSpoken(RunIntervalEffort(repetition: 1, seconds: 60, distanceMeters: nil))
            == "Effort 1, 1 minute 0 seconde")
    }

    @Test func remainingOfTheCurrentBlock() {
        let workout = IntervalWorkout(warmupMinutes: 0, repetitions: 2, effort: .meters(400), recoverySeconds: 90, cooldownMinutes: 0)
        let samples = (0...100).map { RunSegmentSample(seconds: Double($0), meters: Double($0) * 5) }
        let effort = IntervalTimeline.progress(of: workout, samples: Array(samples.prefix(61)), skips: [], movingSeconds: 60)
        #expect(RunText.intervalRemaining(effort, movingSeconds: 60) == "100 m")
        #expect(RunText.intervalRemainingSpoken(effort, movingSeconds: 60) == "reste 100 mètres")
        let recovery = IntervalTimeline.progress(of: workout, samples: samples, skips: [], movingSeconds: 100)
        #expect(RunText.intervalRemaining(recovery, movingSeconds: 100) == "1:10")
        #expect(RunText.intervalNext(IntervalBlock(kind: .effort, repetition: 2, length: .meters(400)), repetitions: 2)
            == "Ensuite : Effort 2/2, 400 m")
        #expect(RunText.intervalSkipMessage("Effort 3/8") == "« Effort 3/8 » se termine maintenant.")
    }

    @Test func splitIsSpokenInFull() {
        #expect(RunText.splitSpoken(RunSplit(kilometer: 3, seconds: 332, distanceMeters: 1_000))
            == "Kilomètre 3, 5 minutes 32 secondes")
        #expect(RunText.splitSpoken(RunSplit(kilometer: 5, seconds: 130.4, distanceMeters: 420))
            == "Kilomètre 5 partiel, 420 mètres, 2 minutes 10 secondes")
    }

    @Test func splitIsShownWithPace() {
        #expect(RunText.splitTime(332) == "5'32\"")
        #expect(RunText.pace(331) == "5'31\"/km")
        #expect(RunText.pace(nil) == "—")
    }

    @Test func routeLabelSaysTheDistance() {
        #expect(RunText.routeLabel(distanceMeters: 4_380) == "Tracé de la course, 4,4 kilomètres")
    }

    @Test func routeDistanceAddsSegments() {
        let start = RunFeatureFixture.start
        let points = (0...10).map { step in
            RunTrackPoint(timestamp: start.addingTimeInterval(Double(step)), latitude: 48.8566 + Double(step) * 100 / 111_195,
                          longitude: 2.3522, horizontalAccuracy: 5)
        }
        #expect(abs(RunText.routeDistance(points) - 1_000) < 5)
        #expect(RunText.routeDistance([]) == 0)
    }

    @Test func elapsedTimeIsAClock() {
        #expect(RunText.elapsed(seconds: 1_453) == "24:13")
        #expect(RunText.elapsed(seconds: 3_725) == "1:02:05")
        #expect(RunText.elapsedSpoken(seconds: 1_453) == "24 minutes 13")
    }

    @Test func distanceIsShownInKilometres() {
        #expect(RunText.distance(4_380) == "4,38 km")
        #expect(RunText.distance(nil) == "—")
    }

    @Test func liveDistanceAlwaysKeepsTwoDecimals() {
        #expect(RunText.liveDistance(4_990) == "4,99 km")
        #expect(RunText.liveDistance(5_000) == "5,00 km")
        #expect(RunText.liveDistance(5_010) == "5,01 km")
        #expect(RunText.liveDistance(12_400) == "12,40 km")
        #expect(RunText.liveDistance(nil) == "—")
    }

    @Test func goalLine() {
        let timed = RunLaunch(title: "Footing facile", runType: .easy, targetMinutes: 30)
        #expect(RunText.goalLine(timed) == "Footing facile · obj. 30 min")
        #expect(RunText.goalLine(RunLaunch(title: "Sortie longue", targetKm: 8.5)) == "Sortie longue · obj. 8,5 km")
        #expect(RunText.goalLine(RunLaunch(title: "Course libre")) == "Course libre")
    }

    @Test func passedKilometreIsAnnouncedOnce() {
        #expect(RunText.kilometerPassed(from: 950, to: 1_010) == "1 kilomètre")
        #expect(RunText.kilometerPassed(from: 1_010, to: 1_200) == nil)
        #expect(RunText.kilometerPassed(from: nil, to: 2_100) == nil)
    }

    /// Issue #206 : la perte du signal en pleine course s'écrit, et VoiceOver la dit une fois, comme son retour.
    @Test func signalLossIsWrittenAndAnnouncedOnce() {
        #expect(RunText.signalLost == "Signal GPS perdu : la distance reprend dès qu'il revient.")
        #expect(RunText.signalAnnouncement(from: false, to: true) == "Signal GPS perdu")
        #expect(RunText.signalAnnouncement(from: true, to: true) == nil)
        #expect(RunText.signalAnnouncement(from: true, to: false) == "Signal GPS retrouvé")
        #expect(RunText.signalAnnouncement(from: false, to: false) == nil)
        // Le premier état, ou la fin de la course : rien à dire.
        #expect(RunText.signalAnnouncement(from: nil, to: false) == nil)
        #expect(RunText.signalAnnouncement(from: true, to: nil) == nil)
    }

    @Test func anUnavailablePositionPromisesNothingAndIsAnnouncedOnce() {
        #expect(RunText.positionUnavailable == "Position indisponible : la course continue au temps.")
        #expect(RunText.positionAnnouncement(from: false, to: true) == "Position indisponible : la course continue au temps.")
        #expect(RunText.positionAnnouncement(from: true, to: true) == nil)
        #expect(RunText.positionAnnouncement(from: true, to: false) == nil)
        #expect(RunText.positionAnnouncement(from: nil, to: true) == nil)
    }

    @Test func recoveryMessageGivesDistanceAndTime() {
        let offer = RunRecoveryOffer(sessionID: UUID(), distanceMeters: 4_200,
                                     lastPointAt: RunTestClock.date("2026-11-24T07:52"), isStillRecording: false)
        #expect(RunText.recoveryMessage(offer, calendar: RunTestClock.calendar)
            == "Course interrompue : enregistrer 4,2 km jusqu'à 7 h 52 ?")
        let timeOnly = RunRecoveryOffer(sessionID: UUID(), distanceMeters: nil,
                                        lastPointAt: RunTestClock.date("2026-11-24T07:05"), isStillRecording: false)
        #expect(RunText.recoveryMessage(timeOnly, calendar: RunTestClock.calendar)
            == "Course interrompue : l'enregistrer jusqu'à 7 h 05 ?")
    }

    @Test func distancesAndPacesFollowAMilesRegion() {
        PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .us)) {
            #expect(RunText.distance(1_609.344) == "1 mi")
            #expect(RunText.pace(329) == "8'49\"/mi")
            #expect(RunText.paceSpoken(329) == "8 minutes 49 par mile")
            #expect(RunText.distanceSpoken(3_218.688) == "2 miles")
            // Les temps sont pris à chaque kilomètre : le kilomètre partiel reste en kilomètres.
            #expect(RunText.splitLabel(RunSplit(kilometer: 5, seconds: 130, distanceMeters: 420)) == "0,42 km")
            #expect(RunText.splitLabel(RunSplit(kilometer: 3, seconds: 332, distanceMeters: 1_000)) == "Km 3")
        }
    }

    /// L'échelle d'effort : dix notes puis « Pas évalué », avec les identifiants que les tests d'interface touchent.
    @MainActor @Test func theEffortScaleKeepsItsValuesAndIdentifiers() {
        #expect(RunEffortPicker.valueOptions.map(\.value) == (1...10).map { RunEffortPicker.Choice.value($0) })
        #expect(RunEffortPicker.valueOptions.first?.identifier == "run.recap.rpe.1")
        #expect(RunEffortPicker.valueOptions.last?.spokenLabel == "10 sur 10")
        #expect(RunEffortPicker.unsetOption.value == .unset)
        #expect(RunEffortPicker.unsetOption.identifier == "run.recap.rpe.unset")
    }
}
