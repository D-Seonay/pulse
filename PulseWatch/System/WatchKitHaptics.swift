import PulseWatchLink
import WatchKit

/// Les vibrations de la montre : la fin du repos, forte et distincte pour se sentir poignet baissé (spec V2c §5.4), et la série
/// validée. `WKInterfaceDevice` s'appelle sur le fil principal.
struct WatchKitHaptics: WatchHaptics {
    func restEnded() async {
        await play(.notification)
    }

    func validated() async {
        await play(.success)
    }

    private func play(_ haptic: WKHapticType) async {
        await MainActor.run { WKInterfaceDevice.current().play(haptic) }
    }
}
