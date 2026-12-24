import Foundation

public enum SupplementForm: String, Sendable, Codable, CaseIterable {
    case powder
    case capsule
    case tablet
    case liquid
}

public enum DoseUnit: String, Sendable, Codable, CaseIterable {
    case gram = "g"
    case mg
    /// Microgram, for vitamin D (M5). Raw value in ASCII: the store and the export keep it as is.
    case microgram = "mcg"
    case iu
    case ml
    case serving
}

public enum SupplementTiming: String, Sendable, Codable, CaseIterable {
    case fixedTime
    case beforeWorkout
    case afterWorkout
    case bedtime
}

public enum SupplementDays: String, Sendable, Codable, CaseIterable {
    case everyDay
    case trainingDays
    case custom
}

/// A user's supplement (V1 spec §5.3, M2 spec fields §5.3). Never a recommended dose: the dose is the user's own, or the
/// computation of their own ratio per kilo (#182, `doseMode`).
public struct Supplement: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    public var form: SupplementForm
    public var dose: Double
    public var unit: DoseUnit
    /// The ratio per kilo of bodyweight the user entered (#182); `nil` for a fixed dose. `dose` then keeps the last computed dose,
    /// read back when no weight is known. Optional: an earlier export reads back as a fixed dose.
    public var dosePerKg: Double?
    public var timing: SupplementTiming
    public var timeOfDayMinutes: Int?
    public var days: SupplementDays
    public var customWeekdays: [Weekday]
    public var stockDoses: Double?
    public var lowStockThreshold: Double?
    public var reminderEnabled: Bool
    public var healthKitType: String?
    public var isArchived: Bool
    public var order: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, form: SupplementForm, dose: Double, unit: DoseUnit, dosePerKg: Double? = nil,
                timing: SupplementTiming, timeOfDayMinutes: Int? = nil, days: SupplementDays, customWeekdays: [Weekday] = [],
                stockDoses: Double? = nil, lowStockThreshold: Double? = nil, reminderEnabled: Bool = false, healthKitType: String? = nil,
                isArchived: Bool = false, order: Int, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.name = name
        self.form = form
        self.dose = dose
        self.unit = unit
        self.dosePerKg = dosePerKg
        self.timing = timing
        self.timeOfDayMinutes = timeOfDayMinutes
        self.days = days
        self.customWeekdays = customWeekdays
        self.stockDoses = stockDoses
        self.lowStockThreshold = lowStockThreshold
        self.reminderEnabled = reminderEnabled
        self.healthKitType = healthKitType
        self.isArchived = isArchived
        self.order = order
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
