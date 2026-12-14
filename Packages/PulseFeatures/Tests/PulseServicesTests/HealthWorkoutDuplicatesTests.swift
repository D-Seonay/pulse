import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// Un entraînement écrit dans Apple Santé par deux apps ne compte qu'une fois (#198).
struct HealthWorkoutDuplicatesTests {
    private let garmin = "com.garmin.connect.mobile"
    private let strava = "com.strava.stravaride"

    private func run(_ uuid: String, at text: String, minutes: Double = 45, bundle: String?, distance: Double? = nil,
                     heartRate: Double? = nil, kind: HealthSampleKind = .run, family: WorkoutFamily? = nil) -> CachedHealthSample {
        let start = TestClock.date(text)
        return CachedHealthSample(kind: kind, start: start, end: start.addingTimeInterval(minutes * 60),
                                  value: family.map { Double($0.rawValue) }, distanceMeters: distance, averageHeartRate: heartRate,
                                  durationMinutes: minutes, healthKitUUID: uuid, sourceBundleID: bundle, fetchedAt: start)
    }

    private func kept(_ samples: [CachedHealthSample], protected: Set<String> = []) -> [String] {
        HealthWorkoutDuplicates.resolve(samples) { protected.contains($0.healthKitUUID ?? "") }.compactMap(\.healthKitUUID)
    }

    /// La même sortie écrite par Garmin Connect et par Strava : celle qui porte la distance et la fréquence cardiaque reste.
    @Test func theSameRunFromTwoAppsIsKeptOnce() {
        let bare = run("garmin", at: "2026-11-18T07:30", bundle: garmin)
        let rich = run("strava", at: "2026-11-18T07:31", minutes: 44, bundle: strava, distance: 8_200, heartRate: 152)
        #expect(kept([bare, rich]) == ["strava"])
        #expect(kept([rich, bare]) == ["strava"])
    }

    /// À richesse égale, la plus longue reste, puis la plus tôt commencée : le choix ne dépend pas de l'ordre de lecture.
    @Test func equalDuplicatesKeepTheLongestThenTheEarliest() {
        let long = run("long", at: "2026-11-18T07:30", minutes: 46, bundle: garmin, distance: 8_200, heartRate: 150)
        let short = run("short", at: "2026-11-18T07:30", minutes: 45, bundle: strava, distance: 8_200, heartRate: 150)
        #expect(kept([short, long]) == ["long"])
        let early = run("early", at: "2026-11-18T07:29", bundle: garmin)
        let late = run("late", at: "2026-11-18T07:30", bundle: strava)
        #expect(kept([late, early]) == ["early"])
    }

    /// Le seuil est celui de `RunDuplicates` : la moitié de la plus courte. 30 min communes sur 60 fusionnent, 15 non.
    @Test func aPartialOverlapMergesFromHalfOfTheShortest() {
        let first = run("a", at: "2026-11-18T07:00", minutes: 60, bundle: garmin, heartRate: 150)
        #expect(kept([first, run("b", at: "2026-11-18T07:30", minutes: 60, bundle: strava)]) == ["a"])
        #expect(kept([first, run("b", at: "2026-11-18T07:45", minutes: 60, bundle: strava)]) == ["a", "b"])
        #expect(HealthWorkoutDuplicates.minimumOverlap == RunDuplicates.minimumOverlap)
    }

    /// Deux vraies séances proches, d'apps différentes : un échauffement puis la sortie, une minute après. Rien ne fusionne.
    @Test func twoRealSessionsCloseToEachOtherAreBothKept() {
        let warmup = run("warmup", at: "2026-11-18T07:00", minutes: 15, bundle: garmin)
        let main = run("main", at: "2026-11-18T07:16", minutes: 45, bundle: strava, distance: 9_000, heartRate: 160)
        let evening = run("evening", at: "2026-11-18T18:00", minutes: 30, bundle: strava)
        #expect(kept([warmup, main, evening]) == ["warmup", "main", "evening"])
    }

