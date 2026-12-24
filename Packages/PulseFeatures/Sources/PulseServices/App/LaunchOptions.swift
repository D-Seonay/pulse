import Foundation

/// The starting data a UI test requests at launch (`-PulseSeed <nom>`).
public enum LaunchSeed: String, Sendable {
    /// A finished profile with the `ppl-3` template adopted and active.
    case onboardedPPL
}

/// The answer of the Face ID fake in UI tests (`-PulseOwnerAuthentication <nom>`). It only replaces the real Face ID in the
/// UI test modes (`-PulseStore`), in Debug.
public enum OwnerAuthenticationScenario: String, Sendable {
    /// The iPhone has a passcode and authentication succeeds.
    case succeeds
    /// The iPhone has a passcode and authentication fails (denied, cancelled).
    case fails
    /// The iPhone has no passcode: no lock and no encryption.
    case noPasscode
}

/// Launch options of Debug builds, read from the process arguments (UI tests, previews).
public struct LaunchOptions: Sendable, Equatable {
    public var storeInMemory: Bool
    /// An on-disk store that survives a forced quit of the app, to test resuming.
    public var storeOnDisk: Bool
    /// The on-disk store folder is erased at launch.
    public var resetsStore: Bool
    public var seed: LaunchSeed?
    public var healthScenario: HealthScenario?
    public var fixedNow: Date?
    /// The answer of the Face ID fake, in the UI test modes only.
    public var ownerAuthentication: OwnerAuthenticationScenario

    public init(storeInMemory: Bool = false, storeOnDisk: Bool = false, resetsStore: Bool = false, seed: LaunchSeed? = nil,
                healthScenario: HealthScenario? = nil, fixedNow: Date? = nil,
                ownerAuthentication: OwnerAuthenticationScenario = .succeeds) {
        self.storeInMemory = storeInMemory
        self.storeOnDisk = storeOnDisk
        self.resetsStore = resetsStore
        self.seed = seed
        self.healthScenario = healthScenario
        self.fixedNow = fixedNow
        self.ownerAuthentication = ownerAuthentication
    }

    /// The UI test modes (`-PulseStore`) hide the TipKit tips: no test runs into an unexpected bubble.
    public var hidesTips: Bool {
        storeInMemory || storeOnDisk
    }

    /// `-PulseStore inMemory|disk`, `-PulseResetStore YES`, `-PulseSeed onboardedPPL`, `-PulseHealthScenario <nom>`,
    /// `-PulseNow <ISO 8601>`, `-PulseOwnerAuthentication succeeds|fails|noPasscode`. An unknown value is ignored.
    public static func parse(_ arguments: [String]) -> LaunchOptions {
        var options = LaunchOptions()
        for (index, argument) in arguments.enumerated() {
            guard index + 1 < arguments.count else { break }
            let value = arguments[index + 1]
            switch argument {
            case "-PulseStore":
                options.storeInMemory = options.storeInMemory || value == "inMemory"
                options.storeOnDisk = options.storeOnDisk || value == "disk"
            case "-PulseResetStore": options.resetsStore = options.resetsStore || value == "YES"
            case "-PulseSeed": options.seed = LaunchSeed(rawValue: value) ?? options.seed
            case "-PulseHealthScenario": options.healthScenario = HealthScenario(rawValue: value) ?? options.healthScenario
            case "-PulseNow": options.fixedNow = parseDate(value) ?? options.fixedNow
            case "-PulseOwnerAuthentication":
                options.ownerAuthentication = OwnerAuthenticationScenario(rawValue: value) ?? options.ownerAuthentication
            default: break
            }
        }
        return options
    }

    private static func parseDate(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return plain.date(from: text) ?? fractional.date(from: text)
    }
}
