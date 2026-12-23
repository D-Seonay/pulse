import SwiftUI
#if canImport(UIKit)
import UIKit
import UniformTypeIdentifiers

/// The system camera (`UIImagePickerController`). Returns the taken image, or `nil` on cancel: the JPEG encoding of
/// the original (12 Mpx) happens later, off the main actor. The photo is not saved to Photos: Pulse only keeps
/// a reduced copy.
struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onFinish: (UIImage?) -> Void

        init(onFinish: @escaping (UIImage?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}

/// The encoding of a taken photo, off the main actor.
enum CameraEncoding {
    /// The JPEG of the image; it keeps the orientation, which the service corrects on read.
    @concurrent
    static func jpeg(_ image: UIImage) async -> Data? {
        image.jpegData(compressionQuality: 0.9)
    }
}
#endif

extension View {
    /// Presents the camera full screen. `onCapture` receives a loader that encodes the taken photo off the main
    /// actor (for `SessionPhotosModel.add(loading:)`). `onAppear` and `onDisappear` track the camera on screen: the
    /// Body photos section counts it among its screens, otherwise the full screen, which makes the list underneath disappear, would
    /// relock it. On Mac (the tests), the camera does not exist: nothing is shown.
    @ViewBuilder
    func cameraCover(isPresented: Binding<Bool>, onAppear: @escaping () -> Void = {}, onDisappear: @escaping () -> Void = {},
                     onCapture: @escaping (@escaping @Sendable () async -> Data?) -> Void) -> some View {
        #if canImport(UIKit)
        fullScreenCover(isPresented: isPresented) {
            CameraPicker { image in
                isPresented.wrappedValue = false
                if let image { onCapture { await CameraEncoding.jpeg(image) } }
            }
            .ignoresSafeArea()
            .onAppear(perform: onAppear)
            .onDisappear(perform: onDisappear)
        }
        #else
        self
        #endif
    }
}
