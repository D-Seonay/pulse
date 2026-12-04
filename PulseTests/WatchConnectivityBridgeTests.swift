import Foundation
@testable import Pulse
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import PulseWatchLink
import Synchronization
import Testing

/// Le pont WatchConnectivity de l'iPhone (spec V2c §4.2 et §5.3), avec un faux `WCSession` : l'état part par le contexte
/// d'application et, montre joignable, par message ; les commandes de la montre passent par le service de séance ; les comptes
/// rendus par la passation Santé.
@Suite struct WatchConnectivityBridgeTests {
    private static let start = Date(timeIntervalSince1970: 1_793_000_000)

    private static func state(_ id: UUID = UUID(), ending: WatchSessionEnding? = nil) -> WatchSessionState {
        WatchSessionState(sessionID: id, revision: start, title: "Push", startedAt: start, lastActionAt: start, current: nil,
                          rest: nil, doneSets: 0, plannedSets: 0, weightUnit: .kg, ending: ending)
    }

    private static func decoded(_ payload: Data?) -> WatchMessage? {
        guard case let .message(message) = WatchCodec.decode(payload) else { return nil }
        return message
    }

    private static func payload(_ message: WatchMessage) throws -> Data {
        try WatchCodec.encode(message)
    }

    @Test func nothingIsSentWithoutAPairedWatch() async {
        for status in [
            WatchLinkStatus(isActivated: true, isPaired: false, isWatchAppInstalled: false, isReachable: false),
            WatchLinkStatus(isActivated: true, isPaired: true, isWatchAppInstalled: false, isReachable: true),
            WatchLinkStatus(isActivated: false, isPaired: true, isWatchAppInstalled: true, isReachable: true)
        ] {
            let transport = RecordingWatchTransport(status: status)
            let launcher = RecordingWatchAppLauncher()
            let bridge = WatchConnectivityBridge(transport: transport, launcher: launcher,
                                                 preferences: InMemoryWatchPreferencesStore())
            await bridge.start(Self.state())
            await bridge.update(Self.state())
            await bridge.end(Self.state(ending: .abandoned))
            await bridge.end(nil)
            await bridge.forwardDeletion(workoutID: UUID())
            #expect(transport.contexts.isEmpty && transport.messages.isEmpty && transport.userInfos.isEmpty)
            #expect(launcher.launches == 0)
        }
    }

    @Test func contextIsAlwaysUpdatedAndMessageOnlyWhenReachable() async {
        let transport = RecordingWatchTransport(status: .watchApp(reachable: false))
        let bridge = WatchConnectivityBridge(transport: transport, launcher: RecordingWatchAppLauncher(),
                                             preferences: InMemoryWatchPreferencesStore())
        let away = Self.state()
        await bridge.update(away)
        #expect(transport.contexts.map(Self.decoded) == [.state(away)])
        #expect(transport.messages.isEmpty)

        transport.setStatus(.watchApp(reachable: true))
        let near = Self.state()
        await bridge.update(near)
        #expect(transport.contexts.map(Self.decoded) == [.state(away), .state(near)])
        #expect(transport.messages.map(Self.decoded) == [.state(near)])
    }

    /// L'état final porte la fin : il reste le dernier contexte, jamais écrasé par « aucune séance » avant que la montre l'ait lu.
    @Test func endLeavesTheFinalStateInTheContext() async {
        let transport = RecordingWatchTransport(status: .watchApp(reachable: true))
        let bridge = WatchConnectivityBridge(transport: transport, launcher: RecordingWatchAppLauncher(),
                                             preferences: InMemoryWatchPreferencesStore())
        let final = Self.state(ending: .finished(endedAt: Self.start.addingTimeInterval(3_600)))
        await bridge.end(final)
        #expect(transport.contexts.map(Self.decoded) == [.state(final)])
        #expect(transport.messages.map(Self.decoded) == [.state(final)])

        // Sans état final (snapshot illisible, effacement) : « aucune séance ».
        await bridge.end(nil)
        #expect(transport.contexts.map(Self.decoded).last == .state(nil))
    }

