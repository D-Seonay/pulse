import Foundation
@testable import PulseServices
import Testing

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
    return calendar
}()

/// November 27, 2026, at `hour`:`minute` in Paris.
private func at(_ hour: Int, _ minute: Int, day: Int = 27) -> Date {
    paris.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)) ?? .distantPast
}

/// Reloads if the gate says so, and records the end of the reload.
private func activate(_ gate: inout ActivationReloadGate, at date: Date) -> Bool {
    guard gate.beginReload(at: date, calendar: paris) else { return false }
    gate.endReload(at: date)
    return true
}

/// The reload requested by a screen that just wrote (#207): it always goes ahead, and the save that caused it does not make the
/// next return to the foreground reload a second time.
@Test func aRequestedReloadIsNotRedoneByTheNextActivation() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(9, 0)) as Bool))
    gate.noteSave()
    let started = gate.beginRequestedReload()
    #expect(started, "It starts even without a deadline")
    gate.noteSave()
    gate.endReload(at: at(9, 1))
    #expect(!(activate(&gate, at: at(9, 2)) as Bool))
    #expect((activate(&gate, at: at(9, 11)) as Bool))
}

@Test func aRequestedReloadLeavesARunningReloadAlone() {
    var gate = ActivationReloadGate()
    let activation = gate.beginReload(at: at(9, 0), calendar: paris)
    let requested = gate.beginRequestedReload()
    #expect(activation && !requested, "The reload in progress keeps the gate")
    gate.endReload(at: at(9, 0))
    #expect(!gate.isReloading)
}

@Test func theFirstActivationReloads() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(9, 0)) as Bool))
}

@Test func twoCloseActivationsReloadOnce() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(9, 0)) as Bool))
    #expect(!(activate(&gate, at: at(9, 2)) as Bool))
    #expect(!(activate(&gate, at: at(9, 9)) as Bool))
}

@Test func anOldReloadIsRedone() {
    var gate = ActivationReloadGate(maxAge: 10 * 60)
    #expect((activate(&gate, at: at(9, 0)) as Bool))
    #expect((activate(&gate, at: at(9, 10)) as Bool))
}

@Test func midnightStillReloads() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(23, 58)) as Bool))
    #expect((activate(&gate, at: at(0, 1, day: 28)) as Bool))
}

@Test func aNotedChangeReloadsAtTheNextActivation() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(9, 0)) as Bool))
    gate.noteSave()
    #expect((activate(&gate, at: at(9, 1)) as Bool))
    #expect(!(activate(&gate, at: at(9, 2)) as Bool))
}

/// The writes made by the reload itself do not trigger a reload at the next return.
@Test func changesDuringTheReloadAreItsOwn() {
    var gate = ActivationReloadGate()
    let started = gate.beginReload(at: at(9, 0), calendar: paris)
    #expect(started)
    gate.noteSave()
    gate.endReload(at: at(9, 0))
    #expect(!(activate(&gate, at: at(9, 1)) as Bool))
}

/// An iCloud import (the check-in done on the iPad) arrives during the reload, after it read Today: the next return reloads,
/// once.
@Test func anExternalChangeDuringTheReloadIsKept() {
    var gate = ActivationReloadGate()
    let started = gate.beginReload(at: at(9, 0), calendar: paris)
    #expect(started)
    gate.noteExternalChange()
    gate.endReload(at: at(9, 0))
    #expect((activate(&gate, at: at(9, 1)) as Bool))
    #expect(!(activate(&gate, at: at(9, 2)) as Bool))
}

/// An external change noted before the return is read by the reload of that return: it does not trigger the next one.
@Test func anExternalChangeBeforeTheReloadIsConsumedByIt() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(9, 0)) as Bool))
    gate.noteExternalChange()
    #expect((activate(&gate, at: at(9, 1)) as Bool))
    #expect(!(activate(&gate, at: at(9, 2)) as Bool))
}

/// A return during a reload in progress does not double it.
@Test func anActivationDuringAReloadIsSkipped() {
    var gate = ActivationReloadGate()
    let first = gate.beginReload(at: at(9, 0), calendar: paris)
    let second = gate.beginReload(at: at(9, 0), calendar: paris)
    #expect(first && !second)
    gate.endReload(at: at(9, 0))
}

/// The clock went back (manual setting, time zone): the last reload is « dans le futur », so we reload.
@Test func aClockThatWentBackReloads() {
    var gate = ActivationReloadGate()
    #expect((activate(&gate, at: at(9, 0)) as Bool))
    #expect((activate(&gate, at: at(8, 30)) as Bool))
}
