import AppIntents
import Foundation
import LiveSessionFeature
import PulseLiveActivity
import PulseServices
import RunFeature

/// Plugs the Live Activity buttons −30 s, +30 s, Skip and Validate into the app's only session service (spec M4 §5.2): it
/// records the rest, updates the activity and reschedules the notification; the open screen then rereads the session. The Pause
/// and Resume buttons of the run Live Activity go the same way through the only run service (spec V2a §4.4).
@MainActor
final class SessionIntentWiring {
    private let service: ActiveSessionService
    private let runService: RunSessionService
    /// The tabs' session, set by the root; `nil` before the tabs or when a button wakes the app in the background.
    weak var coordinator: LiveSessionCoordinator?
    /// The tabs' run, set by the root, in the same cases as `coordinator`.
    weak var runCoordinator: RunCoordinator?

    init(service: ActiveSessionService, runService: RunSessionService) {
        self.service = service
        self.runService = runService
    }

    /// At launch, before an intent runs.
    func install() {
        SessionIntentBridge.handler = { control in
            await self.handle(control)
        }
        SessionIntentBridge.validateHandler = { setID in
            await self.validate(set: setID)
        }
        RunIntentBridge.handler = { control in
            await self.handle(control)
        }
    }

    /// Without a run in progress, the button of a stale activity changes nothing; the banner and the open screen reread the run.
    func handle(_ control: RunControl) async {
        switch control {
        case .pause: await runService.pause()
        case .resume: await runService.resume()
        }
        await runCoordinator?.refresh()
    }

    /// Without a session in progress, the button of a stale activity changes nothing.
    func handle(_ control: RestControl) async {
        _ = try? await service.apply(Self.change(for: control))
        await coordinator?.refresh()
    }

    /// « Valider » checks the set the activity was showing, if it is still the next one; the open screen rereads the session. Once the
    /// gesture is done, its tip no longer shows (issue #100): the intent runs here, where TipKit is configured.
    func validate(set setID: UUID) async {
        if (try? await service.validateFromActivity(set: setID)) != nil {
            LiveSessionTips.performed(.validateFromActivity)
        }
        await coordinator?.refresh()
    }

    static func change(for control: RestControl) -> LiveSessionChange {
        switch control {
        case .minus30: .restMinus30
        case .plus30: .restPlus30
        case .skip: .skipRest
        }
    }
}

/// The Live Activity intents, declared by the app that runs them.
struct PulseAppIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [PulseLiveActivityIntents.self]
    }
}
