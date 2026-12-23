import Foundation
import PulseDomain

/// The rest timer (spec M4 §15.1), its end notification (§15.2) and the Live Activity (§15.3). The rest lives in its end date:
/// it stays right after a sleep or a relaunch.
extension ActiveSessionService {
    static let warmUpRestSeconds: TimeInterval = 60
    static let restStepSeconds: TimeInterval = 30

    /// The rest after the gesture. Validating a set starts the exercise's rest (60 s for a warm-up) and replaces the one
    /// in progress; unvalidating the set that started it stops it; −30 s never goes back before now.
    static func rest(after change: LiveSessionChange, before: LiveSession, session: LiveSession, now: Date) -> LiveRest? {
        let current = session.rest
        switch change {
        case let .validate(exercise, set):
            guard before.set(set, of: exercise)?.completedAt == nil, session.set(set, of: exercise)?.completedAt != nil else {
                return current
            }
            return session.restStarted(byValidating: set, of: exercise, now: now)
        case let .unvalidate(exercise, set):
            guard let current, current.exerciseID == exercise,
                  current.startedAt == before.set(set, of: exercise)?.completedAt else { return current }
            return nil
        case .restMinus30:
            guard var rest = current else { return nil }
            rest.endsAt = max(now, rest.endsAt.addingTimeInterval(-restStepSeconds))
            return rest.endsAt > now ? rest : nil
        case .restPlus30:
            guard var rest = current else { return nil }
            rest.endsAt = rest.endsAt.addingTimeInterval(restStepSeconds)
            return rest
        case .skipRest:
            return nil
        default:
            return current
        }
    }

    /// Reschedules the notification when the rest or the next set changes, cancels it when the rest stops, and updates
    /// the Live Activity when what it shows changes. A past session touches nothing.
    func publish(from old: LiveSession, to new: LiveSession) async {
        guard !new.isPastEntry else { return }
        if let rest = new.rest {
            let message = Self.restEndMessage(for: new)
            if rest != old.rest || message != Self.restEndMessage(for: old), await restNotificationsEnabled() {
                await restNotifier.scheduleRestEnd(at: rest.endsAt, message: message)
            }
        } else if old.rest != nil {
            await restNotifier.cancelRestEnd()
        }
        let state = Self.activityState(for: new)
        if state != Self.activityState(for: old) {
            await activity.update(state)
        }
    }

    /// The « Fin de repos » setting of the profile. Without a readable profile, the notification keeps its default value: on.
    public func restNotificationsEnabled() async -> Bool {
        (try? await profiles.load())?.restTimerNotificationEnabled ?? true
    }

    /// « Repos terminé »; « Développé couché à la barre, série 2 : 70 kg × 5 ».
    static func restEndMessage(for session: LiveSession) -> RestEndMessage {
        let title = String(localized: "Repos terminé", bundle: .module)
        guard let next = session.nextSetParts else { return RestEndMessage(title: title, body: session.title) }
        let body = next.values.map { String(localized: "\(next.name), série \(next.number) : \($0)", bundle: .module) }
            ?? String(localized: "\(next.name), série \(next.number)", bundle: .module)
        return RestEndMessage(title: title, body: body)
    }

    /// The title, the dates of the session and the rest, « Développé couché à la barre · série 2 · 70 kg × 5 », the set that « Valider »
    /// checks and the count of work sets: each set validated or unvalidated updates the activity.
    static func activityState(for session: LiveSession) -> SessionActivityState {
        let nextSet = session.nextSetParts.map { next in
            next.values.map { String(localized: "\(next.name) · série \(next.number) · \($0)", bundle: .module) }
                ?? String(localized: "\(next.name) · série \(next.number)", bundle: .module)
        }
        return SessionActivityState(sessionID: session.id, title: session.title, startedAt: session.startedAt,
                                    restStartedAt: session.rest?.startedAt, restEndsAt: session.rest?.endsAt, nextSet: nextSet,
                                    nextSetID: session.activityValidation?.set, doneSets: session.doneWorkingSets,
                                    plannedSets: session.plannedWorkingSets)
    }
}

extension LiveSession {
    /// Clears a rest whose end has passed.
    mutating func clearRest(endedBy now: Date) {
        if let rest, rest.endsAt <= now { self.rest = nil }
    }

    /// The rest started by validating the set: none after the last set of the session, nor as long as another exercise
    /// of the same superset has not done its work set of this round. A warm-up, outside the round, always starts its 60 s.
    fileprivate func restStarted(byValidating setID: UUID, of exerciseID: UUID, now: Date) -> LiveRest? {
        guard let exerciseIndex = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[exerciseIndex].sets.firstIndex(where: { $0.id == setID }),
              nextSet != nil else { return nil }
        guard let round = round(ofSet: setIndex, in: exerciseIndex) else {
            return LiveRest(startedAt: now, endsAt: now.addingTimeInterval(ActiveSessionService.warmUpRestSeconds),
                            exerciseID: exerciseID)
        }
        let partnerPending = block(containing: exerciseIndex).contains { index in
            index != exerciseIndex && isRoundPending(round, in: index)
        }
        guard !partnerPending else { return nil }
        let seconds = TimeInterval(exercises[exerciseIndex].restSeconds)
        return LiveRest(startedAt: now, endsAt: now.addingTimeInterval(seconds), exerciseID: exerciseID)
    }

    /// The set after the last validated one, as the notification and the Live Activity name it.
    fileprivate var nextSetParts: NextSetParts? {
        guard let next = nextSet(after: lastCheckedSet) else { return nil }
        let exercise = exercises[next.exerciseIndex]
        return NextSetParts(name: exercise.name, number: next.setIndex + 1,
                            values: LiveSessionText.planned(exercise.sets[next.setIndex], of: exercise))
    }
}

/// The exercise name, the set number in the exercise, and its planned values (« 70 kg × 5 ») if there are any.
private struct NextSetParts {
    var name: String
    var number: Int
    var values: String?
}
