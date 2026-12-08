import Foundation
import HealthKit
import PulseDomain

/// Le flux menstruel, lu à la demande pour « Tenir compte de mon cycle » (#243) : ni cache ni ancre. Aucune valeur lue n'est
/// journalisée.
extension HealthKitReader: HealthCycleSource {
    /// Le seul type demandé quand le réglage s'allume. Il n'est pas dans `HealthKitTypes.read` : la demande d'accès de
    /// l'onboarding ne le montre pas, il reste coupé par défaut.
    static var cycleTypes: Set<HKObjectType> {
        [HKCategoryType(.menstrualFlow)]
    }

    public func requestMenstrualFlowAuthorization() async throws {
        try await store.requestAuthorization(toShare: [], read: Self.cycleTypes)
    }

    public func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] {
        let dates = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.menstrualFlow), predicate: dates)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        return try await descriptor.result(for: store)
            .filter { $0.value != HKCategoryValueVaginalBleeding.none.rawValue }
            .map(\.startDate)
    }
}
