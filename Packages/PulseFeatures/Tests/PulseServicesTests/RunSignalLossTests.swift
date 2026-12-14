import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// La perte du GPS en pleine course se voit (issue #206) : l'état repasse en recherche après quelques secondes sans point ou à
/// la fin du flux de localisation, et la Live Activity porte une date de péremption que chaque mise à jour repousse.
@Suite(.timeLimit(.minutes(1)))
struct RunSignalLossTests {
    /// 20 s de course à 3 m/s, précision 5 m : le signal est « Prêt ».
    private func trace() -> [RunTrackPoint] {
        RunTraceFactory.clean(meters: 60, speed: 3, start: RunSessionFixture.start)
    }

    private func started(_ fixture: RunSessionFixture) async throws -> RunSnapshot {
        _ = try await fixture.service.start(.free())
        await fixture.push(trace())
        return try #require(await fixture.service.current())
    }

    // MARK: Signal

    @Test func theSignalGoesBackToSearchingAfterSecondsWithoutAPoint() async throws {
        let fixture = RunSessionFixture()
        let running = try await started(fixture)
        #expect(running.gps == .ready && !running.signalLost)
        // 5 s sans point : rien encore.
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.gps == .ready)
        // 10 s sans point : le signal est tenu pour perdu, la distance reste celle du dernier point.
        await fixture.tick(after: 5)
        let lost = try #require(await fixture.service.current())
        #expect(lost.gps == .searching && lost.signalLost)
        #expect(lost.distanceMeters == running.distanceMeters)
        // Un point revient : le signal aussi.
        let last = try #require(trace().last)
        let next = RunTraceFactory.point(northMeters: 100, second: 40, start: fixture.start)
        #expect(next.timestamp > last.timestamp)
        await fixture.push([next])
        let back = try #require(await fixture.service.current())
        #expect(back.gps == .ready && !back.signalLost)
    }

    @Test func theScreenIsToldAsSoonAsTheSignalDrops() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let snapshots = await fixture.service.snapshots()
        await fixture.tick(after: RunSessionService.signalLostAfter)
        var received: RunSnapshot?
        for await snapshot in snapshots where snapshot.signalLost {
            received = snapshot
            break
        }
        #expect(received?.gps == .searching)
    }

    /// En pause, rien n'est signalé : le coureur est à l'arrêt, le système peut suspendre ses points. À la reprise, le silence
    /// se compte depuis la reprise.
    @Test func nothingIsSignalledWhilePaused() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.service.pause()
        await fixture.tick(after: 30)
        let paused = try #require(await fixture.service.current())
        #expect(paused.isPaused && paused.gps == .ready && !paused.signalLost)
        fixture.advance(minutes: 1)
        await fixture.service.resume()
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == false)
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == true)
    }

    /// À l'arrêt (feu rouge, tapis de course), le système dit « immobile » et suspend ses points : ce n'est pas une perte de
    /// signal, aussi long que soit le silence.
    @Test func aStationaryRunnerHasNotLostTheSignal() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.push(event: .stationary)
        await fixture.tick(after: 15)
        await fixture.tick(after: 15)
        await fixture.tick(after: 180)
        let still = try #require(await fixture.service.current())
        #expect(still.gps == .ready && !still.signalLost)
        // Il repart : un point arrive, puis plus rien sans que le système dise « immobile » : là, le signal est perdu.
        await fixture.push([RunTraceFactory.point(northMeters: 70, second: 240, start: fixture.start)])
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == false)
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.signalLost == true)
    }

    @Test func aPositionTheSystemCannotGiveIsALostSignalAtOnce() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.push(event: .unavailable)
        let lost = try #require(await fixture.service.current())
        #expect(lost.gps == .searching && lost.signalLost && !lost.positionUnavailable)
    }

    // MARK: Relance du flux

    @Test func aClosedStreamIsRestartedAndTheDistanceGoesOn() async throws {
        let fixture = RunSessionFixture()
        let running = try await started(fixture)
        await fixture.endLocationStream(untilStarts: 2)
        #expect(fixture.restarts.delays == [5])
        #expect(await fixture.location.backgroundStarts == [true, true])
        #expect(await fixture.service.current()?.signalLost == true)
        // Le flux relancé livre des points : le signal revient et la distance reprend.
        await fixture.push([RunTraceFactory.point(northMeters: 90, second: 30, start: fixture.start),
                            RunTraceFactory.point(northMeters: 120, second: 40, start: fixture.start)])
        let back = try #require(await fixture.service.current())
        #expect(back.gps == .ready && !back.signalLost && !back.positionUnavailable)
        #expect((back.distanceMeters ?? 0) > (running.distanceMeters ?? 0))
    }

    /// Les relances sont bornées et espacées : trois essais, à 5, 15 puis 30 s. Ensuite l'écran dit que la position est
    /// indisponible, sans promettre son retour, et plus rien n'est relancé.
    @Test func restartsAreBoundedThenThePositionIsSaidUnavailable() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        for starts in 2...4 {
            await fixture.endLocationStream(untilStarts: starts)
            #expect(await fixture.service.current()?.positionUnavailable == false)
        }
        let snapshots = await fixture.service.snapshots()
        await fixture.location.endStream()
        var received: RunSnapshot?
        for await snapshot in snapshots where snapshot.positionUnavailable {
            received = snapshot
            break
        }
        #expect(received?.signalLost == true)
        #expect(fixture.restarts.delays == [5, 15, 30])
        #expect(await fixture.location.startCount == 4)
        // La course continue au temps.
        #expect(await fixture.service.current() != nil)
    }

    @Test func aRunStillWaitingForItsFirstFixHasNotLostTheSignal() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        await fixture.tick(after: 30)
        let waiting = try #require(await fixture.service.current())
        #expect(waiting.gps == .searching && !waiting.signalLost)
    }

    @Test func theEndOfTheLocationStreamPutsTheRunBackToSearching() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let snapshots = await fixture.service.snapshots()
        // Le système ferme le flux (localisation coupée dans les réglages) sans que la course s'arrête.
        await fixture.location.endStream()
        var received: RunSnapshot?
        for await snapshot in snapshots where snapshot.signalLost {
            received = snapshot
            break
        }
        #expect(received?.gps == .searching)
        // La course continue : son temps tourne, le brouillon reste.
        #expect(await fixture.service.current() != nil)
        #expect(try await fixture.drafts.load() != nil)
    }

    @Test func finishingTheRunIsNotASignalLoss() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let data = try await fixture.service.finish()
        #expect(data.session.status == .completed)
        #expect(await fixture.service.current() == nil)
    }

    // MARK: Live Activity

    @Test func theActivityCarriesAStaleDateThatEachUpdatePushesBack() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        let stale = RunSessionService.activityStaleAfter
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(stale))
        // Les points mettent l'activité à jour toutes les 15 s : la péremption glisse avec eux.
        await fixture.push(trace())
        #expect(await fixture.activity.states.count == 2)
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(15 + stale))
    }

    @Test func theKeepAliveTickRefreshesTheStaleDateWithoutAnyPoint() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        // 10 s : trop tôt pour une mise à jour (cadence de 15 s).
        await fixture.tick(after: 10)
        #expect(await fixture.activity.states.count == 1)
        // 20 s : le top de maintien met l'activité à jour, sans point.
        await fixture.tick(after: 10)
        #expect(await fixture.activity.states.count == 2)
        let refreshed = try #require(await fixture.activity.states.last)
        #expect(refreshed.staleDate == fixture.start.addingTimeInterval(20 + RunSessionService.activityStaleAfter))
        #expect(refreshed.timerStart == fixture.start && !refreshed.isPaused)
    }

    @Test func aPausedRunNeverGoesStale() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.service.pause()
        #expect(await fixture.activity.states.last?.isPaused == true)
        #expect(await fixture.activity.states.last?.staleDate == nil)
        // En pause, le top de maintien ne touche pas à l'activité.
        let count = await fixture.activity.states.count
        await fixture.tick(after: 60)
        #expect(await fixture.activity.states.count == count)
        fixture.advance(minutes: 1)
        await fixture.service.resume()
        let resumedAt = fixture.clock.now
        #expect(await fixture.activity.states.last?.staleDate == resumedAt.addingTimeInterval(RunSessionService.activityStaleAfter))
    }

    /// Sans localisation, rien ne garde l'app éveillée en arrière-plan : l'activité ne se dit pas interrompue après deux minutes,
    /// mais une app tuée ne laisse plus tourner le chrono jusqu'à la limite de 8 h du système (#291).
    @Test func aRunWithoutLocationGoesStaleOnlyAfterHours() async throws {
        let fixture = RunSessionFixture(location: StubRunLocationTracker(state: .denied))
        _ = try await fixture.service.start(.free())
        let stale = RunSessionService.unlocatedActivityStaleAfter
        #expect(stale >= 3 * 3_600)
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(stale))
        await fixture.tick(after: 20)
        #expect(await fixture.activity.states.last?.staleDate == fixture.start.addingTimeInterval(20 + stale))
    }

    /// Immobile, le système suspend les points et peut suspendre l'app : l'activité, remise à jour tout de suite, attend le
    /// rappel de course oubliée avant de se dire interrompue (#291). Le premier point la ramène à deux minutes.
    @Test func aStationaryRunnerWaitsForTheForgottenReminderBeforeGoingStale() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        let count = await fixture.activity.states.count
        await fixture.push(event: .stationary)
        #expect(await fixture.activity.states.count == count + 1)
        let still = try #require(await fixture.activity.states.last)
        #expect(still.staleDate == fixture.clock.now.addingTimeInterval(RunSessionService.forgottenAfter))
        // Un second « immobile » ne remet rien à jour.
        await fixture.push(event: .stationary)
        #expect(await fixture.activity.states.count == count + 1)
        await fixture.tick(after: 20)
        #expect(await fixture.activity.states.last?.staleDate == fixture.clock.now.addingTimeInterval(RunSessionService.forgottenAfter))
        let next = RunTraceFactory.point(northMeters: 100, second: 60, start: fixture.start)
        await fixture.push([next])
        await fixture.tick(after: 15)
        #expect(await fixture.activity.states.last?.staleDate == fixture.clock.now.addingTimeInterval(RunSessionService.activityStaleAfter))
    }
}
