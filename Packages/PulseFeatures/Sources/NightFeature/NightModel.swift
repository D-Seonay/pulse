import Foundation
import Observation
import PulseDomain
import PulseServices

/// The state of the Night screen (sleep spec §6.3): the nights of the cache and the one displayed. ‹ and › go to the
/// neighboring night that has data; nights with no sleep are never in the list.
@MainActor
@Observable
public final class NightModel {
    private(set) var details: [NightDetail] = []
    private(set) var index: Int?
    private(set) var hasLoaded = false
    /// The sleep goal of the profile, read at each `load()`; the default goal before.
    private(set) var goalMinutes = SleepGoal.defaultMinutes

    @ObservationIgnored private let service: NightDetailService
    @ObservationIgnored private let initialDay: Date?
    @ObservationIgnored let calendar: Calendar

    /// `initialDay`: an instant of the wake-up day to open; with no night that day (or no day), the most recent.
    public init(service: NightDetailService, initialDay: Date?, calendar: Calendar) {
        self.service = service
        self.initialDay = initialDay
        self.calendar = calendar
    }

    var current: NightDetail? {
        index.map { details[$0] }
    }

    var canGoBack: Bool {
        index.map { $0 > 0 } ?? false
    }

    var canGoForward: Bool {
        index.map { $0 < details.count - 1 } ?? false
    }

    /// The night that ‹ would open, for the VoiceOver label of the button.
    var previous: NightDetail? {
        guard let index, index > 0 else { return nil }
        return details[index - 1]
    }

    /// The night that › would open.
    var next: NightDetail? {
        guard let index, index < details.count - 1 else { return nil }
        return details[index + 1]
    }

    /// Reads the nights of the cache. On the first read, the screen opens on `initialDay`, otherwise on the most recent night. On
    /// later ones (return to foreground), the night being viewed stays displayed; when it was the most recent, the screen follows the
    /// new night that arrived in the meantime.
    public func load() async {
        let shown = current?.night.day
        let wasOnLatest = index.map { $0 == details.count - 1 } ?? true
        details = await service.nights()
        goalMinutes = await service.sleepGoalMinutes()
        let latest = details.isEmpty ? nil : details.count - 1
        if hasLoaded {
            index = wasOnLatest ? latest : details.firstIndex { $0.night.day == shown } ?? latest
        } else {
            let wanted = initialDay.map { calendar.startOfDay(for: $0) }
            index = details.firstIndex { $0.night.day == wanted } ?? latest
        }
        hasLoaded = true
    }

    func goBack() {
        guard canGoBack, let index else { return }
        self.index = index - 1
    }

    func goForward() {
        guard canGoForward, let index else { return }
        self.index = index + 1
    }
}
