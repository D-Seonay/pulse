import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Testing

/// La section « Apple Watch » des Paramètres.
extension SettingsModelTests {
    /// Un lien de montre en mémoire ; `change` simule un jumelage ou une installation qui change pendant que l'écran est ouvert.
    final class StubWatchLink: WatchSettingsLink, @unchecked Sendable {
        private let lock = NSLock()
        private var state: WatchInstallState
        private var opens: Bool
        private var continuation: AsyncStream<Void>.Continuation?

        init(_ state: WatchInstallState, opens: Bool = true) {
            self.state = state
            self.opens = opens
        }

        var installState: WatchInstallState { lock.withLock { state } }
        var opensWatchAppOnStart: Bool { lock.withLock { opens } }

        func setOpensWatchAppOnStart(_ on: Bool) {
            lock.withLock { opens = on }
        }

        func changes() -> AsyncStream<Void> {
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            lock.withLock { self.continuation = continuation }
            return stream
        }

        var isObserved: Bool { lock.withLock { continuation != nil } }

        func change(to newState: WatchInstallState) {
            lock.withLock { state = newState }
            _ = lock.withLock { continuation }?.yield()
        }
    }

    private func loadedModel(_ link: StubWatchLink?) async throws -> SettingsModel {
        _ = try await storeProfile()
        var environment = environment()
        environment.watch = link
        let model = SettingsModel(environment: environment) { _ in }
        await model.load()
        return model
    }

    @Test func watchSectionHiddenWithoutPairedWatch() async throws {
        let unpaired = try await loadedModel(StubWatchLink(.notPaired))
        #expect(!unpaired.offersWatch && unpaired.watchInstallText == nil)
        let withoutLink = try await loadedModel(nil)
        #expect(!withoutLink.offersWatch)
        let paired = try await loadedModel(StubWatchLink(.notInstalled))
        #expect(paired.offersWatch)
    }

    @Test func toggleWritesThePreference() async throws {
        let link = StubWatchLink(.installed, opens: true)
        let model = try await loadedModel(link)
        #expect(model.opensWatchAppOnStart)
        model.setOpensWatchAppOnStart(false)
        #expect(!model.opensWatchAppOnStart && !link.opensWatchAppOnStart)
        model.setOpensWatchAppOnStart(true)
        #expect(model.opensWatchAppOnStart && link.opensWatchAppOnStart)
        // Une préférence déjà coupée se lit au chargement.
        let off = try await loadedModel(StubWatchLink(.installed, opens: false))
        #expect(!off.opensWatchAppOnStart)
    }

    @Test func installStateText() async throws {
        let link = StubWatchLink(.notInstalled)
        let model = try await loadedModel(link)
        #expect(model.watchInstallText == "Installe Pulse depuis l'app Watch")
        let installed = try await loadedModel(StubWatchLink(.installed))
        #expect(installed.watchInstallText == "Pulse est installé sur ta montre")
    }

    /// Attend que `condition` soit vraie, au plus 5 s : un flux qui ne livre rien fait échouer le test au lieu de le suspendre.
    private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(5)) }
        return condition()
    }

    @Test func installStateFollowsLinkChanges() async throws {
        let link = StubWatchLink(.notInstalled)
        let model = try await loadedModel(link)
        let observing = Task { await model.observeWatchLink() }
        defer { observing.cancel() }
        #expect(await eventually { link.isObserved })
        link.change(to: .installed)
        #expect(await eventually { model.watchInstall == .installed })
        link.change(to: .notPaired)
        #expect(await eventually { !model.offersWatch })
    }
}
