import Foundation
import HealthKit
import PulseDomain

/// Menstrual flow, read on demand for « Tenir compte de mon cycle » (#243): no cache and no anchor. No value read is
/// logged.
extension HealthKitReader: HealthCycleSource {
    /// The only type requested when the setting is turned on. It is not in `HealthKitTypes.read`: the onboarding access
    /// request does not show it, it stays off by default.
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
