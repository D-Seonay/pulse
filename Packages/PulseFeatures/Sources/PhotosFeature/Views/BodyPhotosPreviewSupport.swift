#if DEBUG
import Foundation
import PulseDomain
import PulseServices
import SwiftUI

/// The iPhone passcode of the previews: `available` (a passcode exists) and `succeeds` (Face ID succeeds) are fixed.
struct PreviewOwnerAuthentication: DeviceOwnerAuthenticating {
    var available = true
    var succeeds = true

    func isAvailable() async -> Bool {
        available
    }

    func authenticate(reason: String) async -> Bool {
        succeeds
    }
}

/// Body photos for the previews: three shot days (three poses 110 days ago, front and back 55 days ago, three
/// poses 27 days ago) as plain images, and a weigh-in every three days that slowly goes down.
@MainActor
enum BodyPhotosPreviewSupport {
    static func service() async -> BodyPhotoService {
        let calendar = Calendar.current
        let measurements = InMemoryBodyMeasurementRepository()
        let service = BodyPhotoService(store: InMemoryBodyPhotoStore(), measurements: measurements, calendar: calendar,
                                       now: { Date() })
        let today = Date()
        let shots: [(offset: Int, poses: [BodyPose])] = [(-110, BodyPose.allCases), (-55, [.front, .back]), (-27, BodyPose.allCases)]
        for (dayIndex, shot) in shots.enumerated() {
            let day = calendar.date(byAdding: .day, value: shot.offset, to: today) ?? today
            for (poseIndex, pose) in shot.poses.enumerated() {
                let hue = Double(dayIndex * 3 + poseIndex) / 9
                if let processed = try? await service.process(PhotosPreviewSupport.jpeg(hue: hue, width: 90, height: 120)) {
                    _ = try? await service.save(processed, pose: pose, takenAt: day)
                }
            }
        }
        for back in stride(from: 115, through: 0, by: -3) {
            let date = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            try? await measurements.save(BodyMeasurement(date: date, weightKg: 77 + Double(back) / 50, source: .manual,
                                                         createdAt: date, updatedAt: date))
        }
        return service
    }

    /// A model on the filled service; without a lock by default, to see the list right away.
    static func model(lockEnabled: Bool = false,
                      authentication: PreviewOwnerAuthentication = PreviewOwnerAuthentication()) async -> BodyPhotosModel {
        BodyPhotosModel(service: await service(), authentication: authentication,
                        lock: InMemoryBodyPhotoLockStore(isLockEnabled: lockEnabled), calendar: .current, now: { Date() })
    }
}
#endif
