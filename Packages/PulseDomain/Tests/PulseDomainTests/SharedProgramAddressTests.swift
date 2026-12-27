import Foundation
@testable import PulseDomain
import Testing

@Suite("Shared program links: the three addresses")
struct SharedProgramAddressTests {
    private func fragment(of address: String) throws -> String? {
        SharedProgramAddress.fragment(of: try #require(URL(string: address), "« \(address) » is not an address"))
    }

    @Test("the app shares the page in French, or the English page")
    func theAppSharesThePageOfItsLanguage() {
        #expect(SharedProgramAddress.webAddress(fragment: "v1.abc", french: true) == "https://pulserecovery.app/p#v1.abc")
        #expect(SharedProgramAddress.webAddress(fragment: "v1.abc", french: false) == "https://pulserecovery.app/en/p#v1.abc")
    }

    @Test("the two pages and the link of the app give the same fragment", arguments: [
        "https://pulserecovery.app/p#v1.a-b_c",
        "https://pulserecovery.app/en/p#v1.a-b_c",
        "fr.seonay.pulse://program#v1.a-b_c",
        "https://PulseRecovery.app/p/#v1.a-b_c",
        "https://pulserecovery.app/en/p/#v1.a-b_c",
        "HTTPS://pulserecovery.app/p#v1.a-b_c",
        "https://pulserecovery.app/p?utm_source=messages&x=%23#v1.a-b_c",
        "fr.seonay.pulse://program/#v1.a-b_c",
        "FR.SEONAY.PULSE://program#v1.a-b_c"
    ])
    func theThreeAddressesGiveTheSameFragment(address: String) throws {
        #expect(try fragment(of: address) == "v1.a-b_c")
    }

    @Test("an address without a fragment is still a program link, with nothing to read")
    func anAddressWithoutAFragment() throws {
        #expect(try fragment(of: "https://pulserecovery.app/p") == "")
        #expect(try fragment(of: "https://pulserecovery.app/en/p#") == "")
        #expect(try fragment(of: "fr.seonay.pulse://program") == "")
    }

    @Test("the fragment is given as the address writes it, without decoding it")
    func theFragmentIsGivenAsWritten() throws {
        #expect(try fragment(of: "https://pulserecovery.app/p#v1.a%2Fb") == "v1.a%2Fb")
        #expect(try fragment(of: "fr.seonay.pulse://program#v1.%41") == "v1.%41")
    }

    @Test("what the app writes is what it reads back")
    func whatTheAppWritesIsWhatItReadsBack() throws {
        let example = try SharedProgramFixture.example().fragment
        for french in [true, false] {
            #expect(try fragment(of: SharedProgramAddress.webAddress(fragment: example, french: french)) == example)
        }
    }

    @Test("any other address is not a program link", arguments: [
        "https://pulserecovery.app/",
        "https://pulserecovery.app",
        "https://pulserecovery.app/p/x#v1.a",
        "https://pulserecovery.app/en#v1.a",
        "https://pulserecovery.app/en/p/x#v1.a",
        "https://pulserecovery.app/fr/p#v1.a",
        "https://pulserecovery.app/P#v1.a",
        "https://pulserecovery.app/guides#v1.a",
        "https://pulserecovery.app//p#v1.a",
        "http://pulserecovery.app/p#v1.a",
        "https://www.pulserecovery.app/p#v1.a",
        "https://pulserecovery.app.example.com/p#v1.a",
        "https://example.com/p#v1.a",
        "https://example.com/?next=https://pulserecovery.app/p#v1.a",
        "fr.seonay.pulse://today",
        "fr.seonay.pulse://program-x#v1.a",
        "fr.seonay.pulse://program/x#v1.a",
        "fr.seonay.pulse://week-review#v1.a",
        "pulse://program#v1.a",
        "program#v1.a",
        "mailto:program@pulserecovery.app"
    ])
    func anyOtherAddressIsNotAProgramLink(address: String) throws {
        #expect(try fragment(of: address) == nil)
    }

    @Test("a program link is not one of the links that open a screen")
    func aProgramLinkIsNotAScreenLink() throws {
        #expect(AppLink(url: try #require(URL(string: "fr.seonay.pulse://program#v1.a"))) == nil)
        #expect(AppLink(rawValue: SharedProgramAddress.appLinkName) == nil)
    }
}
