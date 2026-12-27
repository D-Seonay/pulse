import Foundation
import Observation
import PulseDomain
import PulseServices

/// The recap of a saved mixed session: total, run and station times, each completed step with its difference from the last
/// session of the same day, then the overall RPE (no preselected value) and the note. « Terminer » writes them and closes.
@MainActor
@Observable
public final class MixedRecapModel {
    /// The values offered, from 1 to 10.
    public static let rpeRange = 1...10

    /// One completed step: its split and its signed difference, written and said.
    struct Row: Identifiable {
        var position: MixedStepPosition
        var name: String
        var target: String
        var time: String
        var spokenTime: String
        /// « −0:12 »; `nil` without the same step last time.
        var deltaText: String?
        var deltaSpoken: String?
        /// Negative when faster.
        var deltaSeconds: Double?
        var id: String { "\(position.round)-\(position.index)" }
    }

    public let recap: MixedRecap
    public let title: String
    public let startedAt: Date
    /// Stopped before the last step: the total only counts the completed steps. `nil` when the circuit is not known (a recap
    /// reopened after a relaunch, rebuilt from the saved session).
    public let isStopped: Bool?
    /// `nil`: « Pas évalué ».
    public var rpe: Int?
    public var note = ""
    public private(set) var isSaving = false
    let rows: [Row]
    /// Several rounds were done: the rows are grouped by round.
    let showsRounds: Bool

    @ObservationIgnored private let sessionID: UUID
    @ObservationIgnored private let service: MixedSessionService
    @ObservationIgnored private let onClose: @MainActor () -> Void

    /// `plannedSteps`: the number of steps of the circuit done; `nil` when it is not known.
    init(recap: MixedRecap, sessionID: UUID, title: String, startedAt: Date, plannedSteps: Int?, environment: MixedEnvironment,
         onClose: @escaping @MainActor () -> Void) {
        self.recap = recap
        self.title = title
        self.startedAt = startedAt
        isStopped = plannedSteps.map { recap.rows.count < $0 }
        showsRounds = recap.rows.contains { $0.position.round > 1 }
        self.sessionID = sessionID
        service = environment.service
        self.onClose = onClose
        rows = recap.rows.map { row in
            Row(position: row.position, name: environment.stepName(row.position.step), target: MixedText.detail(row.position.step),
                time: MixedScreenText.roundedClock(seconds: row.seconds),
                spokenTime: MixedScreenText.roundedSpokenClock(seconds: row.seconds),
                deltaText: MixedScreenText.delta(row.deltaSeconds), deltaSpoken: MixedScreenText.deltaSpoken(row.deltaSeconds),
                deltaSeconds: row.deltaSeconds)
        }
    }

    /// « Temps total »; « Temps des étapes faites » for a stopped session, and when it is not known whether it was stopped.
    var totalTitle: String { MixedScreenText.totalTitle(isStopped: isStopped != false) }

    /// « Séance terminée », « Séance arrêtée », or « Séance enregistrée » when it is not known whether it was stopped.
    var headerTitle: String { MixedScreenText.recapHeader(isStopped: isStopped) }

    var totalText: String { MixedScreenText.roundedClock(seconds: recap.totalSeconds) }

    /// « Terminer »: writes the RPE (or its absence) and the note, then closes the flow.
    public func finish() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        await service.completeRecap(sessionID: sessionID, rpe: rpe.map(Double.init), note: note)
        onClose()
    }
}
