import Foundation

/// A shared run: several close requests start only one. An Apple Health delivery calls back once per observed type (HRV,
/// resting heart rate, sleep), almost at the same moment: without sharing, three full day runs followed each other (#214).
/// A request joins the run that has not started yet; if it has already started, it may have read before the news the
/// request announces, so the request waits for the next one, shared by all requests that arrived meanwhile. Each caller
/// returns when a run started after its request is finished.
public actor SharedPass {
    private let delay: Duration
    private let shouldRun: @Sendable () async -> Bool
    private let operation: @Sendable () async -> Void
    /// The run waiting for its turn: not started yet, it is shared.
    private var waiting: Task<Void, Never>?
    /// The last run started; the next one waits for its end.
    private var running: Task<Void, Never>?

    /// `delay`: the time left for close requests to join the run before it starts. `shouldRun` is read when the run starts, not
    /// at the request: a run left waiting behind another does not run if its reason has gone meanwhile (the app came back to
    /// the foreground). Its callers still return.
    public init(delay: Duration = .milliseconds(300), shouldRun: @escaping @Sendable () async -> Bool = { true },
                operation: @escaping @Sendable () async -> Void) {
        self.delay = delay
        self.shouldRun = shouldRun
        self.operation = operation
    }

    /// Requests a run and waits for its end.
    public func run() async {
        await pending().value
    }

    private func pending() -> Task<Void, Never> {
        if let waiting { return waiting }
        let previous = running
        let task = Task { [delay, shouldRun, operation] in
            await previous?.value
            // An interrupted wait does not hold back the run.
            try? await Task.sleep(for: delay)
            self.begin()
            guard await shouldRun() else { return }
            await operation()
        }
        waiting = task
        return task
    }

    /// The run starts: later requests will wait for another one.
    private func begin() {
        running = waiting
        waiting = nil
    }
}