    /// La même app n'écrit pas deux fois la même séance : deux entraînements d'une même source restent (fractionné découpé).
    @Test func workoutsFromTheSameSourceNeverMerge() {
        let whole = run("whole", at: "2026-11-18T07:00", minutes: 60, bundle: garmin)
        let part = run("part", at: "2026-11-18T07:10", minutes: 20, bundle: garmin)
        #expect(kept([whole, part]) == ["whole", "part"])
    }

    /// Sans source connue (échantillon mis en cache avant qu'elle soit lue), on ne sait pas : rien ne fusionne.
    @Test func anUnknownSourceNeverMerges() {
        let known = run("known", at: "2026-11-18T07:30", bundle: garmin)
        let unknown = run("unknown", at: "2026-11-18T07:30", bundle: nil)
        #expect(kept([known, unknown]) == ["known", "unknown"])
    }

    /// Le type doit être le même : une course et un vélo, ou un HIIT et une marche, ne fusionnent pas.
    @Test func differentTypesNeverMerge() {
        let running = run("run", at: "2026-11-18T07:30", bundle: garmin)
        let riding = run("ride", at: "2026-11-18T07:30", bundle: strava, kind: .ride)
        #expect(kept([running, riding]) == ["run", "ride"])
        let hiit = run("hiit", at: "2026-11-18T12:00", bundle: garmin, kind: .otherWorkout, family: .intermittent)
        let walk = run("walk", at: "2026-11-18T12:00", bundle: strava, kind: .otherWorkout, family: .walking)
        let sameHiit = run("hiit2", at: "2026-11-18T12:01", bundle: strava, heartRate: 150, kind: .otherWorkout, family: .intermittent)
        #expect(kept([hiit, walk]) == ["hiit", "walk"])
        #expect(kept([hiit, sameHiit]) == ["hiit2"])
    }

    /// Trois apps pour la même sortie : une seule reste. Une chaîne A–B–C où A et C ne se touchent pas ne fusionne pas tout.
    @Test func mergingIsNotTransitive() {
        let first = run("a", at: "2026-11-18T07:00", minutes: 40, bundle: garmin, heartRate: 150)
        let middle = run("b", at: "2026-11-18T07:20", minutes: 40, bundle: strava)
        let last = run("c", at: "2026-11-18T07:40", minutes: 40, bundle: garmin, heartRate: 150)
        #expect(kept([first, middle, last]) == ["a", "c"])
        let third = run("third", at: "2026-11-18T07:00", minutes: 40, bundle: "com.nike.nikeplus-gps")
        #expect(kept([first, run("b2", at: "2026-11-18T07:00", minutes: 40, bundle: strava), third]) == ["a"])
    }

    /// Une séance qui porte un RPE ou une note saisis dans Pulse n'est jamais retirée, même plus pauvre que son double.
    @Test func aProtectedDuplicateIsNeverDropped() {
        let bare = run("garmin", at: "2026-11-18T07:30", bundle: garmin)
        let rich = run("strava", at: "2026-11-18T07:31", minutes: 44, bundle: strava, distance: 8_200, heartRate: 152)
        #expect(kept([bare, rich], protected: ["garmin"]) == ["garmin"])
        #expect(kept([bare, rich], protected: ["garmin", "strava"]) == ["garmin", "strava"])
    }

    // MARK: - Charge

    @Test func anActivityWrittenByTwoAppsCountsOnceInTheLoad() {
        let garminSwim = run("g", at: "2026-11-18T12:00", minutes: 60, bundle: garmin, kind: .otherWorkout, family: .endurance)
        let stravaSwim = run("s", at: "2026-11-18T12:00", minutes: 60, bundle: strava, kind: .otherWorkout, family: .endurance)
        let loads = HealthActivities.loadSessions(of: [garminSwim, stravaSwim], ownBundleIdentifier: nil, birthDate: nil,
                                                  calendar: TestClock.calendar)
        #expect(loads.count == 1)
    }
}
