/// A queue of asynchronous operations: each starts after the previous one ends, successfully or not, in call order.
/// Concurrent calls to a shared service (onboarding, Today, background delivery) no longer interleave between a read and the
/// write that depends on it.
public actor SerialTaskQueue {
    /// The end of the last operation given to the queue; the next one waits for it.
    private var tail: Task<Void, Never>?

    public init() {}

    public func run<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = tail
        let task = Task<T, any Error> {
            await previous?.value
            return try await operation()
        }
        tail = Task { _ = try? await task.value }
        return try await task.value
    }
}
