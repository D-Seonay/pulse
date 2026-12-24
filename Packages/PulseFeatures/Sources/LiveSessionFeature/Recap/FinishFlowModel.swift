import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SupplementsFeature

/// The sequel to « Terminer » and « Abandonner » (spec M4 §14.6, §16): the confirmation, the end time of a forgotten
/// session, then the recap (finish) or the abandon. A session without a validated set never goes to the recap: it is
/// abandoned. Each step is a property the view reads; `onFinished` closes the session once saved or abandoned.
@MainActor
@Observable
public final class FinishFlowModel {
    public enum Intent: Sendable, Equatable {
        case finish
        case abandon
    }

    /// A pending confirmation.
    public enum Confirmation: Sendable, Equatable {
        /// « Il reste N séries prévues »: finish anyway?
        case unfinished(remaining: Int)
        case abandon
        /// « Terminer » without any validated set (issue #205): nothing to save, the abandon is offered instead of the recap.
        case nothingValidated
    }

    /// The session stayed open more than 3 h: the suggested end time, that of the last set plus its rest. On resume, the other
    /// choice is to continue the session rather than close it now.
    public struct ForgottenPrompt: Sendable, Equatable {
        public var intent: Intent
        public var suggestedEnd: Date
        public var isOnResume = false
    }

    public private(set) var confirmation: Confirmation?
    public private(set) var forgotten: ForgottenPrompt?
    public private(set) var recap: RecapModel?
    public private(set) var errorMessage: String?

    @ObservationIgnored private let live: LiveSessionModel
    @ObservationIgnored private var isProceeding = false
    /// « Continuer la séance » on resume: the last action of the session and the time of the answer. As long as the session
    /// has not moved, the question is not asked again, unless more than 3 h pass without action after the answer: that is a
    /// new oversight.
    @ObservationIgnored private var continued: (lastActionAt: Date, answeredAt: Date)?
    @ObservationIgnored private let onFinished: @MainActor () -> Void
    @ObservationIgnored private let onMinimize: (@MainActor () -> Void)?
    @ObservationIgnored private let onReviewWanted: (@MainActor () -> Void)?

    /// `onMinimize` closes the screen without finishing the session (`LiveSessionCoordinator.minimize`); `nil` without a
    /// banner to resume it, like an after-the-fact entry.
    /// `onReviewWanted` is called before `onFinished` when the saved recap wants a rating request: the screen that stays
    /// shown makes it once the full screen is closed.
    public init(live: LiveSessionModel, onFinished: @escaping @MainActor () -> Void,
                onMinimize: (@MainActor () -> Void)? = nil, onReviewWanted: (@MainActor () -> Void)? = nil) {
        self.live = live
        self.onFinished = onFinished
        self.onMinimize = onMinimize
        self.onReviewWanted = onReviewWanted
    }

    var calendar: Calendar { live.environment.calendar }

    /// True when the screen can be minimized: the session goes on and its « Reprendre » banner reopens it.
    public var canMinimize: Bool { onMinimize != nil }

    // MARK: Screen gestures

    /// « Terminer »: a confirmation if planned work sets remain unvalidated, otherwise the sequel. Without any validated set,
    /// there is nothing to save: the abandon is offered instead of the recap (issue #205).
    public func finishTapped() async {
        guard isIdle else { return }
        guard live.session.hasValidatedSet else {
            confirmation = .nothingValidated
            return
        }
        let remaining = live.session.plannedWorkingSets - live.session.doneWorkingSets
        if remaining > 0 {
            confirmation = .unfinished(remaining: remaining)
        } else {
            isProceeding = true
            defer { isProceeding = false }
            await start(.finish)
        }
    }

    /// « Abandonner »: always a confirmation.
    public func abandonTapped() {
        guard isIdle else { return }
        confirmation = .abandon
    }

    /// The confirmation closes without a choice (the system can close it without a button): the session stays as it is.
    public func cancelConfirmation() {
        confirmation = nil
    }

    /// The yes of the pending confirmation. The state is read and cleared right away: the window close that follows does not
    /// find it anymore. The returned task is the sequel, which the tests await.
    @discardableResult
    public func confirm() -> Task<Void, Never>? {
        guard let pending = confirmation, !isProceeding else { return nil }
        confirmation = nil
        let intent: Intent = if case .unfinished = pending { .finish } else { .abandon }
        return run { await $0.start(intent) }
    }

    /// The forgotten session was just reopened (spec M4 §16): the alert offers to finish it at `suggestedEnd`, which leads to
    /// the recap, or to continue, which closing it without a button also does (`cancelForgotten()`). Already shown, or
    /// dismissed less than 3 h ago without action, it is not shown again.
    public func offerToClose(at suggestedEnd: Date) {
        guard isIdle, !isStillContinued else { return }
        forgotten = ForgottenPrompt(intent: .finish, suggestedEnd: suggestedEnd, isOnResume: true)
    }

    /// True when finishing the forgotten session abandons it: without a validated set, nothing is saved, and the alert button
    /// says « Abandonner » instead of « Terminer à… ».
    public var closingForgottenAbandons: Bool {
        !live.session.hasValidatedSet
    }

