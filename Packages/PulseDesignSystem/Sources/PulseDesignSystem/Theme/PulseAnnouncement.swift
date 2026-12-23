import SwiftUI

/// VoiceOver announcements: what changes on screen without the focus moving (an error, the end of a rest, a record).
public enum PulseAnnouncement {
    /// The priority of an announcement. `low` waits for the current speech to finish and cuts nothing (the value of a key
    /// behind « Repos terminé »); `normal` is the default; `high` cuts the current speech (an error).
    public enum Priority: Sendable {
        case low
        case normal
        case high
    }

    /// Announces `text`. An error cuts the current speech (high priority), the rest waits its turn.
    public static func post(_ text: String, isError: Bool = false) {
        post(text, priority: isError ? .high : .normal)
    }

    /// Announces `text` with the given priority.
    public static func post(_ text: String, priority: Priority) {
        AccessibilityNotification.Announcement(message(text, priority: priority)).post()
    }

    /// The text of the announcement, marked with its priority.
    static func message(_ text: String, priority: Priority) -> AttributedString {
        var message = AttributedString(text)
        message.accessibilitySpeechAnnouncementPriority = switch priority {
        case .low: .low
        case .normal: .default
        case .high: .high
        }
        return message
    }

    /// Announces an error: high priority, the current speech is cut.
    public static func postError(_ text: String) {
        post(text, isError: true)
    }

    /// True when the value changes to a non-empty text, different from the previous one.
    static func shouldAnnounce(from previous: String?, to current: String?) -> Bool {
        guard let current, !current.isEmpty else { return false }
        return current != previous
    }

    /// True when `message` is a non-empty text and `id` has not been announced yet.
    static func shouldAnnounce(_ message: String?, id: AnyHashable, announced: Set<AnyHashable>) -> Bool {
        guard let message, !message.isEmpty else { return false }
        return !announced.contains(id)
    }
}

private struct AnnounceModifier: ViewModifier {
    let message: String?
    let isError: Bool

    func body(content: Content) -> some View {
        content.onChange(of: message) { previous, current in
            guard let current, PulseAnnouncement.shouldAnnounce(from: previous, to: current) else { return }
            PulseAnnouncement.post(current, isError: isError)
        }
    }
}

private struct AnnounceOnceModifier: ViewModifier {
    private struct Trigger: Equatable {
        let message: String?
        let id: AnyHashable
    }

    let message: String?
    let id: AnyHashable
    let isError: Bool
    let announcesOnAppear: Bool
    @State private var announced: Set<AnyHashable> = []

    func body(content: Content) -> some View {
        content.onChange(of: Trigger(message: message, id: id), initial: announcesOnAppear) { _, trigger in
            guard let text = trigger.message,
                  PulseAnnouncement.shouldAnnounce(text, id: trigger.id, announced: announced) else { return }
            announced.insert(trigger.id)
            PulseAnnouncement.post(text, isError: isError)
        }
    }
}

public extension View {
    /// Announces `message` when it changes to a non-empty text, different from the previous one. To use for an error or a
    /// result that appears under the focus (`isError` cuts the current speech).
    func pulseAnnounce(_ message: String?, isError: Bool = false) -> some View {
        modifier(AnnounceModifier(message: message, isError: isError))
    }

    /// Announces an error message as soon as it appears or changes, with high priority.
    func pulseAnnounceError(_ message: String?) -> some View {
        pulseAnnounce(message, isError: true)
    }

    /// Announces `message` only once per `id` (the end of a rest, a record): the same value seen again is not repeated.
    /// `announcesOnAppear` also announces a message already there when the view appears (a recap loaded before it is shown).
    func pulseAnnounceOnce(_ message: String?, id: some Hashable, isError: Bool = false,
                           announcesOnAppear: Bool = false) -> some View {
        modifier(AnnounceOnceModifier(message: message, id: AnyHashable(id), isError: isError,
                                      announcesOnAppear: announcesOnAppear))
    }
}