    @Test func launcherRespectsThePreference() async {
        let transport = RecordingWatchTransport(status: .watchApp(reachable: false))
        let launcher = RecordingWatchAppLauncher()
        let preferences = InMemoryWatchPreferencesStore()
        let bridge = WatchConnectivityBridge(transport: transport, launcher: launcher, preferences: preferences)
        #expect(preferences.opensWatchAppOnStart)

        await bridge.start(Self.state())
        #expect(launcher.launches == 1)

        preferences.setOpensWatchAppOnStart(false)
        let state = Self.state()
        await bridge.start(state)
        #expect(launcher.launches == 1)
        // Sans ouverture, l'état part quand même : une app montre ouverte à la main le reçoit.
        #expect(transport.contexts.map(Self.decoded).last == .state(state))
    }

    @Test func commandMessageRepliesWithTheNewState() async throws {
        let dependencies = AppDependencies.testing()
        let service = dependencies.liveSession
        _ = try await service.start(.free(policy: ProgressionPolicy(allowsIncrease: true)))
        let added = try await service.newExercises([.content(id: "bench-press-barbell")])
        let bench = try #require(try await service.apply(.addExercises(added)).exercises.first)
        let bridge = WatchConnectivityBridge(transport: RecordingWatchTransport(status: .watchApp(reachable: true)),
                                             launcher: RecordingWatchAppLauncher(), preferences: InMemoryWatchPreferencesStore())
        bridge.connect(service: service, handoff: nil, heartRates: RecapHeartRates())
        let began = Self.start

        let command = WatchMessage.command(
            .validate(setID: bench.sets[0].id, weightKg: 60, reps: 8, durationSeconds: nil), workout: .running(beganAt: began))
        let reply = Self.decoded(await bridge.reply(to: try Self.payload(command)))

        guard case let .state(state)? = reply, let state else { Issue.record("état attendu : \(String(describing: reply))"); return }
        #expect(state.current?.setID == bench.sets[1].id)
        let stored = try #require(await service.current())
        #expect(stored.exercises[0].sets[0].completedAt != nil)
        #expect(stored.exercises[0].sets[0].weightKg == 60 && stored.exercises[0].sets[0].reps == 8)
        #expect(stored.watchWorkoutBeganAt == began)
    }

    @Test func stateRequestRepliesWithTheStoredSession() async throws {
        let dependencies = AppDependencies.testing()
        let session = try await dependencies.liveSession.start(.free(policy: ProgressionPolicy(allowsIncrease: true)))
        let bridge = WatchConnectivityBridge(transport: RecordingWatchTransport(status: .watchApp(reachable: true)),
                                             launcher: RecordingWatchAppLauncher(), preferences: InMemoryWatchPreferencesStore())
        bridge.connect(service: dependencies.liveSession, handoff: nil, heartRates: RecapHeartRates())

        let reply = Self.decoded(await bridge.reply(to: try Self.payload(.requestState(workout: .none))))
        guard case let .state(state)? = reply else { Issue.record("état attendu"); return }
        #expect(state?.sessionID == session.id)

        // Un message illisible reçoit lui aussi l'état courant : la montre n'attend pas son délai pour rien.
        let unreadable = Self.decoded(await bridge.reply(to: Data("{}".utf8)))
        guard case let .state(current)? = unreadable else { Issue.record("état attendu"); return }
        #expect(current?.sessionID == session.id)
    }

