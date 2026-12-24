import PulseDomain
import WidgetFeature
import WidgetKit

struct TodaySessionEntry: TimelineEntry {
    let date: Date
    let content: TodaySessionWidgetContent
    /// The theme chosen in the app (Ivoire or Acier), shared through the app group.
    var theme: Theme = .amber
}

/// Reads the snapshot to feed the Today's session widget on the Home Screen and the Lock Screen.
struct TodaySessionTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodaySessionEntry {
        sampleEntry()
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (TodaySessionEntry) -> Void) {
        completion(context.isPreview ? sampleEntry() : entries(now: .now).first ?? sampleEntry())
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<TodaySessionEntry>) -> Void) {
        completion(Timeline(entries: entries(now: .now), policy: .atEnd))
    }

    private func entries(now: Date) -> [TodaySessionEntry] {
        let calendar = Calendar.current
        let snapshot = WidgetSnapshotFile.appGroup()?.read()
        let theme = WidgetThemeStore.appGroup().read()
        WidgetUnitsStore.appGroup().apply()
        return RecoveryWidgetTimeline.entryDates(now: now, calendar: calendar).map { date in
            TodaySessionEntry(date: date, content: .make(snapshot: snapshot, at: date, calendar: calendar), theme: theme)
        }
    }

    private func sampleEntry() -> TodaySessionEntry {
        let now = Date.now
        return TodaySessionEntry(date: now, content: .sample(at: now, calendar: .current))
    }
}
