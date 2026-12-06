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

    @Test func theSignalLossShowsWhilePaused() async throws {
        let fixture = RunSessionFixture()
        _ = try await started(fixture)
        await fixture.service.pause()
        await fixture.tick(after: 20)
        let paused = try #require(await fixture.service.current())
        #expect(paused.isPaused && paused.gps == .searching && paused.signalLost)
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

    @Test func aRunWithoutLocationHasNoStaleDate() async throws {
        // Sans localisation, rien ne garde l'app éveillée en arrière-plan : l'activité ne se dit pas interrompue à tort.
        let fixture = RunSessionFixture(location: StubRunLocationTracker(state: .denied))
        _ = try await fixture.service.start(.free())
        #expect(await fixture.activity.states.last?.staleDate == nil)
        await fixture.tick(after: 20)
        #expect(await fixture.activity.states.last?.staleDate == nil)
    }
}
