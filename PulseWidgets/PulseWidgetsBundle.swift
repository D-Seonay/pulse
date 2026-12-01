import SwiftUI
import WidgetFeature
import WidgetKit

@main
struct PulseWidgetsBundle: WidgetBundle {
    /// L'unité de poids choisie dans l'app, avant tout texte ; les chronologies et les Live Activities la relisent ensuite.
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
    }
}