    /// True when « Continuer la séance » still holds: the session has not moved since, and the answer is less than 3 h old.
    private var isStillContinued: Bool {
        guard let continued, live.session.lastActionAt == continued.lastActionAt else { return false }
        return live.environment.now().timeIntervalSince(continued.answeredAt) <= ActiveSessionService.forgottenAfter
    }

    /// The choice of the forgotten session alert: the suggested time (the default choice) or the current time. Same rule as
    /// `confirm()`: the choice is taken before the alert closes.
    @discardableResult
    public func chooseEnd(usingSuggestion: Bool) -> Task<Void, Never>? {
        guard let prompt = forgotten, !isProceeding else { return nil }
        forgotten = nil
        let endedAt = usingSuggestion ? prompt.suggestedEnd : live.environment.now()
        return run { await $0.complete(prompt.intent, endedAt: endedAt) }
    }

    /// The forgotten session alert closes without a button, or « Continuer la séance » on resume: the session stays open,
    /// nothing is saved or abandoned. This is the safe choice, since neither the suggested time nor the current time was
    /// wanted; « Terminer » reopens the alert.
    public func cancelForgotten() {
        if forgotten?.isOnResume == true { continued = (live.session.lastActionAt, live.environment.now()) }
        forgotten = nil
    }

    /// The header chevron: the screen closes, the session goes on and its « Reprendre » banner appears. No effect during a
    /// step of the sequel (confirmation, alert, recap).
    public func minimize() {
        guard isIdle, let onMinimize else { return }
        onMinimize()
    }

    /// « Enregistrer » or « Enregistrer sans évaluer l'effort » of the recap, once the session is written.
    public func recapSaved() {
        if recap?.shouldRequestReview == true { onReviewWanted?() }
        recap = nil
        onFinished()
    }

    /// « Revenir à la séance » of the recap: nothing is written yet, the session resumes as is and « Terminer » will open a
    /// new recap. No effect during a save.
    public func resumeFromRecap() {
        guard let recap, !recap.isSaving else { return }
        self.recap = nil
    }

    public func dismissError() {
        errorMessage = nil
    }

    // MARK: Sequel

    /// No step in progress: no confirmation, no alert, no recap, no sequel running.
    private var isIdle: Bool {
        !isProceeding && confirmation == nil && forgotten == nil && recap == nil
    }

    /// Starts the sequel, which holds `isProceeding` from the gesture to its end: a second « Terminer » or « Abandonner » waits.
    private func run(_ work: @escaping @MainActor (FinishFlowModel) async -> Void) -> Task<Void, Never> {
        isProceeding = true
        return Task { [self] in
            defer { isProceeding = false }
            await work(self)
        }
    }

    /// The end time: the one the service suggests for a forgotten session, the one entered for a past session, otherwise now.
    private func start(_ intent: Intent) async {
        errorMessage = nil
        if let suggested = await live.environment.service.suggestedEnd() {
            forgotten = ForgottenPrompt(intent: intent, suggestedEnd: suggested)
        } else {
            await complete(intent, endedAt: live.session.pastEndedAt ?? live.environment.now())
        }
    }

    /// Without a validated set, finishing amounts to abandoning: a forgotten, empty session, closed at the suggested time,
    /// does not open a recap and writes nothing.
    private func complete(_ intent: Intent, endedAt: Date) async {
        switch live.session.hasValidatedSet ? intent : .abandon {
        case .finish:
            // The session supplements only concern a session done today, not an after-the-fact entry.
            let supplements = live.session.isPastEntry ? nil : live.environment.supplements.map(SupplementsModel.init)
            // The photos taken during the session are in the live session model: the recap takes them over.
            let model = RecapModel(service: live.environment.service, endedAt: endedAt, supplements: supplements,
                                   photos: live.photos,
                                   reviewPrompt: live.session.isPastEntry ? nil : live.environment.reviewPrompt,
                                   isPastEntry: live.session.isPastEntry)
            recap = model
            await model.load()
        case .abandon:
            do {
                let abandoned = try await live.environment.service.abandon(endedAt: endedAt)
                LiveSessionTips.sessionSaved(abandoned, isPastEntry: live.session.isPastEntry)
                await live.discardPhotosIfUnsaved(after: abandoned)
                onFinished()
            } catch {
                errorMessage = String(localized: "Pulse n'a pas pu abandonner la séance.", bundle: .module)
            }
        }
    }
}

// MARK: - Texts

extension FinishFlowModel {
    /// « 08:41 », in the app calendar's time; « 8:41 AM » in the United States.
    nonisolated static func timeText(_ date: Date, calendar: Calendar) -> String {
        PulseDateText.time(date, calendar: calendar)
    }

    /// The title and the message of the confirmation for a session without a validated set.
    nonisolated static var nothingValidatedTitle: String {
        String(localized: "Aucune série validée", bundle: .module)
    }

    nonisolated static var nothingValidatedMessage: String {
        String(localized: "Sans série validée, rien n'est enregistré.", bundle: .module)
    }

    /// « Il reste 1 série prévue », « Il reste 3 séries prévues ».
    nonisolated static func remainingText(_ remaining: Int) -> String {
        remaining == 1 ? String(localized: "Il reste 1 série prévue", bundle: .module)
            : String(localized: "Il reste \(remaining) séries prévues", bundle: .module)
    }
}
