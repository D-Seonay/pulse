import Foundation
import PulseDomain
import PulseServices

extension AppDependencies {
    /// Writing sessions to Apple Health; `nil` without a writer in the wiring. It rereads the entered weigh-ins for the
    /// day's mass.
    static func healthExporter(_ wiring: Wiring, _ workouts: any WorkoutRepository, _ profiles: any ProfileRepository,
                               _ measurements: any BodyMeasurementRepository) -> HealthWorkoutExporter? {
        wiring.healthWriter.map {
            HealthWorkoutExporter(writer: $0, workouts: workouts, profiles: profiles, measurements: measurements,
                                  calendar: wiring.calendar)
        }
    }
}
