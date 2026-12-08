import Foundation

extension TodayModel {
    /// Une lecture déjà en cours fait revenir `refresh()` tout de suite, sur des données d'avant la demande : on l'attend,
    /// quelques secondes au plus, puis on relit.
    func refreshAfterCurrentRead() async {
        var waits = 0
        while isLoading, waits < 50 {
            try? await Task.sleep(for: .milliseconds(100))
            waits += 1
        }
        await refresh()
    }
}
