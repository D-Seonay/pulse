import Foundation
import PulseDomain
import PulseRecoveryEngine

extension TodayModel {
    /// Relit le journal d'hier soir ; passé minuit, la carte passe au soir suivant.
    func refreshJournal() async {
        guard let journal, let service = environment.journal else { return }
        await journal.load(day: service.lastEvening())
        await refreshLastEveningImpacts()
    }

    /// Relit ce que la soirée d'hier change d'habitude au lendemain ; une lecture qui échoue laisse la section vide.
    func refreshLastEveningImpacts() async {
        guard let service = environment.journal else { return }
        do {
            lastEveningImpacts = try await service.lastEveningImpacts()
        } catch {
            lastEveningImpacts = []
        }
    }

    /// Le carnet, créé à l'ouverture : il garde ses pages tant qu'il reste poussé. `nil` sans journal.
    func makeCarnet() -> CarnetModel? {
        guard let service = environment.journal else { return nil }
        let directory = currentDirectory
        let carnet = CarnetModel(service: service, calendar: environment.calendar) { reference in
            SessionPlanLine.name(of: reference, directory: directory)
        }
        return carnet
    }
}
