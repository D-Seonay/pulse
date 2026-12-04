import Foundation
@testable import PulseWatchLink
import Testing

/// Le compte rendu de fin quand la séance HealthKit ne tourne plus, la FC d'une séance HealthKit arrêtée par le système, et le
/// message « Mets Pulse à jour » après une commande.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WatchSessionModelReportTests {
    private static let discarded = WatchWorkoutReport(sessionID: sessionA, outcome: .discarded, averageHeartRate: nil,
                                                      maxHeartRate: nil)

    /// Le système a fermé la séance HealthKit en cours de route : l'iPhone, qui lui a passé l'écriture, reçoit quand même un
    /// compte rendu « jeté » à la fin, et écrit tout de suite au lieu d'attendre le rattrapage.
    @Test func finishedSessionWhoseWorkoutStoppedStillReports() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.begins == [start])
        await bench.workout.endBySystem()

        bench.clock.set(at(3610))
        await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600)))))
        #expect(await bench.workout.finishes.isEmpty)
        #expect(await bench.link.transfers == [Self.discarded])

        // La même fin rejouée ne renvoie rien.
        await bench.model.receive(message(makeState(revision: 3800, ending: .finished(endedAt: at(3600)))))
        #expect(await bench.link.transfers == [Self.discarded])
    }

    /// Oubliée à 3 h, la séance est terminée sur l'iPhone dans la foulée : le compte rendu de l'oubli est arrivé avant que la
    /// séance ne soit enregistrée (l'iPhone l'a ignoré), la fin en envoie un second.
    @Test func forgottenThenFinishedSoonReportsAgain() async {
        let bench = await Bench()
        let threeHours: TimeInterval = 3 * 3600
        await bench.model.receive(message(makeState(revision: 10, lastAction: 0)))
        await bench.clock.waitForSleeper(until: at(threeHours))
        bench.clock.advance(to: at(threeHours))
        await bench.until { $0.screen == .waitingOnPhone }
        #expect(await bench.link.transfers == [Self.discarded])

        bench.clock.set(at(threeHours + 60))
        await bench.model.receive(message(makeState(revision: threeHours + 60, ending: .finished(endedAt: at(threeHours + 30)))))
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers == [Self.discarded, Self.discarded])
    }

    /// Une séance abandonnée, ou une fin reçue après la fenêtre d'écriture de la montre, ne reçoit pas de compte rendu de plus :
    /// rien à écrire, ou le rattrapage de l'iPhone s'en charge.
    @Test func noExtraReportForAbandonOrLateEnding() async {
        let abandoned = await Bench()
        await abandoned.model.receive(message(makeState()))
        await abandoned.workout.endBySystem()
        await abandoned.model.receive(message(makeState(revision: 600, ending: .abandoned)))
        #expect(await abandoned.link.transfers.isEmpty)

        let late = await Bench()
        await late.model.receive(message(makeState()))
        await late.workout.endBySystem()
        late.clock.set(at(3600 + 31 * 60))
        await late.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600)))))
        #expect(await late.link.transfers.isEmpty)
    }

    @Test func heartRateClearsWhenTheSystemEndsTheWorkout() async {
        let bench = await Bench(workout: StubWatchWorkout(heartRates: [112, 128]))
        await bench.model.receive(message(makeState()))
        await bench.until { $0.heartRate == 128 }
        await bench.workout.endBySystem()
        await bench.until { $0.heartRate == nil }
        #expect(bench.model.heartRateTask == nil)
    }

    /// L'iPhone répond à une commande dans une autre version : « Mets Pulse à jour sur tes deux appareils » reste affiché, au
    /// lieu de « Non envoyé ».
    @Test func versionMismatchOnACommandKeepsTheUpdateMessage() async {
        let link = MismatchedVersionLink()
        // L'horloge de test : l'oubli de la séance (3 h) ne part pas pendant le test.
        let clock = TestClock(start)
        let model = WatchSessionModel(
            link: link, workout: StubWatchWorkout(), haptics: StubWatchHaptics(), announcer: StubWatchAnnouncer(),
            now: { clock.now }, sleep: { try await clock.sleep($0) }
        )
        await link.attach(model)
        await model.receive(message(makeState()))
        await model.reachabilityChanged(true)

        await model.validate()
        #expect(model.lastError == WatchSessionText.updateBothApps)
    }
}

/// Un lien dont l'iPhone répond dans une autre version, comme `WatchConnectivityPhoneLink` : le modèle est prévenu, puis
/// l'envoi lève.
private actor MismatchedVersionLink: WatchPhoneLink {
    struct NoState: Error {}

    private weak var model: WatchSessionModel?

    var isReachable: Bool { true }

    func attach(_ model: WatchSessionModel) { self.model = model }

    func send(_ message: WatchMessage, timeout: Duration) async throws -> WatchMessage {
        guard case .command = message else { throw NoState() }
        await model?.receive(.unsupportedVersion(2))
        throw NoState()
    }

    func transfer(_ report: WatchWorkoutReport) async {}
}
