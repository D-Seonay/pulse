import Foundation
import LocalAuthentication
import PlanningFeature
import ProfileFeature
@testable import Pulse
import PulseServices
import RunFeature
import Testing
import TrainFeature

@MainActor
@Suite struct PhotoWiringTests {
    /// Only a missing passcode makes the section open without a lock: blocked or unconfigured biometrics fall back to the passcode.
    @Test func onlyAMissingPasscodeMakesTheLockUnavailable() {
        let notSet = NSError(domain: LAErrorDomain, code: LAError.Code.passcodeNotSet.rawValue)
        #expect(LocalAuthenticationOwnerAuthenticator.isPasscodeNotSet(notSet))
        for code: LAError.Code in [.biometryLockout, .biometryNotEnrolled, .biometryNotAvailable, .notInteractive] {
            #expect(!LocalAuthenticationOwnerAuthenticator.isPasscodeNotSet(NSError(domain: LAErrorDomain, code: code.rawValue)))
        }
        #expect(!LocalAuthenticationOwnerAuthenticator.isPasscodeNotSet(nil))
        let otherDomain = NSError(domain: NSCocoaErrorDomain, code: LAError.Code.passcodeNotSet.rawValue)
        #expect(!LocalAuthenticationOwnerAuthenticator.isPasscodeNotSet(otherDomain))
    }

    /// The real app and the app target's tests keep the real Face ID; only the UI test modes have the fake,
    /// and the `-PulseOwnerAuthentication` argument alone is not enough.
    @Test func onlyTheUITestModesReplaceFaceID() {
        typealias Photos = AppDependencies.PhotoDependencies
        #expect(AppDependencies.testing().photos.ownerAuthentication is LocalAuthenticationOwnerAuthenticator)
        #expect(Photos.ownerAuthentication(for: LaunchOptions()) is LocalAuthenticationOwnerAuthenticator)
        let argumentOnly = LaunchOptions.parse(["Pulse", "-PulseOwnerAuthentication", "succeeds"])
        #expect(Photos.ownerAuthentication(for: argumentOnly) is LocalAuthenticationOwnerAuthenticator)
        #if DEBUG
        #expect(Photos.ownerAuthentication(for: LaunchOptions(storeInMemory: true)) is UITestOwnerAuthenticator)
        #expect(Photos.ownerAuthentication(for: LaunchOptions(storeOnDisk: true)) is UITestOwnerAuthenticator)
        #endif
    }

    #if DEBUG
    /// The UI tests' fake answers according to `-PulseOwnerAuthentication`, without a system prompt.
    @Test func uiTestDoubleFollowsItsScenario() async {
        let succeeds = UITestOwnerAuthenticator(scenario: .succeeds)
        #expect(await succeeds.isAvailable())
        #expect(await succeeds.authenticate(reason: "test"))
        let fails = UITestOwnerAuthenticator(scenario: .fails)
        #expect(await fails.isAvailable())
        #expect(await !fails.authenticate(reason: "test"))
        let noPasscode = UITestOwnerAuthenticator(scenario: .noPasscode)
        #expect(await !noPasscode.isAvailable())
    }
    #endif

    /// Session photos go to the session, the run and Planning; body photos arrive with their lock.
    @Test func environmentsReceiveThePhotoServices() {
        let dependencies = AppDependencies.testing()
        #expect(dependencies.trainEnvironment().sessionPhotos != nil)
        #expect(dependencies.runEnvironment { false }.sessionPhotos != nil)
        #expect(dependencies.planningEnvironment().train.sessionPhotos != nil)
        #expect(dependencies.profileEnvironment().offersBodyPhotos)
    }
}
