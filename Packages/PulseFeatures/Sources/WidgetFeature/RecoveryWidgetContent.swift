import Foundation
import PulseDesignSystem
import PulseDomain

/// What the widget writes, computed once for all its sizes: Home Screen, Lock Screen, VoiceOver.
public struct RecoveryWidgetContent: Sendable, Equatable {
    public static let kind = "RecoveryWidget"

    public static var displayName: String {
        String(localized: "Récupération", bundle: .module)
    }

    public static var summary: String {
        String(localized: "Ton score du matin et ta séance du jour.", bundle: .module)
    }

    /// `nil` until today's score is ready.
    public var score: Int?
    public var category: RecoveryCategory?
    /// The category name, followed by « · estimé » when the score is; never carried by color alone.
    public var categoryText: String
    /// Today's session, on one line; `nil` when there is no score.
    public var footer: String?
    /// One line for the inline Lock Screen widget: « 58 · fatigue modérée ».
    public var inlineText: String
    public var accessibilityLabel: String

    /// The snapshot counts for the day of `date` only: the next morning, yesterday's score does not stay displayed.
    public static func make(snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar) -> RecoveryWidgetContent {
        guard let snapshot, calendar.isDate(snapshot.day, inSameDayAs: date) else { return notReady }
        let name = snapshot.category.localizedName
        let footer = footer(for: snapshot)
        var spoken = [String(localized: "Récupération \(snapshot.score) sur 100", bundle: .module), name.lowercased()]
        if snapshot.isEstimated { spoken.append(String(localized: "estimé", bundle: .module)) }
        spoken.append(footer.lowercased())
        return RecoveryWidgetContent(
            score: snapshot.score, category: snapshot.category,
            categoryText: snapshot.isEstimated ? String(localized: "\(name) · estimé", bundle: .module) : name,
            footer: footer,
            inlineText: String(localized: "\(snapshot.score) · \(name.lowercased())", bundle: .module),
            accessibilityLabel: spoken.joined(separator: ", "))
    }

    /// An example, for the widget gallery and the placeholder before the first load.
    public static func sample(at date: Date, calendar: Calendar) -> RecoveryWidgetContent {
        let snapshot = WidgetSnapshot(day: date, score: 58, category: .moderateFatigue, isEstimated: false,
                                      sessionTitle: "Push", isLightened: true)
        return make(snapshot: snapshot, at: date, calendar: calendar)
    }

    private static var notReady: RecoveryWidgetContent {
        let text = String(localized: "Score pas encore prêt", bundle: .module)
        return RecoveryWidgetContent(score: nil, category: nil, categoryText: text, footer: nil, inlineText: text,
                                     accessibilityLabel: String(localized: "Récupération : score pas encore prêt", bundle: .module))
    }

    private static func footer(for snapshot: WidgetSnapshot) -> String {
        guard snapshot.sessionTitle != nil else { return String(localized: "Pas de séance aujourd'hui", bundle: .module) }
        return snapshot.isLightened ? String(localized: "Séance allégée", bundle: .module)
            : String(localized: "Séance normale", bundle: .module)
    }
}
