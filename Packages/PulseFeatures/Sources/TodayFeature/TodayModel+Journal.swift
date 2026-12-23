import Foundation
import PulseDomain
import PulseRecoveryEngine

extension TodayModel {
    /// Reloads last evening's journal; past midnight, the card moves on to the next evening.
    func refreshJournal() async {
        guard let journal, let service = environment.journal else { return }
        await journal.load(day: service.lastEvening())
        await refreshLastEveningImpacts()
    }

    /// Reloads what yesterday evening changes in habits the next day; a read that fails leaves the section empty.
    func refreshLastEveningImpacts() async {
        guard let service = environment.journal else { return }
        do {
            lastEveningImpacts = try await service.lastEveningImpacts()
        } catch {
            lastEveningImpacts = []
        }
    }

    /// The log, created when opened: it keeps its pages as long as it stays pushed. `nil` without a journal.
    func makeCarnet() -> CarnetModel? {
        guard let service = environment.journal else { return nil }
        let directory = currentDirectory
        let carnet = CarnetModel(service: service, calendar: environment.calendar) { reference in
            SessionPlanLine.name(of: reference, directory: directory)
        }
        return carnet
    }
}
