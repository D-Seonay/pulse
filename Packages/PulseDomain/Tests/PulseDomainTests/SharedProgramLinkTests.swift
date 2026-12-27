import Foundation
@testable import PulseDomain
import Testing

@Suite("Shared program links: what no fixture holds")
struct SharedProgramLinkTests {
    typealias Link = SharedProgramTestLink

    // MARK: - Version

    @Test("a version above 1 is a newer link, whatever follows and however long it is")
    func aVersionAboveOneIsNewer() {
        #expect(SharedProgramLink.read(fragment: "v2.x") == .newer)
        #expect(SharedProgramLink.read(fragment: "v10." + String(repeating: "é", count: 9_000)) == .newer)
        #expect(SharedProgramLink.read(fragment: "v123456789012345678901234567890.abc") == .newer)
        #expect(SharedProgramLink.read(fragment: "v0002.") == .newer)
    }

    @Test("zeros before the version do not count: v01 is version 1")
    func leadingZerosDoNotCount() throws {
        let example = try SharedProgramFixture.example().fragment
        let reading = SharedProgramLink.read(fragment: "v01." + example.dropFirst(3))
        #expect(reading == SharedProgramLink.read(fragment: example))
        #expect(Link.outcome(reading) == "program")
    }

    @Test("without a version 1 prefix, nothing is read",
          arguments: ["", "v", "v.", "v1", "v0.", "v00.", "V1.", "1.", "v1x.", "v-1.", " v1."])
    func withoutAVersionNothingIsRead(prefix: String) throws {
        let data = try SharedProgramFixture.example().fragment.dropFirst(3)
        #expect(SharedProgramLink.read(fragment: prefix) == .unreadable)
        #expect(SharedProgramLink.read(fragment: prefix + data) == .unreadable)
    }

    // MARK: - Size

    @Test("a JSON of 100,000 bytes is read, one more byte and the link is unreadable")
    func theJSONHasALimit() throws {
        let json = Link.json()
        let padding = String(repeating: " ", count: SharedProgramLimits.jsonBytes - json.utf8.count)
        #expect(Link.outcome(try Link.read(json: json + padding)) == "program")
        #expect(try Link.read(json: json + padding + " ") == .unreadable)
    }

    @Test("a version 1 fragment longer than 8,000 characters is refused before it is decoded")
    func theFragmentHasALimit() {
        #expect(SharedProgramLink.read(fragment: "v1." + String(repeating: "A", count: 7_997)) == .unreadable)
        #expect(SharedProgramLink.read(fragment: "v1." + String(repeating: "A", count: 2_000_000)) == .unreadable)
    }

    // MARK: - Numbers

