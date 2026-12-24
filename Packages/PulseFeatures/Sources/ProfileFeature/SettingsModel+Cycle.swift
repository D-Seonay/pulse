import Foundation
import PulseServices

// MARK: - Cycle (#243)

extension SettingsModel {
    /// Turns « Tenir compte de mon cycle » on or off. Turning it on asks to read menstrual flow from Apple Health (the iOS sheet,
    /// the first time); a request that fails (Apple Health unavailable) leaves the setting off and says so. A denied read is not
    /// visible: the row then says that no period is read. In both directions the day is read again: the score from before noon
    /// follows the setting.
    func setConsidersCycle(_ on: Bool) async {
        guard let cycle = environment.cycle, !isChangingCycle, considersCycle != on else { return }
        isChangingCycle = true
        defer { isChangingCycle = false }
        considersCycle = on
        if on {
            do {
                try await cycle.enable()
            } catch {
                considersCycle = false
                fail(String(localized: "Pulse n'a pas pu accéder à Apple Santé.", bundle: .module))
                return
            }
        } else {
            cycle.disable()
        }
        cycleReading = await cycle.reading(at: environment.now())
        await refreshHealth()
    }

    /// Reads the periods again on return to Settings (access may have changed in Health).
    func refreshCycleReading() async {
        guard let cycle = environment.cycle else { return }
        considersCycle = cycle.isEnabled
        cycleReading = await cycle.reading(at: environment.now())
    }
}
