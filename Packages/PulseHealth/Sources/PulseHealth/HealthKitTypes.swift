import HealthKit
import PulseDomain

/// La liste unique des types Apple Santé que Pulse lit, et la correspondance avec les signaux de la nuit.
public enum HealthKitTypes {
    /// Tout ce que Pulse lit : nuits, VFC, fréquences cardiaques, VO2 max (pour l'âge de forme), entraînements (avec la distance
    /// et le tracé des courses, pour leur meilleur segment), mensurations et caractéristiques du profil.
    public static var read: Set<HKObjectType> {
        [
            HKCategoryType(.sleepAnalysis),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRate),
            HKQuantityType(.vo2Max),
            HKWorkoutType.workoutType(),
            HKQuantityType(.distanceWalkingRunning),
            HKSeriesType.workoutRoute(),
            HKQuantityType(.bodyMass),
            HKQuantityType(.bodyFatPercentage),
            HKQuantityType(.height),
            HKCharacteristicType(.dateOfBirth),
            HKCharacteristicType(.biologicalSex)
        ]
    }

    public static func sampleType(for signal: NightSignal) -> HKSampleType {
        switch signal {
        case .sdnn: HKQuantityType(.heartRateVariabilitySDNN)
        case .restingHeartRate: HKQuantityType(.restingHeartRate)
        case .heartRate: HKQuantityType(.heartRate)
        case .sleep: HKCategoryType(.sleepAnalysis)
        }
    }

    /// Les types dont un nouvel échantillon doit déclencher une lecture : VFC, FC au repos et sommeil. Pas la fréquence cardiaque
    /// brute, écrite plusieurs fois par heure : elle est lue avec les autres signaux.
    public static var observed: [HKSampleType] {
        NightSignal.observed.map(sampleType(for:))
    }
}
