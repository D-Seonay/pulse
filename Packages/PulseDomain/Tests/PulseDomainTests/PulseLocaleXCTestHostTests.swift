import Foundation
import PulseDomain
import XCTest

/// XCTest on purpose (#97). An `XCTestCase` runs inside Apple's `xctest` tool, which is also where Xcode runs the package
/// tests on a simulator. That tool declares English as its only localization, unlike the helper SwiftPM uses for Swift
/// Testing, which declares none: the app's locale must stay French in both.
final class PulseLocaleXCTestHostTests: XCTestCase {
    func testTheAppLocaleIsFrenchInsideTheXCTestTool() {
        XCTAssertTrue(PulseLocale.isFrench())
        XCTAssertEqual(PulseLocale.current.measurementSystem, .metric)
        XCTAssertEqual(PulseUnits(weightUnit: .kg, measurementSystem: .metric).weight(62.5, maxFractionDigits: 1), "62,5 kg")
    }
}