    /// Un snapshot illisible (iPhone pas encore déverrouillé) n'est pas « aucune séance » : la réponse est vide, la montre garde
    /// sa séance HealthKit (« Non envoyé » pour une commande, demande d'état ignorée).
    @Test func unreadableStoreGetsAnEmptyReply() async throws {
        let dependencies = AppDependencies.testing()
        let service = ActiveSessionService(
            store: UnreadableActiveSessionStore(), workouts: dependencies.workouts, profiles: dependencies.profiles,
            settings: dependencies.exerciseSettings, userExercises: dependencies.userExercises, records: dependencies.records,
            library: dependencies.content, restNotifier: StubRestTimerNotifier(), activity: StubSessionActivityController(),
            calendar: dependencies.calendar, now: { Self.start })
        let transport = RecordingWatchTransport(status: .watchApp(reachable: true))
        let bridge = WatchConnectivityBridge(transport: transport, launcher: RecordingWatchAppLauncher(),
                                             preferences: InMemoryWatchPreferencesStore())
        bridge.connect(service: service, handoff: nil, heartRates: RecapHeartRates())

        let command = WatchMessage.command(.skipRest(restStartedAt: Self.start), workout: .running(beganAt: Self.start))
        #expect(await bridge.reply(to: try Self.payload(command)) == nil)
        #expect(await bridge.reply(to: try Self.payload(.requestState(workout: .running(beganAt: Self.start)))) == nil)
        #expect(await bridge.reply(to: Data("{}".utf8)) == nil)
        await bridge.watchLinkChanged()
        #expect(transport.contexts.isEmpty && transport.messages.isEmpty)
    }

    /// Une séance démarrée avant l'activation de la session (intention au lancement à froid) rejoint la montre dès qu'elle peut
    /// recevoir l'état, sans ouvrir l'app montre après coup.
    @Test func linkChangePublishesTheLiveSession() async throws {
        let dependencies = AppDependencies.testing()
        let transport = RecordingWatchTransport(status: .unavailable)
        let launcher = RecordingWatchAppLauncher()
        let bridge = WatchConnectivityBridge(transport: transport, launcher: launcher,
                                             preferences: InMemoryWatchPreferencesStore())
        bridge.connect(service: dependencies.liveSession, handoff: nil, heartRates: RecapHeartRates())
        await bridge.watchLinkChanged()
        #expect(transport.contexts.isEmpty)

        transport.setStatus(.watchApp(reachable: false))
        await bridge.watchLinkChanged()
        #expect(transport.contexts.isEmpty)  // pas de séance : rien

        let session = try await dependencies.liveSession.start(.free(policy: ProgressionPolicy(allowsIncrease: true)))
        await bridge.watchLinkChanged()
        guard case let .state(state)? = transport.contexts.last.flatMap(Self.decoded) else { Issue.record("état attendu"); return }
        #expect(state?.sessionID == session.id)
        #expect(launcher.launches == 0)
    }

    @Test func replyHandlerRunsOnce() {
        let replies = Mutex<[[String: Data]]>([])
        let reply = WatchReply { message in
            replies.withLock { $0.append(message.compactMapValues { $0 as? Data }) }
        }
        let payload = Data("état".utf8)
        reply.send(payload)
        reply.send(nil)
        #expect(replies.withLock { $0 } == [[WatchCodec.key: payload]])
    }

    @Test func reportIsHandedToTheHandoff() async throws {
        let dependencies = AppDependencies.testing()
        let writer = StubWorkoutHealthWriter()
        let exporter = HealthWorkoutExporter(writer: writer, workouts: dependencies.workouts, profiles: dependencies.profiles,
                                             measurements: dependencies.bodyMeasurements, calendar: dependencies.calendar)
        let handoffs = InMemoryWatchHandoffStore()
        let handoff = WatchHealthHandoff(exporter: exporter, writer: writer, workouts: dependencies.workouts, store: handoffs,
                                         now: { Self.start.addingTimeInterval(4_000) })
        let session = WorkoutSession(startedAt: Self.start, endedAt: Self.start.addingTimeInterval(3_600), kind: .strength,
                                     source: .pulse, status: .completed, title: "Push", durationMinutes: 60,
                                     createdAt: Self.start, updatedAt: Self.start)
        try await dependencies.workouts.save(session)
        handoffs.add(WatchHandoff(sessionID: session.id, endedAt: Self.start.addingTimeInterval(3_600)))
        let heartRates = RecapHeartRates()
        let bridge = WatchConnectivityBridge(transport: RecordingWatchTransport(status: .watchApp(reachable: true)),
                                             launcher: RecordingWatchAppLauncher(), preferences: InMemoryWatchPreferencesStore())
        bridge.connect(service: dependencies.liveSession, handoff: handoff, heartRates: heartRates)
        let changes = Mutex(0)
        bridge.onSessionChange { changes.withLock { $0 += 1 } }
        let workoutID = UUID()

        let report = WatchWorkoutReport(sessionID: session.id, outcome: .saved(workoutID: workoutID), averageHeartRate: 118,
                                        maxHeartRate: 162)
        await bridge.receive(userInfo: try Self.payload(.workoutReport(report)))

        #expect(try await dependencies.workouts.session(id: session.id)?.healthKitUUID == workoutID.uuidString)
        #expect(handoffs.all().isEmpty)
        #expect(heartRates.summary(for: session.id) == WorkoutHeartRateSummary(average: 118, max: 162))
        #expect(changes.withLock { $0 } == 1)
    }

