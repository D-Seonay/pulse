import Foundation
import PulseServices

extension TodayModel {
    /// « Connecter Apple Santé » on the check-in banner: the onboarding access request, then the refresh on
    /// return to the foreground, so a measured score replaces the check-in without relaunching the app. HealthKit does not say
    /// whether the read is granted: without data read, the check-in stays, with the « Pas de données de nuit » banner. A request that
    /// fails (Apple Health unavailable) says so on the banner and keeps the offer.
    public func connectHealth() async {
        guard let access = environment.healthAccess, !isConnectingHealth else { return }
        isConnectingHealth = true
        defer { isConnectingHealth = false }
        // A second failure repeats the same message: clearing it first makes VoiceOver announce it again.
        healthAccessError = nil
        do {
            try await access.request()
        } catch {
            healthAccessError = String(localized: "Pulse n'a pas pu accéder à Apple Santé.", bundle: .module)
            return
        }
        healthAccessRequested = true
        await refreshAfterCurrentRead()
    }
}
