import Foundation

/// Decides whether a return to the foreground reloads everything (Today, session, Planning, supplements, reminders, stats,
/// Profile): on the first return, when the civil day changed, when a SwiftData write, an iCloud import or a time zone change
/// was noted, or when the last reload is older than `maxAge`. Two close returns (notification center, widget) reload once.
public struct ActivationReloadGate: Sendable {
    public static let defaultMaxAge: TimeInterval = 10 * 60

    public let maxAge: TimeInterval
    /// The start of the last completed reload.
    public private(set) var lastReload: Date?
    /// A SwiftData save noted since the last reload.
    public private(set) var hasPendingSave = false
    /// An iCloud import or a time zone change noted since the start of the last reload.
    public private(set) var hasPendingExternalChange = false
    public private(set) var isReloading = false

    public init(maxAge: TimeInterval = defaultMaxAge) {
        self.maxAge = maxAge
    }

    /// A SwiftData save: the next return reloads everything, unless it comes from the reload in progress.
    public mutating func noteSave() {
        hasPendingSave = true
    }

    /// An iCloud import (another device wrote) or a time zone change: the next return reloads everything, even if it arrives
    /// during a reload, which may have read before it.
    public mutating func noteExternalChange() {
        hasPendingExternalChange = true
    }

    /// True if the return at `now` must reload; the reload then starts, and a second return while it runs is ignored. A last
    /// reload « dans le futur » (clock set back) counts as too old.
    public mutating func beginReload(at now: Date, calendar: Calendar) -> Bool {
        guard !isReloading else { return false }
        let due: Bool
        if let lastReload {
            let age = now.timeIntervalSince(lastReload)
            due = hasPendingSave || hasPendingExternalChange || age >= maxAge || age < 0
                || !calendar.isDate(now, inSameDayAs: lastReload)
        } else {
            due = true
        }
        if due {
            isReloading = true
            // The reload reads what has arrived so far; what arrives while it runs will remain to be read.
            hasPendingExternalChange = false
        }
        return due
    }

    /// The reload requested by a screen that just wrote (a deleted session, a check-in): it always goes ahead, without waiting
    /// for a deadline. False when a reload is already running: that one holds the gate, and the caller reloads without it.
    /// Once finished by `endReload`, it counts as a foreground reload: the save that caused it does not make the next return
    /// reload everything a second time.
    public mutating func beginRequestedReload() -> Bool {
        guard !isReloading else { return false }
        isReloading = true
        hasPendingExternalChange = false
        return true
    }

    /// The reload started at `start` is finished. The saves noted while it ran are its own (the day's score it just saved): they
    /// are forgotten. An iCloud import or a time zone change that arrived meanwhile stays noted: the next return reloads.
    public mutating func endReload(at start: Date) {
        lastReload = start
        hasPendingSave = false
        isReloading = false
    }
}
