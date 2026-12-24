import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Testing

extension SettingsModelTests {
    /// The height chosen in feet and inches (issue #195) arrives in centimeters; out of bounds, the message speaks in feet.
    @Test func heightPickedInFeetAndInchesIsValidatedAndSaved() async throws {
        _ = try await storeProfile()
        let model = SettingsModel(environment: environment()) { _ in }
        await model.load()

        await model.commitImperialHeight(ImperialHeight(feet: 5, inches: 11).centimeters)
        #expect(model.profile?.heightCm.map { abs($0 - 180.34) < 0.000_1 } == true)
        #expect(model.errorMessage == nil)

        await model.commitImperialHeight(ImperialHeight(feet: 3, inches: 0).centimeters)
        #expect(model.errorMessage == "Entre une taille entre 3 pieds 4 pouces et 8 pieds 2 pouces.")
        #expect(model.profile?.heightCm.map { abs($0 - 180.34) < 0.000_1 } == true)

        await model.commitImperialHeight(nil)
        #expect(model.profile?.heightCm == nil, "« — » clears the height")
    }
}
