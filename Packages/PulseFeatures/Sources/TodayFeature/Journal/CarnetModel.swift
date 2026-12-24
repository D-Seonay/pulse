import Foundation
import Observation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The log (issue #140): the non-empty days, from newest to oldest, read in pages of 30 days, and what each tag changes the
/// next day (issue #141).
@MainActor
@Observable
final class CarnetModel {
    /// After this number of empty pages in a row, the log stops offering the earlier days.
    static let emptyPagesBeforeEnd = 3

    private(set) var days: [CarnetDay] = []
    private(set) var impacts: [TagImpact] = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Changes on every failure: the announcement repeats even with identical text.
    private(set) var failureCount = 0

    @ObservationIgnored let service: JournalService
    @ObservationIgnored let calendar: Calendar
    /// An exercise's name, for the per-exercise notes of a day's detail screen.
    @ObservationIgnored let exerciseName: (ExerciseReference) -> String
    /// The start of the oldest page read: the next one ends there.
    @ObservationIgnored private var oldestStart: Date?
    @ObservationIgnored private var emptyPagesInARow = 0
    @ObservationIgnored private var pageCount = 0
    /// A reload requested during a read: it restarts at the end of that read.
    @ObservationIgnored private var needsReload = false

    init(service: JournalService, calendar: Calendar, exerciseName: @escaping (ExerciseReference) -> String) {
        self.service = service
        self.calendar = calendar
        self.exerciseName = exerciseName
    }

    var canLoadMore: Bool {
        hasLoaded && emptyPagesInARow < Self.emptyPagesBeforeEnd
    }

    /// Reads the first page and the gaps; a call during a read is ignored.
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

    /// Adds the page before the oldest one read.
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

    /// Reads all the pages already shown again at once, and the gaps: after a journal edit.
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

    /// The evening editor of `day`, which reads the log again after each save.
    func editor(for day: Date) -> JournalEditorModel {
        let editor = JournalEditorModel(service: service, day: day)
        editor.onSaved = { [weak self] in
            Task { await self?.reload() }
        }
        return editor
    }

    /// The day shown for `day`, if there is one.
    func day(_ day: Date) -> CarnetDay? {
        days.first { $0.day == day }
    }

    private func fail() {
        errorMessage = String(localized: "Pulse n'a pas pu lire ton carnet.", bundle: .module)
        failureCount += 1
    }
}
