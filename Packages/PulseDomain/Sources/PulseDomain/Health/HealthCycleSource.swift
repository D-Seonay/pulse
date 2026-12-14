import Foundation

/// Lecture des règles notées dans Apple Santé (flux menstruel), pour le réglage « Tenir compte de mon cycle » (#243).
/// Implémenté par `PulseHealth` ; à part de `HealthSampleSource` : le flux menstruel n'est demandé qu'à qui allume le réglage,
/// et lu à la demande, sans cache ni ancre. Rien de ce qui est lu ne quitte l'iPhone.
public protocol HealthCycleSource: Sendable {
    /// Demande la lecture du flux menstruel seul : la feuille d'iOS ne montre que lui. HealthKit ne dit jamais si elle est
    /// accordée ; l'appel échoue seulement si Apple Santé n'est pas disponible.
    func requestMenstrualFlowAuthorization() async throws

    /// Les jours où des règles sont notées entre `from` et `to` (un flux renseigné, « aucun » exclu), datés du début de chaque
    /// échantillon. Vide sans donnée ou si la lecture est refusée.
    func menstrualFlowDays(from: Date, to: Date) async throws -> [Date]
}
