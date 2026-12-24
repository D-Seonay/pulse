import Foundation
import SwiftUI
import TipKit

/// The tips for hidden gestures (issue #100): TipKit shows them once, at the right moment. Each feature declares its tips
/// and their rules; the app configures TipKit once at launch and puts all tips back in play from Settings.
@MainActor
public enum PulseTips {
    /// True once TipKit is configured by the app. Before that, and in package tests, donations and invalidations do not
    /// touch TipKit.
    public private(set) static var isConfigured = false

    /// Once, at app launch. At most one new tip per day, across the whole app: none stacks on another. `hidesAll` turns them
    /// all off, so UI tests do not run into an unexpected tip. If « Revoir les astuces » was tapped before the previous launch,
    /// the TipKit store restarts from zero before the configuration.
    public static func configure(hidesAll: Bool, defaults: UserDefaults = .standard) {
        if TipsResetFlag(defaults: defaults).consume() {
            // A missing or unreadable store does not stop the rest: tips restart from whatever remains of it.
            try? Tips.resetDatastore()
        }
        if hidesAll { Tips.hideAllTipsForTesting() }
        do {
            try Tips.configure([.displayFrequency(.daily)])
            isConfigured = true
        } catch {
            // Already configured, or unreadable store: the app works without tips.
        }
    }

    /// « Revoir les astuces »: each dismissed or already seen tip becomes eligible again right away, without relaunching the
    /// app. It comes back when its rules are met again. `resetEligibility()` does not say whether it resets the
    /// `MaxDisplayCount` counter: at the next launch, the store also restarts from zero (`TipsResetFlag`).
    public static func review(_ tips: [any Tip], defaults: UserDefaults = .standard) async {
        TipsResetFlag(defaults: defaults).request()
        for tip in tips {
            await tip.resetEligibility()
        }
    }

    /// The gesture the tip explains was just done: it is no longer shown, and closes if it is on screen.
    public static func actionPerformed(_ tip: some Tip) {
        guard isConfigured else { return }
        tip.invalidate(reason: .actionPerformed)
    }

    /// An event in a tip's rules, counted by TipKit.
    public static func donate(_ event: Tips.Event<Tips.EmptyDonation>) {
        guard isConfigured else { return }
        Task { await event.donate() }
    }
}

/// The TipKit store reset requested by « Revoir les astuces », done at the next launch, before `Tips.configure`. A flag in
/// `UserDefaults`, cleared as soon as it is read.
struct TipsResetFlag {
    static let key = "pulse.tips.resetPending"
    let defaults: UserDefaults

    /// True when a reset is waiting for the next launch.
    var isPending: Bool {
        defaults.bool(forKey: Self.key)
    }

    /// « Revoir les astuces » was just tapped.
    func request() {
        defaults.set(true, forKey: Self.key)
    }

    /// At launch: true if the store must be reset, only once.
    func consume() -> Bool {
        guard isPending else { return false }
        defaults.removeObject(forKey: Self.key)
        return true
    }
}

/// The place of a tip on a screen: at most one per opening. The first tip shown keeps it until the screen closes, even
/// once dismissed: another waits for the next opening.
public struct TipSlot: Equatable, Sendable {
    private var shownID: String?

    public init() {}

    /// True when tip `id` may be shown: the place is free, or it is already its own.
    public func allows(_ id: String) -> Bool {
        shownID == nil || shownID == id
    }

    /// Tip `id` was just shown: the place is its own for this opening.
    public mutating func claim(_ id: String) {
        if shownID == nil { shownID = id }
    }
}

/// The tips of a screen and their place: the first eligible one in the group, only one per opening (`TipSlot`). With
/// `.ordered`, a tip waits until the ones before it are seen; with `.firstAvailable`, the first eligible one goes. The
/// screen that holds it can read the tip shown (to animate the space it takes) and reopen the place (`reset()`).
@MainActor
@Observable
public final class PulseTipPlace {
    @ObservationIgnored private let priority: TipGroup.Priority
    @ObservationIgnored private let makeTips: () -> [any Tip]
    private var group: TipGroup
    private var slot = TipSlot()

    public init(_ priority: TipGroup.Priority = .ordered, @Tips.GroupBuilder tips: @escaping () -> [any Tip]) {
        self.priority = priority
        makeTips = tips
        group = TipGroup(priority, tips)
    }

    /// The tip to show now, or `nil`.
    public var tip: (any Tip)? {
        guard let tip = group.currentTip, slot.allows(tip.id) else { return nil }
        return tip
    }

    /// The identifier of the tip shown: the value to follow to animate its arrival.
    public var tipID: String? {
        tip?.id
    }

    /// A new opening of the screen (a tab that becomes visible again, tips put back in play): the place is free and the group
    /// reads its tips again.
    public func reset() {
        slot = TipSlot()
        group = TipGroup(priority, makeTips)
    }

    func claim(_ id: String) {
        slot.claim(id)
    }
}

/// The tip of a screen, placed in the flow of the page (`PulseTipPlace`). With no tip to show, it takes no space.
public struct PulseTipView: View {
    @State private var place: PulseTipPlace

    /// A place owned by the view, for the lifetime of the screen.
    public init(_ priority: TipGroup.Priority = .ordered, @Tips.GroupBuilder tips: @escaping () -> [any Tip]) {
        _place = State(initialValue: PulseTipPlace(priority, tips: tips))
    }

    /// The place the screen holds, which reads the tip shown or reopens the place.
    public init(place: PulseTipPlace) {
        _place = State(initialValue: place)
    }

    public var body: some View {
        if let tip = place.tip {
            TipView(tip)
                .tipBackground(PulsePalette.surface)
                .tint(PulsePalette.text)
                .onAppear { place.claim(tip.id) }
        }
    }
}
