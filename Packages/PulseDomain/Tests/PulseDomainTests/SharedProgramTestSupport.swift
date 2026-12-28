import Foundation
@testable import PulseDomain
import Testing

/// The links of `site/src/lib/shared-program/fixtures.json`: the reference of the site's reader and of the app's.
struct SharedProgramFixture: Decodable {
    struct Facts: Decodable {
        let name: String
        let days: Int
        let sessionsPerWeek: Int
        let exercises: Int
    }

    let name: String
    let fragment: String
    let outcome: String
    let program: Facts?

    static let exampleName = "The example of the design document"

    static func all(filePath: String = #filePath) throws -> [SharedProgramFixture] {
        var root = URL(fileURLWithPath: filePath)
        // The test file, then PulseDomainTests, Tests, PulseDomain and Packages: what is left is the repository.
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let file = root.appendingPathComponent("site/src/lib/shared-program/fixtures.json")
        return try JSONDecoder().decode([SharedProgramFixture].self, from: Data(contentsOf: file))
    }

    static func named(_ name: String) throws -> SharedProgramFixture {
        try #require(try all().first { $0.name == name }, "No fixture is named « \(name) »")
    }

    static func example() throws -> SharedProgramFixture {
        try named(exampleName)
    }
}

/// Links written by hand, for what no fixture holds.
enum SharedProgramTestLink {
    struct NotAProgram: Error {}

    /// One strength day with one exercise, scheduled on Monday. `day` replaces the day, `extra` adds keys at the root.
    static func json(day: String = #"{"n":"Dos","x":[["push-up",3,8,12,8,90]]}"#, extra: String = "") -> String {
        #"{"n":"Test","w":[0,null,null,null,null,null,null],"d":[\#(day)]\#(extra)}"#
    }

    /// The same program with `row` as its only exercise.
    static func json(row: String) -> String {
        json(day: #"{"n":"Dos","x":[\#(row)]}"#)
    }

    /// The same program with `entry` as its only custom exercise, used by the only row.
    static func json(customExercise entry: String) -> String {
        json(day: #"{"n":"Dos","x":[[0,3,8,12,8,90]]}"#, extra: #","c":[\#(entry)]"#)
    }

    static func fragment(json: String) throws -> String {
        try fragment(bytes: Data(json.utf8))
    }

    static func fragment(bytes: Data) throws -> String {
        "v1." + base64URL(try (bytes as NSData).compressed(using: .zlib) as Data)
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func read(json: String) throws -> SharedProgramReading {
        SharedProgramLink.read(fragment: try fragment(json: json))
    }

    /// The program a link written by hand carries; throws when the link reads as anything else.
    static func program(json: String) throws -> SharedProgram {
        guard case .program(let program) = try read(json: json) else { throw NotAProgram() }
        return program
    }

    /// The JSON a fragment carries, as Foundation parses it.
    static func content(ofFragment fragment: String) throws -> [String: Any] {
        var data = String(fragment.dropFirst(3)).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        data += String(repeating: "=", count: (4 - data.count % 4) % 4)
        let deflated = try #require(Data(base64Encoded: data))
        let inflated = try (deflated as NSData).decompressed(using: .zlib) as Data
        return try #require(try JSONSerialization.jsonObject(with: inflated) as? [String: Any])
    }

    static func outcome(_ reading: SharedProgramReading) -> String {
        switch reading {
        case .program: "program"
        case .newer: "newer"
        case .unreadable: "unreadable"
        }
    }
}
