import PulseDomain
import WidgetFeature
import WidgetKit

struct StreakEntry: TimelineEntry {
    let date: Date
    let content: StreakWidgetContent
    /// L'ambiance choisie dans l'app (Ivoire ou Acier), partagée par le groupe d'apps.
    var theme: Theme = .amber
}

/// Reads the streak state to feed the « Régularité » widget on the home screen and the lock screen.
struct StreakTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry {
        sampleEntry()
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (StreakEntry) -> Void) {
        completion(context.isPreview ? sampleEntry() : entries(now: .now).first ?? sampleEntry())
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<StreakEntry>) -> Void) {
        completion(Timeline(entries: entries(now: .now), policy: .atEnd))
    }

    private func entries(now: Date) -> [StreakEntry] {
        let calendar = Calendar.current
        let snapshot = WidgetSnapshotFile.appGroup()?.read()
        let theme = WidgetThemeStore.appGroup().read()
        WidgetUnitsStore.appGroup().apply()
        return RecoveryWidgetTimeline.entryDates(now: now, calendar: calendar).map { date in
            StreakEntry(date: date, content: .make(snapshot: snapshot, at: date, calendar: calendar), theme: theme)
        }
    }

    private func sampleEntry() -> StreakEntry {
        let now = Date.now
        return StreakEntry(date: now, content: .sample(at: now, calendar: .current))
    }
}
