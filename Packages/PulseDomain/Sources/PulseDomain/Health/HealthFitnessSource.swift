import Foundation

/// Lecture de la VO2 max d'Apple Santé, pour l'âge de forme. Implémenté par `PulseHealth` ; à part de `HealthSampleSource` :
/// la VO2 max est lue à la demande, sans cache ni ancre.
public protocol HealthFitnessSource: Sendable {
    /// Vrai tant que la lecture de la VO2 max n'a jamais été demandée sur cet appareil : une installation d'avant l'âge de forme
    /// a demandé les autres types, pas celui-ci. HealthKit ne dit jamais si la lecture est accordée.
    func needsVO2MaxAuthorization() async -> Bool

    /// Les mesures de VO2 max entre `from` et `to`, en mL/kg/min, datées de leur fin. Vide sans mesure ou si la lecture est refusée.
    func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample]
}
