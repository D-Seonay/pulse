import LiveSessionFeature
import MixedSessionFeature
import RunFeature

extension AppRootModel {
    /// At launch and on return to the foreground: the session in progress, then the run and the mixed day, each with its
    /// interrupted draft to offer or its attached session whose screen reopens.
    func refreshActivities() async {
        await refreshLiveSession()
        await run?.refresh()
        await mixed?.refresh()
    }

    /// After a full erase: the session, the run and the mixed day in progress are abandoned, with no Live Activity or
    /// notification left; their drafts were just erased.
    func discardActivitiesAfterErase() async {
        await dependencies.liveSession.discardAfterErase()
        await dependencies.run.service.discard()
        await dependencies.mixed.service.discardInterrupted()
    }

    /// The tabs' mixed day: one session at a time, so it reads the tabs' strength session and run, without retaining them.
    func makeMixedCoordinator(liveSession: LiveSessionCoordinator, run: RunCoordinator) -> MixedCoordinator {
        MixedCoordinator(environment: dependencies.mixedEnvironment(
            isStrengthSessionActive: { [weak liveSession] in liveSession?.current != nil },
            isRunActive: { [weak run] in run?.current != nil }))
    }
}
