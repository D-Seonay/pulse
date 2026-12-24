import Foundation

/// What a screen calls after changing data that other tabs display (a deleted or corrected session, a Hevy import, a
/// check-in): the app root hooks the tab reload to it (#207).
public typealias DataChangeHandler = @MainActor @Sendable () -> Void

/// One reload at a time. A request arriving during a reload is held: a single reload follows it, whatever the number of
/// requests, so the last write is always read without reading twice.
@MainActor
public final class CoalescedReload {
    private let reload: @MainActor () async -> Void
    public private(set) var isRunning = false
    /// A request that arrived during the reload in progress.
    private var isRequested = false
    /// The reload in progress or the last one finished; tests wait for it.
    public private(set) var task: Task<Void, Never>?

    public init(_ reload: @escaping @MainActor () async -> Void) {
        self.reload = reload
    }

    /// Starts the reload, or holds it if a reload is already running.
    public func request() {
        guard !isRunning else {
            isRequested = true
            return
        }
        isRunning = true
        task = Task { [weak self] in
            repeat {
                self?.isRequested = false
                await self?.reload()
            } while self?.isRequested == true
            self?.isRunning = false
        }
    }
}
