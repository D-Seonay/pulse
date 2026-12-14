import Foundation
import PulseServices

// MARK: - Cycle (#243)

extension SettingsModel {
    /// Allume ou coupe « Tenir compte de mon cycle ». L'allumer demande la lecture du flux menstruel à Apple Santé (la feuille
    /// d'iOS, la première fois) ; une demande qui échoue (Apple Santé indisponible) laisse le réglage coupé et le dit. Une lecture
    /// refusée ne se voit pas : la ligne dit alors qu'aucune règle n'est lue. Dans les deux sens, le jour se relit : le score
    /// d'avant midi suit le réglage.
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

    /// Relit les règles au retour dans les Paramètres (l'accès a pu changer dans Santé).
    func refreshCycleReading() async {
        guard let cycle = environment.cycle else { return }
        considersCycle = cycle.isEnabled
        cycleReading = await cycle.reading(at: environment.now())
    }
}
