import Foundation
@testable import PulseDomain
import Testing

@Suite("Shared program links: names and custom exercises")
struct SharedProgramNamesTests {
    typealias Link = SharedProgramTestLink

    static let tirage = #""n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper""#

    private func customExercises(_ entry: String) throws -> [SharedCustomExercise?] {
        try Link.program(json: Link.json(customExercise: entry)).customExercises
    }

    // MARK: - Names

    @Test("a name is trimmed of its spaces, no-break spaces and byte order marks")
    func aNameIsTrimmed() {
        #expect(SharedProgramLink.cleanName("  Dos\u{00A0}") == "Dos")
        #expect(SharedProgramLink.cleanName("\u{FEFF}Dos\u{FEFF}") == "Dos")
        #expect(SharedProgramLink.cleanName("\u{3000}\u{2003}Dos et bras\u{202F}\u{205F}") == "Dos et bras")
        #expect(SharedProgramLink.cleanName(" \u{00A0}\u{FEFF} ").isEmpty)
        #expect(SharedProgramLink.cleanName("").isEmpty)
    }

    @Test("line breaks, control characters and direction overrides become spaces")
    func whatCouldBreakALineBecomesASpace() {
        #expect(SharedProgramLink.cleanName("a\nb\tc") == "a b c")
        #expect(SharedProgramLink.cleanName("a\r\nb") == "a  b")
        #expect(SharedProgramLink.cleanName("a\u{0}b\u{7F}c\u{85}d") == "a b c d")
        #expect(SharedProgramLink.cleanName("a\u{2028}b\u{2029}c") == "a b c")
        #expect(SharedProgramLink.cleanName("a\u{202A}b\u{202E}c\u{2066}d\u{2069}e") == "a b c d e")
        #expect(SharedProgramLink.cleanName("\u{202E}Dos\n") == "Dos")
    }

    @Test("the other format characters stay: the joiner of an emoji, a soft hyphen, a left-to-right mark")
    func otherFormatCharactersStay() {
        #expect(SharedProgramLink.cleanName("🏋️\u{200D}♀️") == "🏋️\u{200D}♀️")
        #expect(SharedProgramLink.cleanName("a\u{00AD}b\u{200E}c\u{200B}d") == "a\u{00AD}b\u{200E}c\u{200B}d")
        #expect(SharedProgramLink.cleanName("\u{200B}Dos\u{200B}") == "\u{200B}Dos\u{200B}")
    }

    @Test("a name is cut at 80 code points, then trimmed again at its end")
    func aNameIsCutAtEightyCodePoints() {
        #expect(SharedProgramLink.cleanName(String(repeating: "é", count: 100)) == String(repeating: "é", count: 80))
        #expect(SharedProgramLink.cleanName(String(repeating: "e\u{301}", count: 100)) == String(repeating: "e\u{301}", count: 40))
        let letters = String(repeating: "b", count: 79)
        #expect(SharedProgramLink.cleanName(letters + " suite") == letters)
        #expect(SharedProgramLink.cleanName(String(repeating: "a", count: 78) + "🏋️\u{200D}♀️").unicodeScalars.count == 80)
        #expect(SharedProgramLink.cleanName(String(repeating: "a", count: 80)) == String(repeating: "a", count: 80))
    }

    @Test("the names of a link are cleaned: the program, its days and its custom exercises")
    func theNamesOfALinkAreCleaned() throws {
        let json = #"{"n":" Été\n2027 ","w":[0,null,null,null,null,null,null],"#
            + #""d":[{"n":"\tDos\u0000","x":[[0,3,8,12,8,90]]}],"c":[{"n":"\u202eTirage ","pm":"lats","eq":"cable","#
            + #""pa":"verticalPull","rg":"upper"}]}"#
        let program = try Link.program(json: json)
        #expect(program.name == "Été 2027")
        #expect(program.days[0].name == "Dos")
        #expect(program.customExercises.first??.name == "Tirage")
    }

    @Test("a name that is not a text refuses the link", arguments: ["3", "true", "[]", "{}"])
    func aNameIsAText(name: String) throws {
        #expect(try Link.read(json: #"{"n":\#(name),"w":[0,null,null,null,null,null,null],"d":[{"x":[]}]}"#) == .unreadable)
        #expect(try Link.read(json: Link.json(day: #"{"n":\#(name),"x":[]}"#)) == .unreadable)
        #expect(try Link.read(json: Link.json(customExercise: #"{"n":\#(name),"pm":"lats"}"#)) == .unreadable)
    }

    // MARK: - Custom exercises

