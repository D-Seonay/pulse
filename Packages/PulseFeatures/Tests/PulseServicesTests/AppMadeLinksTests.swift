import Foundation
import PulseDomain
import PulseServices
import Testing

/// `site/src/lib/shared-program/app-links.json`: links written by the app's own encoder, for the site's tests to read
/// (`app-links.test.ts`). The links of `fixtures.json` are written by Node; these prove that the page reads what an
/// iPhone shares.
///
/// The file is written by this suite, never by hand:
/// `PULSE_WRITE_APP_LINKS=1 swift test --package-path Packages/PulseFeatures --filter AppMadeLinks`.
/// Without the variable, the suite checks that the file still holds what the app writes today. Two encoders may write
/// different characters for the same program: nothing here compares a fragment with another.
@Suite("Shared program links: the links the site's tests read")
struct AppMadeLinksTests {
    /// What the file says of a program: the site's test compares it with what its own reader finds.
    struct Facts: Codable, Equatable {
        let name: String
        let days: Int
        let sessionsPerWeek: Int
        let exercises: Int
    }

    /// An entry of the file, in the shape of `fixtures.json`.
    struct Entry: Codable, Equatable {
        let name: String
        let fragment: String
        let outcome: String
        let program: Facts
    }

    /// A program to share, under the name of its entry.
    struct Sample {
        let name: String
        let program: Program
        let userExercises: [UserExercise]
    }

    private static let now = TestClock.date("2026-11-02T08:00")
    private static let homeName = "The program « Maison » of the tests"
    private static let howToWrite = """
        Write the file again: PULSE_WRITE_APP_LINKS=1 swift test --package-path Packages/PulseFeatures --filter AppMadeLinks
        """

    /// The names of the entries: the six programs bundled with the app, then « Maison ».
    static let names = SharedProgramSamples.templateIDs.map { "The bundled program \($0)" } + [homeName]

    /// The bundled programs, in French as the tests run, then « Maison », which holds what they do not: custom
    /// exercises (one counted in time), a superset, ranges per set, guided intervals and a run in kilometers.
    static func samples() throws -> [Sample] {
        let home = SharedProgramSamples.homeProgram(now: now)
        let bundled = try SharedProgramSamples.templateIDs.map { id in
            Sample(name: "The bundled program \(id)", program: try SharedProgramSamples.template(id, now: now), userExercises: [])
        }
        return bundled + [Sample(name: homeName, program: home.program, userExercises: home.userExercises)]
    }

    /// The entries of the file. With `PULSE_WRITE_APP_LINKS=1`, the file is first written from what the app shares today.
    private static let fileEntries = Result { try loadEntries() }

    private static func loadEntries() throws -> [Entry] {
        let file = SharedProgramSamples.siteFile("app-links.json")
        if ProcessInfo.processInfo.environment["PULSE_WRITE_APP_LINKS"] == "1" {
            try text(of: try samples().map(entry(of:))).write(to: file, atomically: true, encoding: .utf8)
        }
        return try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
    }

    /// The entry of a sample: the link the app shares for it, taken from its address, and what that link carries.
    private static func entry(of sample: Sample) throws -> Entry {
        let address = try ProgramLinkWriter.address(of: sample.program, userExercises: sample.userExercises, french: true).get()
        let url = try #require(URL(string: address), "« \(address) » is not an address")
        let fragment = try #require(SharedProgramAddress.fragment(of: url))
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)
        return Entry(name: sample.name, fragment: fragment, outcome: "program", program: facts(of: content))
    }

    /// What a link carries.
    private static func facts(of content: SharedProgram) -> Facts {
        Facts(name: content.name, days: content.days.count, sessionsPerWeek: content.sessionsPerWeek, exercises: content.exerciseCount)
    }

    /// What the app holds: the program before it is written.
    private static func facts(of program: Program) -> Facts {
        Facts(name: program.name, days: program.days.count, sessionsPerWeek: program.weekLayout.count { $0 != nil },
              exercises: program.days.reduce(0) { $0 + ($1.kind == .strength ? $1.exercises.count : 0) })
    }

    /// The file as `JSON.stringify(entries, null, 2)` writes `fixtures.json`: no editor of the site reformats it.
    private static func text(of entries: [Entry]) throws -> String {
        let blocks = try entries.map { entry in
            let (name, fragment, outcome) = (try quoted(entry.name), try quoted(entry.fragment), try quoted(entry.outcome))
            let programName = try quoted(entry.program.name)
            return """
              {
                "name": \(name),
                "fragment": \(fragment),
                "outcome": \(outcome),
                "program": {
                  "name": \(programName),
                  "days": \(entry.program.days),
                  "sessionsPerWeek": \(entry.program.sessionsPerWeek),
                  "exercises": \(entry.program.exercises)
                }
              }
            """
        }
        return "[\n" + blocks.joined(separator: ",\n") + "\n]\n"
    }

    /// `text` as a JSON string.
    private static func quoted(_ text: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let data = try encoder.encode(text)
        return try #require(String(bytes: data, encoding: .utf8))
    }

    @Test("the file lists the six bundled programs, then « Maison », each once")
    func theFileListsTheSamples() throws {
        #expect(try Self.fileEntries.get().map(\.name) == Self.names, Comment(rawValue: Self.howToWrite))
    }

    @Test("a link of the file reads as what the app writes today, and carries the whole program", arguments: names)
    func aLinkOfTheFileIsWhatTheAppWritesToday(name: String) throws {
        let sample = try #require(try Self.samples().first { $0.name == name })
        let entries = try Self.fileEntries.get()
        let entry = try #require(entries.first { $0.name == name }, "No entry is named « \(name) ». \(Self.howToWrite)")
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)
        #expect(entry.outcome == "program")
        #expect(SharedProgramLink.read(fragment: entry.fragment) == .program(content), Comment(rawValue: Self.howToWrite))
        #expect(entry.program == Self.facts(of: content), Comment(rawValue: Self.howToWrite))
        // Nothing of the program is left on the way: the site's test counts what the app holds.
        #expect(Self.facts(of: content) == Self.facts(of: sample.program))
    }
}
