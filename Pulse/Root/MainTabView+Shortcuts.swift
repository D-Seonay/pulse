import SwiftUI

/// The Siri shortcut requests that the tabs handle as soon as they are there, cold launch included: the « Pourquoi »
/// screen of the score of the day and the start of the day's run; likewise the Night screen of a tapped bedtime
/// reminder. A request replaced by another (`task(id:)` cancels the previous one) opens nothing anymore.
extension MainTabView {
    /// « Pourquoi » from the score read by Siri: Today reloaded, then its « Pourquoi » screen. Without a score of the day
    /// to explain, Today simply stays displayed.
    func openPendingWhy() async {
        guard router.pendingWhy else { return }
        router.pendingWhy = false
        await refreshToday()
        guard !Task.isCancelled else { return }
        today.openWhy()
    }

    /// The Night screen from a bedtime reminder: Today reloaded (it then knows whether a cached night has enough to open
    /// it), then the Night screen. Without a night, Today simply stays displayed.
    func openPendingNight() async {
        guard router.pendingNight else { return }
        router.pendingNight = false
        await refreshToday()
        guard !Task.isCancelled else { return }
        today.requestNight()
    }

    /// « Lancer une course »: like the « Séance du jour » control, Today reloaded first (it computes the score of the day and
    /// its adjustments), then the Session tab reloaded, then the start screen of the adjusted run of the day, otherwise of
    /// a free run; the run in progress if there is one. A strength session or a mixed day in progress prevents it, with the
    /// usual message. A run screen already presented is not replaced.
    func startPendingRun() async {
        guard router.pendingRunStart else { return }
        router.pendingRunStart = false
        if run.current == nil {
            await refreshToday()
            await train.refresh()
            await waitWhile { train.isRefreshing }
        }
        guard !Task.isCancelled, !run.isPresented else { return }
        startRun(train.runLaunch())
    }

    /// Reloads Today; a read already in progress (cold launch, return to the foreground) makes `refresh()` come back
    /// right away: we wait for it.
    private func refreshToday() async {
        await today.refresh()
        await waitWhile { today.isLoading }
    }

    /// Waits until `condition` becomes false, five seconds at most; stops at once if the task is canceled.
    private func waitWhile(_ condition: () -> Bool) async {
        var waits = 0
        while condition(), waits < 50, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            waits += 1
        }
    }
}
