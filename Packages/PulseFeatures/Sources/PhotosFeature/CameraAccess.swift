import AVFoundation
#if canImport(UIKit)
import UIKit
#endif

/// The camera as seen from the Photos section: present and authorized, denied (Settings is offered) or absent (simulator, Mac).
enum CameraAccess {
    enum State: Equatable {
        case available
        case denied
        case unavailable
    }

    /// The state from the camera's presence and the authorization. « Pas encore demandé » counts as available: the system asks the
    /// question on the first capture. Without a camera, the authorization changes nothing.
    static func state(isCameraAvailable: Bool, authorization: AVAuthorizationStatus) -> State {
        guard isCameraAvailable else { return .unavailable }
        switch authorization {
        case .denied, .restricted: return .denied
        default: return .available
        }
    }

    /// The state now. On Mac (the tests), the camera does not exist in the interface.
    @MainActor
    static func current() -> State {
        state(isCameraAvailable: isCameraAvailable, authorization: AVCaptureDevice.authorizationStatus(for: .video))
    }

    @MainActor
    private static var isCameraAvailable: Bool {
        #if canImport(UIKit)
        UIImagePickerController.isSourceTypeAvailable(.camera)
        #else
        false
        #endif
    }
}
