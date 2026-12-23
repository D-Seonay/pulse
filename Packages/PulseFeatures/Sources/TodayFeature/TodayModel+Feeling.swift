import CheckInFeature
import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

extension TodayModel {
    /// The morning feeling can be given as long as today's score is measured and not yet frozen (noon).
    var canGiveFeeling: Bool {
        guard let recovery = scoredToday else { return false }
        return !recovery.isEstimated && recovery.frozenAt == nil
    }

    /// Saves the morning feeling next to the measured score: a light modifier (± 5 points at most), which can make the
    /// session more cautious but never raise the category. No effect without a measured, unfrozen score, with incomplete
    /// answers or during a save in progress.
    func submitFeeling() async {
        guard !isSubmittingFeeling, canGiveFeeling, let answers = feeling.answers else { return }
        isSubmittingFeeling = true
        defer { isSubmittingFeeling = false }
        feelingError = nil
        do {
            let updated = try await environment.refresher.saveCheckIn(answers)
            feeling.selection = [:]
            todayCheckIn = CheckIn(day: updated.day, answers: answers, score: CheckInScorer.score(answers),
                                   createdAt: updated.updatedAt, updatedAt: updated.updatedAt)
            applyWritten(updated)
            environment.onDataChanged()
        } catch DailyScoreError.frozen {
            // Noon has passed in the meantime: the frozen score no longer moves, Today reloads.
            await refresh()
        } catch {
            feelingError = String(localized: "Pulse n'a pas pu enregistrer ton ressenti.", bundle: .module)
        }
    }
}
