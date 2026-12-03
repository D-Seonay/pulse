#if DEBUG
import Foundation
import PulseWatchLink
import SwiftUI

/// Des séances d'exemple, pour les aperçus et le mode de démonstration des tests d'interface (`WatchDemo`).
enum WatchSamples {
    static let sessionID = UUID(uuidString: "6F1C2A4E-0B7D-4C1E-9A55-3D2B8E7F0A11") ?? UUID()
    static let firstSetID = UUID(uuidString: "0D4E5F60-1A2B-4C3D-8E9F-A0B1C2D3E4F5") ?? UUID()
    static let nextSetID = UUID(uuidString: "1E5F6071-2B3C-4D4E-9FA0-B1C2D3E4F506") ?? UUID()
    /// Une séance commencée il y a 24 min 13 s, fixée au premier usage : la durée ne saute pas d'un état à l'autre.
    static let startedAt = Date.now.addingTimeInterval(-(24 * 60 + 13))

    static func bench(number: Int = 2, weightKg: Double? = 70, reps: Int? = 5, id: UUID = firstSetID) -> WatchSet {
        WatchSet(
            setID: id, exerciseName: "Développé couché", number: number, count: 4, kind: .working, load: .external,
            tracksDuration: false, weightKg: weightKg, reps: reps, durationSeconds: nil, isEdited: false, incrementKg: 2.5,
            lastWeightKg: weightKg == nil ? nil : 67.5, lastReps: reps, lastDurationSeconds: nil
        )
    }

    static func state(
        current: WatchSet?, rest: WatchRest? = nil, startedAt: Date = WatchSamples.startedAt,
        lastActionAt: Date = .now, revision: Date = .now, ending: WatchSessionEnding? = nil
    ) -> WatchSessionState {
        WatchSessionState(
            sessionID: sessionID, revision: revision, title: "Push", startedAt: startedAt, lastActionAt: lastActionAt,
            current: current, rest: rest, doneSets: (current?.number ?? 5) - 1, plannedSets: 4, weightUnit: .kg, ending: ending
        )
    }

    /// La série 2 à faire.
    static func setState(revision: Date = .now) -> WatchSessionState {
        state(current: bench(), revision: revision)
    }

    /// Le repos après la série 2 : 1 min 42 restantes, la série 3 ensuite.
    static func restState(revision: Date = .now, now: Date = .now) -> WatchSessionState {
        let next = bench(number: 3, id: nextSetID)
        let rest = WatchRest(
            startedAt: now.addingTimeInterval(-18), endsAt: now.addingTimeInterval(102), nextSet: "Développé couché, série 3"
        )
        return state(current: next, rest: rest, lastActionAt: now, revision: revision)
    }
}

/// Les situations montrées par les aperçus.
enum WatchPreviewScenario {
    case idle, healthPermission, set, setEdited, setMissingValue, setUnreachable, setNotSent, setHealthDenied
    case rest, restUnreachable, allDone, ended, waitingOnPhone
}

/// Un `WatchSessionModel` branché sur les doublures de `PulseWatchLink`, amené dans la situation voulue par les mêmes entrées que
/// sur la montre (état reçu, lien retrouvé, geste).
@MainActor
enum PreviewModels {
    static func model(for scenario: WatchPreviewScenario) async -> WatchSessionModel {
        let state = state(for: scenario)
        let link = StubWatchPhoneLink(isReachable: false) { message in
            // « Non envoyé » : la commande reste sans réponse.
            if scenario == .setNotSent, case .command = message { return nil }
            return .state(state)
        }
        let model = WatchSessionModel(
            link: link, workout: StubWatchWorkout(authorization: authorization(for: scenario), heartRates: [128]),
            haptics: StubWatchHaptics(), announcer: StubWatchAnnouncer(), now: Date.init,
            // Aucun minuteur ne se déclenche dans un aperçu : l'écran reste celui qu'on regarde.
            sleep: { _ in try await Task.sleep(for: .seconds(86_400)) }
        )
        await drive(model, link: link, to: scenario, state: state)
        return model
    }

    private static func drive(
        _ model: WatchSessionModel, link: StubWatchPhoneLink, to scenario: WatchPreviewScenario, state: WatchSessionState?
    ) async {
        switch scenario {
        case .idle:
            return
        case .setUnreachable, .restUnreachable:
            await model.receive(.message(.state(state)))
        case .ended:
            await model.receive(.message(.state(WatchSamples.setState(revision: .now.addingTimeInterval(-60)))))
            await model.receive(.message(.state(state)))
        default:
            await link.setReachable(true)
            await model.reachabilityChanged(true)  // demande l'état, que la doublure rend
        }
        switch scenario {
        case .setEdited:
            model.focusedField = .weight
            await model.crown(steps: 1)
        case .setNotSent:
            await model.validate()
        default:
            break
        }
    }

    private static func state(for scenario: WatchPreviewScenario) -> WatchSessionState? {
        switch scenario {
        case .idle: nil
        case .rest, .restUnreachable: WatchSamples.restState()
        case .setMissingValue: WatchSamples.state(current: WatchSamples.bench(number: 1, weightKg: nil, reps: nil))
        case .allDone: WatchSamples.state(current: nil)
        case .ended: WatchSamples.state(current: WatchSamples.bench(), ending: .finished(endedAt: .now))
        case .waitingOnPhone: WatchSamples.state(current: WatchSamples.bench(), lastActionAt: .now.addingTimeInterval(-4 * 3600))
        default: WatchSamples.setState()
        }
    }

    private static func authorization(for scenario: WatchPreviewScenario) -> WatchHealthAuthorization {
        switch scenario {
        case .healthPermission: .notDetermined
        case .setHealthDenied: .denied
        default: .authorized
        }
    }
}

/// Un aperçu : le modèle de la situation, puis la vue, sur fond noir.
struct WatchPreview<Content: View>: View {
    let scenario: WatchPreviewScenario
    let content: (WatchSessionModel) -> Content

    @State private var model: WatchSessionModel?

    init(_ scenario: WatchPreviewScenario, @ViewBuilder content: @escaping (WatchSessionModel) -> Content) {
        self.scenario = scenario
        self.content = content
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let model { content(model) }
        }
        .task { model = await PreviewModels.model(for: scenario) }
    }
}
#endif
