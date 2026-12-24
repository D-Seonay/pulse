import Foundation
import PulseDomain

/// An Apple Health source whose answers are written in advance, signal by signal, and that keeps the anchors sent to it.
actor ScriptedHealthSource: HealthSampleSource {
    struct NothingQueued: Error {}

    private var queued: [NightSignal: [Result<HealthSampleChanges, any Error>]] = [:]
    private var anchors: [NightSignal: [Data?]] = [:]

    func enqueue(_ result: Result<HealthSampleChanges, any Error>, for signal: NightSignal) {
        queued[signal, default: []].append(result)
    }

    /// The anchors received by `changes`, in call order (`nil`: read without an anchor).
    func receivedAnchors(for signal: NightSignal) -> [Data?] {
        anchors[signal] ?? []
    }

    func requestAuthorization() async throws {}

    func profileHints() async throws -> HealthProfileHints {
        HealthProfileHints()
    }

    func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        anchors[signal, default: []].append(anchor)
        guard var queue = queued[signal], !queue.isEmpty else { throw NothingQueued() }
        let next = queue.removeFirst()
        queued[signal] = queue
        return try next.get()
    }
}
