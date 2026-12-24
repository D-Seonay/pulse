import Foundation
import PulseDesignSystem
import PulseDomain

/// The data shown by the small Load widget (ACWR): ratio, training zone and linear gauge.
public struct LoadWidgetContent: Sendable, Equatable {
    public static let kind = "LoadWidget"

    public static var displayName: String {
        String(localized: "Charge", bundle: .module)
    }

    public static var summary: String {
        String(localized: "Ton ratio de charge aiguë sur chronique (ACWR).", bundle: .module)
    }

    public var ratio: Double
    public var ratioText: String
    public var zoneText: String
    public var isOptimal: Bool
    /// The ratio zone, which colors its text; `nil` when there is no ratio.
    public var zone: WidgetLoadZone?
    public var accessibilityLabel: String

    /// True when there is a real ratio to place: without one, the gauges draw no marker and no arc.
    public var hasRatio: Bool {
        zone != nil
    }

    public init(
        ratio: Double,
        ratioText: String,
        zoneText: String,
        isOptimal: Bool,
        zone: WidgetLoadZone? = nil,
        accessibilityLabel: String
    ) {
        self.ratio = ratio
        self.ratioText = ratioText
        self.zoneText = zoneText
        self.isOptimal = isOptimal
        self.zone = zone
        self.accessibilityLabel = accessibilityLabel
    }

    /// The ratio from today's snapshot. With no snapshot for today or without 28 days of history, the widget says so.
    public static func make(snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar) -> LoadWidgetContent {
        guard let snapshot, calendar.isDate(snapshot.day, inSameDayAs: date) else { return notReady }
        guard let ratio = snapshot.loadRatio else {
            let text = String(localized: "Après 28 jours", bundle: .module)
            return LoadWidgetContent(ratio: 1, ratioText: PulseFormat.dash, zoneText: text, isOptimal: false,
                                     accessibilityLabel: String(localized: "Charge d'entraînement disponible après 28 jours",
                                                                bundle: .module))
        }
        let ratioText = WidgetPlanningText.ratio(ratio)
        let zone = WidgetPlanningText.zone(of: ratio)
        return LoadWidgetContent(ratio: ratio, ratioText: ratioText, zoneText: zone.text, isOptimal: zone.isOptimal, zone: zone,
                                 accessibilityLabel: String(localized: "Charge d'entraînement \(ratioText), \(zone.text)",
                                                            bundle: .module))
    }

    /// No snapshot for today yet: no invented ratio, an invitation to open the app.
    static var notReady: LoadWidgetContent {
        let spoken = String(localized: "Charge d'entraînement pas encore prête. Ouvre Pulse pour la mettre à jour", bundle: .module)
        return LoadWidgetContent(ratio: 1, ratioText: PulseFormat.dash, zoneText: WidgetPlanningText.openToUpdate,
                                 isOptimal: false, accessibilityLabel: spoken)
    }

    /// An example, for the widget gallery and the placeholder before the first load.
    public static func sample(at date: Date, calendar: Calendar) -> LoadWidgetContent {
        let ratio = 1.12
        let ratioString = "1,12"
        let zone = String(localized: "Zone optimale", bundle: .module)
        let label = String(localized: "Charge d'entraînement \(ratioString), \(zone)", bundle: .module)
        return LoadWidgetContent(
            ratio: ratio,
            ratioText: ratioString,
            zoneText: zone,
            isOptimal: true,
            zone: .optimal,
            accessibilityLabel: label
        )
    }
}
