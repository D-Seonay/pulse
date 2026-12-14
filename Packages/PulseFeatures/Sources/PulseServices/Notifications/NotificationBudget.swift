import Foundation

/// Combien de notifications chaque type de Pulse peut laisser en attente (#280). iOS en garde au plus 64 par app et ignore les
/// suivantes sans erreur ni journal : la somme des budgets reste sous `ceiling`, quatre de moins que la limite, pour qu'un type
/// ajouté plus tard ne fasse rien sauter sans bruit (`NotificationBudgetTests` refait le compte).
///
/// L'ordre de priorité suit `Kind.allCases` : les notifications à identifiant unique, puis les rappels du matin et du soir, puis
/// les photos de corps ; les compléments passent en dernier et prennent ce qui reste sous le plafond. Dans un type, au-delà du
/// budget, ce sont les plus proches qui restent (`soonest`) : les rappels du jour avant ceux des jours suivants.
public enum NotificationBudget {
    /// La limite d'iOS.
    public static let systemLimit = 64
    /// Le plafond de Pulse, avec une marge sous la limite d'iOS.
    public static let ceiling = 60

    /// Les types de notifications, du plus prioritaire au moins prioritaire.
    public enum Kind: CaseIterable, Sendable {
        /// « Pulse ne peut plus enregistrer », envoyée tout de suite.
        case storageRefusal
        /// La fin du repos : un seul identifiant, chaque repos remplace le précédent.
        case restEnd
        /// Le score du matin, tout de suite ou à l'heure prévue.
        case morningScore
        /// « Course toujours en cours ? ».
        case runForgotten
        /// Le check-in sans montre : aujourd'hui et demain.
        case checkIn
        /// Le coucher : la veille entre minuit et 3 h, puis sept soirs.
        case bedtime
        /// Le bilan de la semaine, répété chaque dimanche.
        case weekReview
        /// Les photos de corps, planifiées trois échéances d'avance.
        case bodyPhoto
        /// Les compléments, un par complément et par jour dû : ce qui reste sous le plafond.
        case supplements
    }

    public static let storageRefusal = 1
    public static let restEnd = 1
    public static let morningScore = 1
    public static let runForgotten = 1
    public static let checkIn = CheckInReminderRule.horizonDays
    public static let bedtime = BedtimeReminderPlanner.horizonEvenings + 1
    public static let weekReview = 1
    public static let bodyPhoto = BodyPhotoReminderPlanner.count
    /// 42 aujourd'hui : trois rappels par jour sur les 14 jours de l'horizon.
    public static let supplements = ceiling - (storageRefusal + restEnd + morningScore + runForgotten + checkIn + bedtime + weekReview
        + bodyPhoto)

    public static func budget(for kind: Kind) -> Int {
        switch kind {
        case .storageRefusal: storageRefusal
        case .restEnd: restEnd
        case .morningScore: morningScore
        case .runForgotten: runForgotten
        case .checkIn: checkIn
        case .bedtime: bedtime
        case .weekReview: weekReview
        case .bodyPhoto: bodyPhoto
        case .supplements: supplements
        }
    }

    /// La somme des budgets : au plus `ceiling`.
    public static var total: Int { Kind.allCases.map(budget(for:)).reduce(0, +) }

    /// Les `budget(for: kind)` éléments qui sonnent le plus tôt, dans l'ordre chronologique.
    public static func soonest<Element>(_ elements: [Element], for kind: Kind, fireDate: (Element) -> Date) -> [Element] {
        Array(elements.sorted { fireDate($0) < fireDate($1) }.prefix(budget(for: kind)))
    }
}
