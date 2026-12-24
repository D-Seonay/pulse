import PulseDomain
import WidgetFeature
import WidgetKit

struct RecoveryEntry: TimelineEntry {
    let date: Date
    let content: RecoveryWidgetContent
    /// The theme chosen in the app (Ivory or Steel), shared through the app group.
    var theme: Theme = .amber
}

/// Reads the app group's snapshot at each timeline: the app rewrites it after each sync and reloads the widget.
/// Dates come from the timeline entry, the calendar is the device's (the only exception to the injected clock).
struct RecoveryTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> RecoveryEntry {
        sampleEntry()
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (RecoveryEntry) -> Void) {
        completion(context.isPreview ? sampleEntry() : entries(now: .now).first ?? sampleEntry())
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<RecoveryEntry>) -> Void) {
        completion(Timeline(entries: entries(now: .now), policy: .atEnd))
    }

    private func entries(now: Date) -> [RecoveryEntry] {
        let calendar = Calendar.current
        let snapshot = WidgetSnapshotFile.appGroup()?.read()
        let theme = WidgetThemeStore.appGroup().read()
        WidgetUnitsStore.appGroup().apply()
        return RecoveryWidgetTimeline.entryDates(now: now, calendar: calendar).map { date in
            RecoveryEntry(date: date, content: .make(snapshot: snapshot, at: date, calendar: calendar), theme: theme)
        }
    }

    private func sampleEntry() -> RecoveryEntry {
        let now = Date.now
        return RecoveryEntry(date: now, content: .sample(at: now, calendar: .current))
    }
}
