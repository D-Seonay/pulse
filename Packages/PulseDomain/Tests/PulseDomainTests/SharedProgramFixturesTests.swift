import Foundation
@testable import PulseDomain
import Testing

@Suite("Shared program links: the links the site and the app must read the same way")
struct SharedProgramFixturesTests {
    @Test("the file holds the 69 links the site's reader is tested on")
    func theFileIsFound() throws {
        #expect(try SharedProgramFixture.all().count == 69)
    }

    @Test("each link reads as a program, a newer version or an unreadable link, as the site reads it")
    func eachLinkHasItsOutcome() throws {
        for fixture in try SharedProgramFixture.all() {
            let outcome = SharedProgramTestLink.outcome(SharedProgramLink.read(fragment: fixture.fragment))
            #expect(outcome == fixture.outcome, "\(fixture.name)")
        }
    }

    @Test("a program has the name, the days, the training days in the week and the exercises the site finds")
    func eachProgramHasItsFacts() throws {
        var compared = 0
        for fixture in try SharedProgramFixture.all() {
            guard let facts = fixture.program else { continue }
            guard case .program(let program) = SharedProgramLink.read(fragment: fixture.fragment) else {
                Issue.record("\(fixture.name): not a program")
                continue
            }
            #expect(program.name == facts.name, "\(fixture.name)")
            #expect(program.days.count == facts.days, "\(fixture.name)")
            #expect(program.sessionsPerWeek == facts.sessionsPerWeek, "\(fixture.name)")
            #expect(program.exerciseCount == facts.exercises, "\(fixture.name)")
            compared += 1
        }
        #expect(compared == 23)
    }

    @Test("a link cut anywhere, or with one character changed, still reads as one of the three outcomes")
    func aDamagedLinkNeverTraps() throws {
        var read = 0
        for fixture in try SharedProgramFixture.all() where fixture.fragment.count < 700 {
            let characters = Array(fixture.fragment)
            for length in 0...characters.count {
                _ = SharedProgramLink.read(fragment: String(characters[..<length]))
                read += 1
            }
            for position in characters.indices {
                var changed = characters
                changed[position] = "A"
                _ = SharedProgramLink.read(fragment: String(changed))
                read += 1
            }
            let whole = SharedProgramTestLink.outcome(SharedProgramLink.read(fragment: String(characters)))
            #expect(whole == fixture.outcome, "\(fixture.name)")
        }
        #expect(read > 20_000)
    }
}
