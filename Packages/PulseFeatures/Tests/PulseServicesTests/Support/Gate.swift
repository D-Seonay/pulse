/// A gate: `pass()` suspends the caller until `open()`, and the test can wait for a caller to arrive at it.
/// Copy of the one in `TodayFeatureTests`: test targets do not share files.
actor Gate {
    private var isOpen = false
    private var arrivals = 0
    private var held: [CheckedContinuation<Void, Never>] = []
    private var watchers: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        arrivals += 1
        let toWake = watchers
        watchers = []
        toWake.forEach { $0.resume() }
        guard !isOpen else { return }
        await withCheckedContinuation { held.append($0) }
    }

    func waitForArrival(_ count: Int = 1) async {
        while arrivals < count {
            await withCheckedContinuation { watchers.append($0) }
        }
    }

    func open() {
        isOpen = true
        let toWake = held
        held = []
        toWake.forEach { $0.resume() }
    }
}