    @Test("a custom exercise reads with its defaults: no secondary muscle, an external load, counted in reps")
    func aCustomExerciseReadsWithItsDefaults() throws {
        let expected = SharedCustomExercise(name: "Tirage", primaryMuscle: .lats, equipment: .cable, pattern: .verticalPull,
                                            region: .upper)
        #expect(try customExercises("{\(Self.tirage)}") == [expected])
        let nulls = #","sm":null,"lk":null,"un":null,"co":null,"td":null,"inc":null,"rs":null"#
        #expect(try customExercises("{\(Self.tirage)\(nulls)}") == [expected])
    }

    @Test("a custom exercise reads everything the link says about it")
    func aCustomExerciseReadsEverything() throws {
        let entry = #"{"n":"Gainage","pm":"abs","sm":["obliques","hipFlexors"],"eq":"bodyweight","pa":"coreStability","rg":"core","#
            + #""lk":"bodyweight","un":true,"co":true,"td":true,"inc":0.25,"rs":45}"#
        let expected = SharedCustomExercise(
            name: "Gainage", primaryMuscle: .abs, secondaryMuscles: [.obliques, .hipFlexors], equipment: .bodyweight,
            pattern: .coreStability, region: .core, loadKind: .bodyweight, isUnilateral: true, isCompound: true, tracksDuration: true,
            incrementKg: 0.25, restSeconds: 45)
        #expect(try customExercises(entry) == [expected])
    }

    @Test("a custom exercise this version cannot represent leaves an empty place, and the link stays a program", arguments: [
        #"{"pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper"}"#,
        #"{"n":" \n ","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper"}"#,
        #"{"n":"Tirage","pm":"wings","eq":"cable","pa":"verticalPull","rg":"upper"}"#,
        #"{"n":"Tirage","pm":"lats","pa":"verticalPull","rg":"upper"}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","sm":["biceps","wings"]}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","sm":"biceps"}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","sm":[3]}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","lk":3}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","lk":"chains"}"#,
        #"{"n":"Tirage","pm":3,"eq":"cable","pa":"verticalPull","rg":"upper"}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"pulling","rg":"upper"}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"middle"}"#,
        #"{"n":"Tirage","pm":"Lats","eq":"cable","pa":"verticalPull","rg":"upper"}"#,
        "{}"
    ])
    func aCustomExerciseThisVersionCannotRepresent(entry: String) throws {
        #expect(try customExercises(entry) == [nil])
    }

    @Test("a custom exercise that is not an object, or whose name or unit has the wrong type, refuses the link", arguments: [
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","td":1}"#,
        #"{"n":"Tirage","pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper","td":"true"}"#,
        #"{"n":3,"pm":"lats","eq":"cable","pa":"verticalPull","rg":"upper"}"#,
        #""Tirage""#,
        "[]",
        "null",
        "3"
    ])
    func aCustomExerciseOfTheWrongShape(entry: String) throws {
        #expect(try Link.read(json: Link.json(customExercise: entry)) == .unreadable)
    }

    @Test("secondary muscles come in the order of the muscle list, once each and without the primary muscle")
    func secondaryMusclesAreTidied() throws {
        let entry = #"{\#(Self.tirage),"sm":["biceps","lats","forearms","biceps","rearDelts"]}"#
        #expect(try customExercises(entry).first??.secondaryMuscles == [.rearDelts, .biceps, .forearms])
    }

    @Test("what the site does not read in a custom exercise never refuses the link: a wrong value reads as left out")
    func lenientKeysNeverRefuseTheLink() throws {
        let entry = #"{\#(Self.tirage),"un":1,"co":"yes","inc":"2.5","rs":90.5}"#
        let expected = SharedCustomExercise(name: "Tirage", primaryMuscle: .lats, equipment: .cable, pattern: .verticalPull,
                                            region: .upper)
        #expect(try customExercises(entry) == [expected])
        let numbers = try customExercises(#"{\#(Self.tirage),"inc":-3,"rs":-9007199254740991}"#)
        #expect(numbers.first??.incrementKg == -3)
        #expect(numbers.first??.restSeconds == -9_007_199_254_740_991)
        #expect(try customExercises(#"{\#(Self.tirage),"inc":true,"rs":false}"#) == [expected])
    }

    @Test("forty custom exercises are read, forty-one refuse the link")
    func customExercisesHaveALimit() throws {
        let forty = Array(repeating: "{\(Self.tirage)}", count: 40).joined(separator: ",")
        #expect(try customExercises(forty).count == 40)
        #expect(try Link.read(json: Link.json(customExercise: forty + ",{\(Self.tirage)}")) == .unreadable)
    }
}
