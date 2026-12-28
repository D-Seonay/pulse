import SwiftUI
import WidgetFeature
import WidgetKit

@main
struct PulseWidgetsBundle: WidgetBundle {
    /// The weight unit chosen in the app, before any text; the timelines and the Live Activities read it afterwards.
    init() {
        WidgetUnitsStore.appGroup().apply()
    }

    var body: some Widget {
        RecoveryWidget()
        StreakWidget()
        TodaySessionWidget()
        WeekWidget()
        LoadWidget()
        NextWorkoutWidget()
        LaunchSessionControlWidget()
        RecoveryScoreControlWidget()
        SessionLiveActivity()
        RunLiveActivity()
        MixedLiveActivity()
    }
}
