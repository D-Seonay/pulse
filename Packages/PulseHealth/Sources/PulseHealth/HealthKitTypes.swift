import HealthKit
import PulseDomain

/// The single list of Apple Health types that Pulse reads, and the mapping with the night signals.
public enum HealthKitTypes {
    /// Everything Pulse reads: nights, HRV, heart rates, VO2 max (for the fitness age), workouts (with the distance
    /// and route of runs, for their best segment), body measurements and profile characteristics.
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

    /// The types whose new sample must trigger a read: HRV, resting heart rate and sleep. Not the raw heart rate,
    /// written several times an hour: it is read with the other signals.
    public static var observed: [HKSampleType] {
        NightSignal.observed.map(sampleType(for:))
    }
}
