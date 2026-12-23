import PulseDomain

/// The full erase run through the refresher's queue: it waits for the current pass to end, so that no
/// score or widget snapshot is rewritten after the erase.
public struct SerializedDataEraser: DataEraser {
    private let refresher: DayRefresher
    private let inner: any DataEraser

    public init(refresher: DayRefresher, inner: any DataEraser) {
        self.refresher = refresher
        self.inner = inner
    }

    public func eraseEverything(options: EraseOptions) async throws {
        try await refresher.eraseEverything(using: inner, options: options)
    }
}
