import Foundation
import PulseRecoveryEngine
import Testing

/// The reference cases shared with the Kotlin engine of the Android app, in `shared/engine-cases/` (see its README).
///
/// The Swift engine is the source of truth: a test builds the cases from the real engine and `verify` compares them with
/// the committed file. On a difference, or when the file is missing, the expected file is written to
/// `$PULSE_ENGINE_CASES_OUT` (CI uploads it as the `engine-cases` artifact) and the test fails; with
/// `PULSE_WRITE_ENGINE_CASES=1`, the committed file is overwritten instead.
enum EngineCaseStore {
    /// `shared/engine-cases/`, found from this file: the first ancestor folder that holds `Packages/`.
    static var directory: URL {
        var url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while url.pathComponents.count > 1 {
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("Packages").path) {
                break
            }
            url.deleteLastPathComponent()
        }
        return url.appendingPathComponent("shared").appendingPathComponent("engine-cases")
    }

    /// Sorted keys and `YYYY-MM-DD` dates at midnight Europe/Paris, the format `RecoveryScenario.decoder` reads.
    static var encoder: JSONEncoder {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = RecoveryScenario.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .formatted(formatter)
        return encoder
    }

    static var decoder: JSONDecoder {
        RecoveryScenario.decoder
    }

    /// Fails the test when the committed file at `relativePath` is not exactly `value` encoded by `encoder`.
    static func verify<T: Encodable>(_ value: T, at relativePath: String) throws {
        var data = try encoder.encode(value)
        data.append(0x0A)
        let committed = directory.appendingPathComponent(relativePath)
        if FileManager.default.contents(atPath: committed.path) == data {
            return
        }
        let environment = ProcessInfo.processInfo.environment
        let target: URL
        if environment["PULSE_WRITE_ENGINE_CASES"] == "1" {
            target = committed
        } else {
            let output = environment["PULSE_ENGINE_CASES_OUT"].map { URL(fileURLWithPath: $0) }
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("engine-cases-out")
            target = output.appendingPathComponent(relativePath)
        }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target)
        if target != committed {
            Issue.record("""
                \(relativePath) does not match the Swift engine; the expected file is in \(target.path) \
                (see shared/engine-cases/README.md)
                """)
        }
    }

    static func read<T: Decodable>(_ type: T.Type, at relativePath: String) throws -> T {
        try decoder.decode(type, from: Data(contentsOf: directory.appendingPathComponent(relativePath)))
    }

    /// The `.json` files of a folder of `directory`, as sorted paths relative to `directory`.
    static func jsonFiles(in folder: String) throws -> [String] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent(folder).path)
        return names.filter { $0.hasSuffix(".json") }.sorted().map { "\(folder)/\($0)" }
    }
}
