import Foundation
@testable import ProfileFeature
import PulseDomain
import Testing

/// Quick taps in Settings: writes land one by one and the screen never shows an older state (issue #234).
extension SettingsModelTests {
    @Test func quickPlateTapsBothLand() async throws {
        _ = try await storeProfile()
        let model = SettingsModel(environment: environment()) { _ in }
        await model.load()

        let first = Task { await model.update { $0.setPlate(25, available: false) } }
        let second = Task { await model.update { $0.setPlate(0.5, available: true) } }
        await first.value
        await second.value

        #expect(try await profiles.load()?.availablePlatesKg == [20, 15, 10, 5, 2.5, 1.25, 0.5])
        #expect(model.profile?.availablePlatesKg == [20, 15, 10, 5, 2.5, 1.25, 0.5])
    }

    /// Between two quick taps, the first write lands while the second is still queued: the screen keeps showing both taps
    /// instead of flashing back to the first one alone (issue #234).
    @Test func aLandedWriteKeepsTheQueuedTapOnScreen() async throws {
        _ = try await storeProfile()
        let shown = ShownPlates()
        let model = SettingsModel(environment: environment(sleepPlan: { await shown.record(); return nil })) { _ in }
        shown.model = model
        await model.load()
        shown.snapshots.removeAll()

        let first = Task { await model.update { $0.setPlate(25, available: false) } }
        let second = Task { await model.update { $0.setPlate(0.5, available: true) } }
        await first.value
        await second.value

        #expect(shown.snapshots.count == 2)
        #expect(shown.snapshots.allSatisfy { $0 == [20, 15, 10, 5, 2.5, 1.25, 0.5] })
    }
}

/// Records the plates the settings screen shows each time a write lands (`sleepPlan` is read right after every saved write).
@MainActor
final class ShownPlates {
    weak var model: SettingsModel?
    var snapshots: [[Double]] = []

    nonisolated func record() async {
        await MainActor.run { snapshots.append(model?.profile?.availablePlatesKg ?? []) }
    }
}
