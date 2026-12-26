import Foundation
import PulseDomain

extension ActivityType {
    /// « Pilates », « Golf », « Natation »: the name shown in the picker, and the default title of a logged activity.
    public var localizedName: String {
        switch self {
        case .pilates: String(localized: "Pilates", bundle: .module)
        case .yoga: String(localized: "Yoga", bundle: .module)
        case .golf: String(localized: "Golf", bundle: .module)
        case .swimming: String(localized: "Natation", bundle: .module)
        case .tennis: String(localized: "Tennis", bundle: .module)
        case .padel: String(localized: "Padel", bundle: .module)
        case .badminton: String(localized: "Badminton", bundle: .module)
        case .squash: String(localized: "Squash", bundle: .module)
        case .tableTennis: String(localized: "Tennis de table", bundle: .module)
        case .football: String(localized: "Football", bundle: .module)
        case .basketball: String(localized: "Basket", bundle: .module)
        case .volleyball: String(localized: "Volley", bundle: .module)
        case .handball: String(localized: "Handball", bundle: .module)
        case .rugby: String(localized: "Rugby", bundle: .module)
        case .boxing: String(localized: "Boxe", bundle: .module)
        case .martialArts: String(localized: "Arts martiaux", bundle: .module)
        case .climbing: String(localized: "Escalade", bundle: .module)
        case .dance: String(localized: "Danse", bundle: .module)
        case .hiking: String(localized: "Randonnée", bundle: .module)
        case .walking: String(localized: "Marche", bundle: .module)
        case .skiing: String(localized: "Ski", bundle: .module)
        case .surfing: String(localized: "Surf", bundle: .module)
        case .hiit: String(localized: "HIIT", bundle: .module)
        case .other: String(localized: "Autre activité", bundle: .module)
        }
    }

    /// The SF Symbol of the activity.
    public var systemImage: String {
        switch self {
        case .pilates: "figure.pilates"
        case .yoga: "figure.yoga"
        case .golf: "figure.golf"
        case .swimming: "figure.pool.swim"
        case .tennis: "figure.tennis"
        case .padel: "figure.racquetball"
        case .badminton: "figure.badminton"
        case .squash: "figure.squash"
        case .tableTennis: "figure.table.tennis"
        case .football: "figure.soccer"
        case .basketball: "figure.basketball"
        case .volleyball: "figure.volleyball"
        case .handball: "figure.handball"
        case .rugby: "figure.rugby"
        case .boxing: "figure.boxing"
        case .martialArts: "figure.martial.arts"
        case .climbing: "figure.climbing"
        case .dance: "figure.socialdance"
        case .hiking: "figure.hiking"
        case .walking: "figure.walk"
        case .skiing: "figure.skiing.downhill"
        case .surfing: "figure.surfing"
        case .hiit: "figure.highintensity.intervaltraining"
        case .other: "figure.mixed.cardio"
        }
    }

    /// The picker order: the activities of `sessions` from the most recently done, then the others in catalog order, « Autre
    /// activité » always last.
    public static func pickerOrder(recent sessions: [WorkoutSession]) -> [ActivityType] {
        var seen = Set<ActivityType>()
        let recent = sessions.filter { $0.kind == .activity }.sorted { $0.startedAt > $1.startedAt }
            .compactMap(\.activityType).filter { $0 != .other && seen.insert($0).inserted }
        return recent + allCases.filter { !seen.contains($0) && $0 != .other } + [.other]
    }
}

extension WorkoutSession {
    /// The SF Symbol of a session: the activity's, otherwise its discipline's.
    public var systemImage: String {
        switch kind {
        case .strength: "dumbbell.fill"
        case .run: "figure.run"
        case .ride: "figure.outdoor.cycle"
        case .activity: (activityType ?? .other).systemImage
        }
    }
}
