import Foundation

// MARK: - Apple Watch

extension SettingsModel {
    /// La section n'existe qu'avec une montre jumelée.
    var offersWatch: Bool {
        watchInstall != .notPaired
    }

    /// L'état de l'installation, sous l'interrupteur ; `nil` sans montre jumelée.
    var watchInstallText: String? {
        switch watchInstall {
        case .notPaired: nil
        case .notInstalled: String(localized: "Installe Pulse depuis l'app Watch", bundle: .module)
        case .installed: String(localized: "Pulse est installé sur ta montre", bundle: .module)
        }
    }

    /// Relit l'état de la montre et la préférence.
    func refreshWatch() {
        guard let link = environment.watch else {
            watchInstall = .notPaired
            return
        }
        watchInstall = link.installState
        opensWatchAppOnStart = link.opensWatchAppOnStart
    }

    /// Suit les changements de jumelage et d'installation tant que l'écran est ouvert (la tâche de l'écran la termine).
    func observeWatchLink() async {
        guard let link = environment.watch else { return }
        for await _ in link.changes() {
            refreshWatch()
        }
    }

    /// « Ouvrir Pulse sur la montre au début d'une séance » : l'écran suit tout de suite, la préférence est écrite.
    func setOpensWatchAppOnStart(_ on: Bool) {
        environment.watch?.setOpensWatchAppOnStart(on)
        opensWatchAppOnStart = on
    }
}
