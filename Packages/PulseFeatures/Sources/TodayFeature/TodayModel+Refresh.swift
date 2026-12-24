import Foundation

extension TodayModel {
    /// A read already in progress makes `refresh()` return right away, on data from before the request: we wait for it,
    /// a few seconds at most, then read again.
    func refreshAfterCurrentRead() async {
        var waits = 0
        while isLoading, waits < 50 {
            try? await Task.sleep(for: .milliseconds(100))
            waits += 1
        }
        await refresh()
    }
}
