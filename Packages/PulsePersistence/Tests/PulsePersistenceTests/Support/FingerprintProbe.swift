import Foundation
import SwiftData

/// Test model: used to check that the fingerprint describes the attribute options.
@Model
final class FingerprintProbe {
    var id = UUID()
    @Attribute(.externalStorage) var blob: Data?

    init() {}
}
