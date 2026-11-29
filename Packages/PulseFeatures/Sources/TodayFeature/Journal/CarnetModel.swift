import Foundation
import Observation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Le carnet (issue #140) : les jours non vides, du plus récent au plus ancien, lus par pages de 30 jours, et ce que chaque tag
/// change au lendemain (issue #141).
@MainActor
@Observable
final class CarnetModel {
    /// Après ce nombre de pages vides d'affilée, le carnet arrête de proposer les jours d'avant.
    static let emptyPagesBeforeEnd = 3

    private(set) var days: [CarnetDay] = []
    private(set) var impacts: [TagImpact] = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Change à chaque échec : l'annonce se répète même au texte identique.
    private(set) var failureCount = 0

    @ObservationIgnored let service: JournalService
    @ObservationIgnored let calendar: Calendar
    /// Le nom d'un exercice, pour les notes par exercice de la fiche d'un jour.
    @ObservationIgnored let exerciseName: (ExerciseReference) -> String
    /// Le début de la plus ancienne page lue : la suivante finit là.
    @ObservationIgnored private var oldestStart: Date?
    @ObservationIgnored private var emptyPagesInARow = 0
    @ObservationIgnored private var pageCount = 0
    /// Une relecture demandée pendant une lecture : elle repart à la fin de celle-ci.
    @ObservationIgnored private var needsReload = false

    init(service: JournalService, calendar: Calendar, exerciseName: @escaping (ExerciseReference) -> String) {
        self.service = service
        self.calendar = calendar
        self.exerciseName = exerciseName
    }

    var canLoadMore: Bool {
        hasLoaded && emptyPagesInARow < Self.emptyPagesBeforeEnd
    }

    /// Lit la première page et les écarts ; un appel pendant une lecture est ignoré.
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            async let page = service.carnet()
            async let impacts = service.impacts()
            let first = try await page
            days = first.days
            oldestStart = first.from
            pageCount = 1
            emptyPagesInARow = first.days.isEmpty ? 1 : 0
            self.impacts = try await impacts
            errorMessage = nil
        } catch {
            fail()
        }
        hasLoaded = true
    }

    /// Ajoute la page d'avant la plus ancienne lue.
    func loadMore() async {
        guard canLoadMore, !isLoading, let end = oldestStart else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await service.carnet(endingBefore: end)
            days += page.days
            oldestStart = page.from
            pageCount += 1
            emptyPagesInARow = page.days.isEmpty ? emptyPagesInARow + 1 : 0
            errorMessage = nil
        } catch {
            fail()
        }
    }

    /// Relit d'un coup toutes les pages déjà affichées, et les écarts : après une modification du journal.
    func reload() async {
        guard hasLoaded else { return }
        needsReload = true
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        while needsReload {
            needsReload = false
            do {
                async let page = service.carnet(days: JournalService.pageDays * max(1, pageCount))
                async let impacts = service.impacts()
                days = try await page.days
                self.impacts = try await impacts
                errorMessage = nil
            } catch {
                fail()
            }
        }
    }

    /// L'éditeur du soir de `day`, qui relit le carnet après chaque enregistrement.
    func editor(for day: Date) -> JournalEditorModel {
        let editor = JournalEditorModel(service: service, day: day)
        editor.onSaved = { [weak self] in
            Task { await self?.reload() }
        }
        return editor
    }

    /// Le jour affiché pour `day`, s'il y en a un.
    func day(_ day: Date) -> CarnetDay? {
        days.first { $0.day == day }
    }

    private func fail() {
        errorMessage = String(localized: "Pulse n'a pas pu lire ton carnet.", bundle: .module)
        failureCount += 1
    }
}