    @Test func deletionIsForwardedByUserInfo() async {
        let transport = RecordingWatchTransport(status: .watchApp(reachable: false))
        let bridge = WatchConnectivityBridge(transport: transport, launcher: RecordingWatchAppLauncher(),
                                             preferences: InMemoryWatchPreferencesStore())
        let id = UUID()
        await bridge.forwardDeletion(workoutID: id)
        #expect(transport.userInfos.map(Self.decoded) == [.deleteWorkout(id)])
        #expect(transport.contexts.isEmpty && transport.messages.isEmpty)
    }

    @Test func eraseClearsTheWatchPreferenceAndHandoffs() async throws {
        let dependencies = AppDependencies.testing()
        dependencies.watch.preferences.setOpensWatchAppOnStart(false)
        let handoffs = UserDefaultsWatchHandoffStore(suiteName: AppDependencies.testingDefaultsSuite)
        handoffs.add(WatchHandoff(sessionID: UUID(), endedAt: Self.start))

        try await dependencies.eraser.eraseEverything(options: EraseOptions(includeAppleHealth: false))

        #expect(dependencies.watch.preferences.opensWatchAppOnStart)
        #expect(handoffs.all().isEmpty)
    }
}

extension WatchLinkStatus {
    /// Montre jumelée, app montre installée, session activée.
    fileprivate static func watchApp(reachable: Bool) -> WatchLinkStatus {
        WatchLinkStatus(isActivated: true, isPaired: true, isWatchAppInstalled: true, isReachable: reachable)
    }
}

/// Faux `WCSession` : garde ce qui part, dans l'ordre.
private final class RecordingWatchTransport: WatchTransport {
    private struct Sent {
        var contexts: [Data] = []
        var messages: [Data] = []
        var userInfos: [Data] = []
    }

    private let current: Mutex<WatchLinkStatus>
    private let sent = Mutex(Sent())

    init(status: WatchLinkStatus) {
        current = Mutex(status)
    }

    var status: WatchLinkStatus { current.withLock { $0 } }
    var contexts: [Data] { sent.withLock { $0.contexts } }
    var messages: [Data] { sent.withLock { $0.messages } }
    var userInfos: [Data] { sent.withLock { $0.userInfos } }

    func setStatus(_ status: WatchLinkStatus) {
        current.withLock { $0 = status }
    }

    func activate(receiver: any WatchMessageReceiving) {}

    func updateApplicationContext(_ payload: Data) throws {
        sent.withLock { $0.contexts.append(payload) }
    }

    func sendMessage(_ payload: Data) {
        sent.withLock { $0.messages.append(payload) }
    }

    func transferUserInfo(_ payload: Data) {
        sent.withLock { $0.userInfos.append(payload) }
    }
}

private final class RecordingWatchAppLauncher: WatchAppLaunching {
    private let count = Mutex(0)

    var launches: Int { count.withLock { $0 } }

    func launchWatchApp() {
        count.withLock { $0 += 1 }
    }
}

/// Un snapshot qui ne se lit jamais : un magasin indisponible, iPhone pas encore déverrouillé.
private actor UnreadableActiveSessionStore: ActiveSessionStore {
    struct Failure: Error {}

    func load() async throws -> ActiveSessionSnapshot? {
        throw Failure()
    }

    func save(_ snapshot: ActiveSessionSnapshot) async throws {
        throw Failure()
    }

    func clear() async throws {
        throw Failure()
    }
}