    @Test("a whole number is whole however it is written", arguments: ["3", "3.0", "3e0", "30e-1", "0.3e1"])
    func aWholeNumberIsWholeHoweverItIsWritten(sets: String) throws {
        let program = try Link.program(json: Link.json(row: #"["push-up",\#(sets),8,12,8,90]"#))
        guard case .strength(let rows) = program.days[0].content else {
            Issue.record("Not a strength day")
            return
        }
        #expect(rows.first?.sets == 3)
    }

    @Test("where a whole number is expected, nothing else is read",
          arguments: ["true", "false", #""3""#, "3.5", "null", "[3]", "{}", "9007199254740992", "-9007199254740992", "1e30"])
    func nothingElseIsAWholeNumber(sets: String) throws {
        #expect(try Link.read(json: Link.json(row: #"["push-up",\#(sets),8,12,8,90]"#)) == .unreadable)
    }

    @Test("a whole number goes up to 2^53 − 1, in both directions, and is kept as written")
    func aWholeNumberGoesUpToTheSafeLimit() throws {
        let row = #"["push-up",9007199254740991,-9007199254740991,0,-1e300,9007199254740991,-9007199254740991]"#
        let program = try Link.program(json: Link.json(row: row))
        let expected = SharedProgramExercise(
            reference: .catalog("push-up"), sets: 9_007_199_254_740_991, repsMin: -9_007_199_254_740_991, repsMax: 0,
            targetRPE: -1e300, restSeconds: 9_007_199_254_740_991, supersetGroup: -9_007_199_254_740_991)
        #expect(program.days[0].content == .strength([expected]))
    }

    @Test("an effort level may have decimals, a boolean or a text is not a number", arguments: ["true", #""8""#, "null", "[8]"])
    func theEffortIsANumber(effort: String) throws {
        #expect(try Link.read(json: Link.json(row: #"["push-up",3,8,12,\#(effort),90]"#)) == .unreadable)
    }

    @Test("an exercise is named by a text or by a whole number, nothing else", arguments: ["1.5", "true", "null", "[0]", "{}"])
    func theReferenceIsATextOrAWholeNumber(reference: String) throws {
        #expect(try Link.read(json: Link.json(row: #"[\#(reference),3,8,12,8,90]"#)) == .unreadable)
    }

    @Test("a row that points before or after the custom exercises stays in the content, for the app to count it")
    func aRowMayPointAnywhere() throws {
        let program = try Link.program(json: Link.json(day: #"{"x":[[-1,3,8,12,8,90],[7,3,8,12,8,90],[-0,3,8,12,8,90]]}"#))
        guard case .strength(let rows) = program.days[0].content else {
            Issue.record("Not a strength day")
            return
        }
        #expect(rows.map(\.reference) == [.custom(-1), .custom(7), .custom(0)])
    }

    // MARK: - Shape

    @Test("null reads as a key left out, wherever a key may be left out")
    func nullReadsAsAKeyLeftOut() throws {
        let day = #"{"n":null,"x":[["push-up",3,8,12,8,90,null,null]],"r":null}"#
        let run = #"{"n":null,"x":null,"r":{"y":null,"m":null,"km":null,"i":null}}"#
        let json = #"{"n":null,"c":null,"w":[0,1,null,null,null,null,null],"d":[\#(day),\#(run)]}"#
        let expected = SharedProgram(
            name: "", week: [0, 1, nil, nil, nil, nil, nil],
            days: [
                SharedProgramDay(name: "", content: .strength([
                    SharedProgramExercise(reference: .catalog("push-up"), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8,
                                          restSeconds: 90)
                ])),
                SharedProgramDay(name: "", content: .run(SharedProgramRun(type: "")))
            ])
        #expect(try Link.read(json: json) == .program(expected))
    }

    @Test("keys this version does not know, and values after the eighth of a row, are ignored")
    func whatThisVersionDoesNotKnowIsIgnored() throws {
        let row = #"["push-up",3,8,12,8,90,null,null,"tempo",{"later":[1,2,3]}]"#
        let json = Link.json(day: #"{"n":"Dos","x":[\#(row)],"color":"red","z":{"deep":[true]}}"#, extra: #","v":2,"later":[[["x"]]]"#)
        #expect(try Link.read(json: json) == (try Link.read(json: Link.json())))
        #expect(Link.outcome(try Link.read(json: json)) == "program")
    }

    @Test("a day gives its exercises or a run: the exercises win, and a run of the wrong type refuses the link all the same")
    func theRunIsCheckedEvenNextToExercises() throws {
        let both = try Link.program(json: Link.json(day: #"{"x":[],"r":{"y":"easy","m":40}}"#))
        #expect(both.days[0].content == .strength([]))
        #expect(try Link.read(json: Link.json(day: #"{"x":[["push-up",3,8,12,8,90]],"r":5}"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(day: #"{"x":[["push-up",3,8,12,8,90]],"r":{"m":"40"}}"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(day: #"{"x":5,"r":{"y":"easy"}}"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(day: #"{"n":"Rien"}"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(day: #"["x"]"#)) == .unreadable)
    }

    @Test("a weekday outside the days is a rest day, a weekday that is not a whole number refuses the link")
    func theWeekPointsToTheDays() throws {
        let week = #"{"n":"Test","w":[0,1,-1,7,9007199254740991,null,0.0],"d":[{"x":[]}]}"#
        #expect(try Link.program(json: week).week == [0, nil, nil, nil, nil, nil, 0])
        #expect(try Link.read(json: #"{"w":[0,1.5,null,null,null,null,null],"d":[{"x":[]}]}"#) == .unreadable)
        #expect(try Link.read(json: #"{"w":[true,null,null,null,null,null,null],"d":[{"x":[]}]}"#) == .unreadable)
        #expect(try Link.read(json: #"{"w":{"0":0},"d":[{"x":[]}]}"#) == .unreadable)
    }

    @Test("guided intervals need their repetitions and one effort, in seconds or in meters")
    func intervalsNeedTheirRepetitionsAndOneEffort() throws {
        func intervals(_ json: String) throws -> IntervalWorkout? {
            let program = try Link.program(json: Link.json(day: #"{"r":{"y":"intervals","i":\#(json)}}"#))
            guard case .run(let run) = program.days[0].content else { return nil }
            return run.intervals
        }
        #expect(try intervals(#"{"n":6,"em":400}"#)
            == IntervalWorkout(warmupMinutes: 0, repetitions: 6, effort: .meters(400), recoverySeconds: 0, cooldownMinutes: 0))
        #expect(try intervals(#"{"wu":10,"n":4,"es":90,"rec":60,"cd":5}"#)
            == IntervalWorkout(warmupMinutes: 10, repetitions: 4, effort: .seconds(90), recoverySeconds: 60, cooldownMinutes: 5))
        #expect(try intervals(#"{"n":6}"#) == nil)
        #expect(try intervals(#"{"em":400}"#) == nil)
        #expect(try intervals(#"{"n":6,"em":400,"es":90}"#) == nil)
        #expect(try intervals("{}") == nil)
        #expect(try Link.read(json: Link.json(day: #"{"r":{"y":"intervals","i":{"n":"6","em":400}}}"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(day: #"{"r":{"y":"intervals","i":[6,400]}}"#)) == .unreadable)
    }

    @Test("ranges per set are pairs of whole numbers, ten at most")
    func rangesPerSetArePairs() throws {
        #expect(try Link.read(json: Link.json(row: #"["push-up",3,8,12,8,90,null,[[8,10],[8]]]"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(row: #"["push-up",3,8,12,8,90,null,[[8,10.5]]]"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(row: #"["push-up",3,8,12,8,90,null,{"0":[8,10]}]"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(row: #"["push-up",3,8,12,8,90,"A"]"#)) == .unreadable)
        let kept = try Link.program(json: Link.json(row: #"["push-up",3,8,12,8,90,2,[[12,8]]]"#))
        let expected = SharedProgramExercise(reference: .catalog("push-up"), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8,
                                             restSeconds: 90, supersetGroup: 2, setTargets: [SetTarget(repsMin: 12, repsMax: 8)])
        #expect(kept.days[0].content == .strength([expected]))
    }

    // MARK: - Text

    @Test("a byte order mark before the JSON is accepted, a second one is not")
    func oneByteOrderMarkIsAccepted() throws {
        let json = Data(Link.json().utf8)
        let mark = Data([0xEF, 0xBB, 0xBF])
        #expect(SharedProgramLink.read(fragment: try Link.fragment(bytes: mark + json)) == (try Link.read(json: Link.json())))
        #expect(SharedProgramLink.read(fragment: try Link.fragment(bytes: mark + mark + json)) == .unreadable)
    }

    @Test("white space around the JSON is accepted")
    func whiteSpaceAroundTheJSONIsAccepted() throws {
        #expect(try Link.read(json: " \n\t\r" + Link.json() + "\n ") == (try Link.read(json: Link.json())))
    }

    @Test("a JSON that is not written in UTF-8 is unreadable, with or without a byte order mark",
          arguments: [String.Encoding.utf16, .utf16LittleEndian, .utf16BigEndian, .utf32, .utf32LittleEndian, .utf32BigEndian])
    func onlyUTF8IsRead(encoding: String.Encoding) throws {
        let bytes = try #require(Link.json().data(using: encoding))
        #expect(SharedProgramLink.read(fragment: try Link.fragment(bytes: bytes)) == .unreadable)
    }

    @Test("bytes that are not strict UTF-8 refuse the link, in a name or around the JSON", arguments: [
        [0xED, 0xA0, 0x80], [0xED, 0xA0, 0xBD, 0xED, 0xB2, 0xAA], [0xF4, 0x90, 0x80, 0x80], [0xC0, 0x80], [0xE0, 0x80, 0x80],
        [0x80], [0xE2, 0x82], [0xFF], [0xF8, 0x88, 0x80, 0x80, 0x80]
    ] as [[UInt8]])
    func onlyStrictUTF8IsRead(bytes: [UInt8]) throws {
        let json = Link.json()
        let cut = try #require(json.range(of: "Test"))
        let inAName = Data(json[..<cut.lowerBound].utf8) + Data(bytes) + Data(json[cut.upperBound...].utf8)
        #expect(SharedProgramLink.read(fragment: try Link.fragment(bytes: inAName)) == .unreadable)
        #expect(SharedProgramLink.read(fragment: try Link.fragment(bytes: Data(json.utf8) + Data(bytes))) == .unreadable)
        #expect(SharedProgramLink.read(fragment: try Link.fragment(bytes: Data(bytes) + Data(json.utf8))) == .unreadable)
    }

    @Test("a JSON cut short, or followed by something else, is unreadable")
    func aJSONCutShortIsUnreadable() throws {
        let json = Link.json()
        #expect(try Link.read(json: String(json.dropLast())) == .unreadable)
        #expect(try Link.read(json: json + "{}") == .unreadable)
        #expect(try Link.read(json: json + "x") == .unreadable)
        #expect(try Link.read(json: "") == .unreadable)
    }

    @Test("a JSON nested deeper than any program does not trap")
    func aDeepJSONDoesNotTrap() throws {
        let deep = String(repeating: "[", count: 600) + String(repeating: "]", count: 600)
        let reading = try Link.read(json: Link.json(extra: #","later":\#(deep)"#))
        #expect(reading != .newer)
        let deeper = String(repeating: "[", count: 40_000) + String(repeating: "]", count: 40_000)
        #expect(try Link.read(json: Link.json(extra: #","later":\#(deeper)"#)) != .newer)
    }
}
