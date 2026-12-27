import Foundation
import PulseServices

/// Fake mixed-day Live Activity: keeps the received states (start then updates), in order, and counts the ends.
public actor StubMixedActivityController: MixedActivityControlling {
    public private(set) var states: [MixedActivityState] = []
    public private(set) var startCount = 0
    public private(set) var endCount = 0
    public private(set) var endAllCount = 0
    public private(set) var endInterruptedCount = 0

    public init() {}

    public func start(_ state: MixedActivityState) async {
        startCount += 1
        states.append(state)
    }

    public func update(_ state: MixedActivityState) async {
        states.append(state)
    }

    public func end() async {
        endCount += 1
    }

    public func endAll() async {
        endAllCount += 1
    }

    public func endInterrupted() async {
        endInterruptedCount += 1
    }
}
