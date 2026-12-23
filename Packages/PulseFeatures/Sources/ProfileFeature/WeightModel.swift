import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The weigh-in open in the sheet: a new one (`measurementID` nil) or a manual entry to edit.
public struct WeighInDraft: Identifiable, Equatable {
    public let id: UUID
    public var measurementID: UUID?
    /// The typed weight, comma or point.
    public var weightText: String
    public var date: Date
    /// The stored weight that filled the field: read back as is (same text), it is kept, so that a weigh-in in pounds reopened
    /// and saved again does not go from 80 kg to 80.01 kg.
    public var originalWeightKg: Double?

    public init(id: UUID = UUID(), measurementID: UUID? = nil, weightText: String = "", date: Date,
                originalWeightKg: Double? = nil) {
        self.id = id
        self.measurementID = measurementID
        self.weightText = weightText
        self.date = date
        self.originalWeightKg = originalWeightKg
    }

    /// The typed weight in the app's unit, converted to kilos: « 78,4 » or « 78.4 », surrounding spaces ignored; `nil` if empty
    /// or unreadable.
    var weightKg: Double? {
        weightKg(units: .current)
    }

    /// The typed weight in the `units` unit, converted to kilos.
    func weightKg(units: PulseUnits) -> Double? {
        if let originalWeightKg, weightText == ProfileUnits.weightText(kilograms: originalWeightKg, units: units) {
            return originalWeightKg
        }
        return ProfileUnits.typedValue(weightText).map { units.kilograms(displayed: $0) }
    }
}

/// The state of the Weight screen (spec M7 §14): the trend, the year's measurements and the weigh-in sheet. All writes go
/// through `BodyService`; after each one, `onChanged` reloads the Profile page.
@MainActor
@Observable
public final class WeightModel {
    public private(set) var overview: BodyOverview?
    /// The screen's errors: reading, deletion.
    public private(set) var errorMessage: String?
    /// One more screen failure (reading, deletion): the same error seen again is announced again.
    public private(set) var failureCount = 0
    /// One more sheet failure: a weight rejected twice in a row is announced twice.
    public private(set) var editorFailureCount = 0
    /// The sheet's errors (rejected weight, future date, failed write), shown in the sheet.
    public private(set) var editorError: String?
    public private(set) var hasLoaded = false
    public private(set) var isSaving = false
    public var editor: WeighInDraft?

    @ObservationIgnored let environment: ProfileEnvironment
    @ObservationIgnored private let onChanged: @MainActor () async -> Void

    public init(environment: ProfileEnvironment, onChanged: @escaping @MainActor () async -> Void) {
        self.environment = environment
        self.onChanged = onChanged
    }

    /// « Entre un poids entre 20 et 400 kilos. », or the bounds in pounds when the app is in pounds.
    static var invalidWeightMessage: String {
        ProfileUnits.invalidWeightMessage(units: .current)
    }

    /// Reloads the weigh-ins. A read that fails keeps the previous display and says so.
    public func load() async {
        do {
            overview = try await environment.body.overview()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes pesées.", bundle: .module)
            failureCount += 1
        }
        hasLoaded = true
    }

    /// Opens the sheet on a weigh-in dated now, prefilled with the last measured weight: weight changes little from one
    /// weigh-in to the next. Empty with no weigh-in.
    public func startNew() {
        editorError = nil
        let last = overview?.measurements.lazy.compactMap(\.weightKg).first
        editor = WeighInDraft(weightText: last.map { ProfileUnits.weightText(kilograms: $0, units: .current) } ?? "",
                              date: environment.now(), originalWeightKg: last)
    }

    /// Opens the sheet on a manual entry; an Apple Health measurement is not edited.
    public func edit(_ measurement: BodyMeasurement) {
        guard measurement.source == .manual, let weight = measurement.weightKg else { return }
        editorError = nil
        editor = WeighInDraft(measurementID: measurement.id,
                              weightText: ProfileUnits.weightText(kilograms: weight, units: .current), date: measurement.date,
                              originalWeightKg: weight)
    }

    /// Closes the sheet without saving; its message goes with it.
    public func closeEditor() {
        editor = nil
        editorError = nil
    }

    /// The sheet has finished disappearing (« Annuler », swipe, save): its message goes, unless a new weigh-in opened during the
    /// animation.
    public func editorDismissed() {
        if editor == nil { editorError = nil }
    }

    /// Saves the sheet. A weight outside 20 to 400 kg (typed in the app's unit) or unreadable, a future date or a failed write
    /// keep the sheet open with its message.
    public func save() async {
        guard let draft = editor, !isSaving else { return }
        guard let weight = draft.weightKg, BodyService.weightRange.contains(weight) else {
            failEditor(Self.invalidWeightMessage)
            return
        }
        guard draft.date <= environment.now() else {
            failEditor(String(localized: "Choisis une date passée.", bundle: .module))
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            if let id = draft.measurementID {
                guard var measurement = overview?.measurements.first(where: { $0.id == id }) else {
                    throw BodyServiceError.notManual
                }
                measurement.weightKg = weight
                measurement.date = draft.date
                try await environment.body.updateManual(measurement)
            } else {
                try await environment.body.addManual(weightKg: weight, date: draft.date)
            }
        } catch BodyServiceError.invalidWeight {
            failEditor(Self.invalidWeightMessage)
            return
        } catch {
            failEditor(String(localized: "Pulse n'a pas pu enregistrer ta pesée.", bundle: .module))
            return
        }
        editorError = nil
        editor = nil
        await load()
        await onChanged()
    }

    /// The target weight typed in the app's unit: « 75 » or « 165,5 »; an empty field removes the goal. A weight outside 20 to
    /// 400 kg or unreadable, or a failed write, keeps the previous goal and says so. Returns the field text after the write.
    public func commitTarget(_ text: String) async -> String {
        let units = PulseUnits.current
        let stored = overview?.targetWeightKg
        let storedText = ProfileText.goalFieldText(stored, units: units)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The saved weight text, read back as is: nothing is written, so that a goal in pounds does not drift.
        guard trimmed != storedText else { return storedText }
        let kilograms: Double?
        if trimmed.isEmpty {
            kilograms = nil
        } else if let typed = ProfileUnits.typedValue(trimmed), BodyService.weightRange.contains(units.kilograms(displayed: typed)) {
            kilograms = units.kilograms(displayed: typed)
        } else {
            fail(Self.invalidWeightMessage)
            return storedText
        }
        do {
            try await environment.body.setTargetWeight(kilograms)
        } catch {
            fail(String(localized: "Pulse n'a pas pu enregistrer ton objectif.", bundle: .module))
            return storedText
        }
        errorMessage = nil
        await load()
        await onChanged()
        return ProfileText.goalFieldText(overview?.targetWeightKg, units: units)
    }

    /// Deletes a manual entry; an Apple Health measurement stays (Apple Health is what erases it).
    public func delete(_ measurement: BodyMeasurement) async {
        guard measurement.source == .manual else { return }
        do {
            try await environment.body.deleteManual(id: measurement.id)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu supprimer la pesée.", bundle: .module)
            failureCount += 1
            return
        }
        await load()
        await onChanged()
    }

    private func fail(_ message: String) {
        errorMessage = message
        failureCount += 1
    }

    private func failEditor(_ message: String) {
        editorError = message
        editorFailureCount += 1
    }
}
