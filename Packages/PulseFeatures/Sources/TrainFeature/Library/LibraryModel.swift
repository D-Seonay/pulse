import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

/// What a tap does in the library.
public enum LibraryMode: Equatable, Sendable {
    /// Browsing: tapping a row opens the detail screen.
    case browse
    /// Picking: tapping a row (de)selects it; `multiple` allows several exercises.
    case pick(multiple: Bool)
}

/// The exercise library: content not removed and custom exercises not archived, searched and filtered (spec M4 §10.1).
@MainActor
@Observable
public final class LibraryModel {
    /// An exercise is « récent » when it was done during the last 30 days.
    private static let recentDays = 30

    public let mode: LibraryMode
    /// The exercises hidden from the list: in a session, those already done or swapped out, which a replacement must not offer again.
    public let excluded: Set<ExerciseReference>
    public var query = ""
    /// Muscle group, specific muscle, equipment, type, one side at a time, favorites only.
    public var filter = ExerciseFilter()
    public private(set) var errorMessage: String?
    /// The exercises chosen, in the order of the taps.
    private var selectionOrder: [ExerciseReference] = []
    private var exercises: [ExerciseInfo] { didSet { searchCache = nil } }
    private var recent: [ExerciseReference] = [] { didSet { searchCache = nil } }
    private var recentSet: Set<ExerciseReference> = []
    private var oneRepMaxes: [ExerciseReference: Double] = [:]
    private var favorites: Set<ExerciseReference> = [] { didSet { searchCache = nil } }

    @ObservationIgnored private let environment: TrainEnvironment
    /// The last search result, returned as long as the text and the filters have not changed; a reload of the exercises,
    /// recents or favorites forgets it. The list, the filters sheet and the count without filters share it instead of
    /// running the search (and its fuzzy search) again at each render.
    @ObservationIgnored private var searchCache: SearchCache?
    /// The number of searches run, for tests.
    @ObservationIgnored private(set) var searchCount = 0

    private struct SearchCache {
        let query: String
        let filter: ExerciseFilter
        let outcome: ExerciseSearchOutcome
        var countWithoutFilters: Int?
    }

    public init(environment: TrainEnvironment, mode: LibraryMode, excluding excluded: Set<ExerciseReference> = []) {
        self.environment = environment
        self.mode = mode
        self.excluded = excluded
        exercises = ExerciseDirectory(library: environment.library, userExercises: []).active
            .filter { !excluded.contains($0.reference) }
    }

    /// The search and the filters applied: with a search, the most relevant first; otherwise favorites, then
    /// recents, then alphabetical order.
    public var outcome: ExerciseSearchOutcome {
        // Every input is read even when the kept result is used: the screen stays subscribed to what changes it.
        let (query, filter, exercises, recent, favorites) = (query, filter, exercises, recent, favorites)
        if let searchCache, searchCache.query == query, searchCache.filter == filter { return searchCache.outcome }
        searchCount += 1
        let outcome = ExerciseBrowser.search(exercises, query: query, filter: filter, recent: recent, favorites: favorites)
        searchCache = SearchCache(query: query, filter: filter, outcome: outcome)
        return outcome
    }

    /// The exercises of `outcome`.
    public var results: [ExerciseInfo] {
        outcome.exercises
    }

    /// True when a search is typed: the list is then ordered by relevance, without sections.
    public var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// How many exercises would match the search without the filters: the hint given when the filters empty the list.
    public var countWithoutFilters: Int {
        let filtered = outcome
        if filter.isEmpty { return filtered.exercises.count }
        if let count = searchCache?.countWithoutFilters { return count }
        searchCount += 1
        let count = ExerciseBrowser.search(exercises, query: query, favorites: favorites).exercises.count
        searchCache?.countWithoutFilters = count
        return count
    }

    /// Removes all the filters, group included; the search stays.
    public func clearFilters() {
        filter = ExerciseFilter()
    }

    public var selection: Set<ExerciseReference> {
        Set(selectionOrder)
    }

    public func isRecent(_ reference: ExerciseReference) -> Bool {
        recentSet.contains(reference)
    }

    public func isFavorite(_ reference: ExerciseReference) -> Bool {
        favorites.contains(reference)
    }

    /// The current estimated 1RM of the exercise from its records; `nil` without a record.
    public func oneRepMax(for reference: ExerciseReference) -> Double? {
        oneRepMaxes[reference]
    }

    /// Reads the user's exercises, the recent sessions and the records again. Each read that fails leaves the previous state
    /// in place and shows an error.
    public func load() async {
        let userExercises = try? await environment.userExercises.all(includeArchived: false)
        let sessions = try? await environment.workouts.sessions(from: recentStart() ?? .distantPast, to: .distantFuture)
        let records = try? await environment.personalRecords.records(for: nil)
        let settings = try? await environment.exerciseSettings.all()
        if let userExercises {
            exercises = ExerciseDirectory(library: environment.library, userExercises: userExercises).active
                .filter { !excluded.contains($0.reference) }
        }
        if let sessions {
            recent = RecentExercises.references(in: sessions, now: environment.now(), calendar: environment.calendar,
                                                days: Self.recentDays)
            recentSet = Set(recent)
        }
        if let records {
            oneRepMaxes = Dictionary(grouping: records.filter { $0.kind == .estimatedOneRepMax }, by: \.exercise)
                .compactMapValues { $0.map(\.value).max() }
        }
        if let settings {
            favorites = settings.favoriteExercises
        }
        let failed = userExercises == nil || sessions == nil || records == nil || settings == nil
        errorMessage = failed ? String(localized: "Pulse n'a pas pu lire toute la bibliothèque.", bundle: .module) : nil
    }

    /// Reads only the favorites again, on return from a detail screen where the star may have changed. A failure keeps the favorites shown.
    public func reloadFavorites() async {
        guard let settings = try? await environment.exerciseSettings.all() else { return }
        favorites = settings.favoriteExercises
    }

    /// Marks the exercise as a favorite, or removes it, keeping its other settings. The star changes at once; if the write
    /// fails, it goes back and an error is shown.
    public func toggleFavorite(_ reference: ExerciseReference) async {
        let favorite = !favorites.contains(reference)
        setFavorite(favorite, for: reference)
        do {
            try await FavoriteStore(settings: environment.exerciseSettings).save(favorite, for: reference, now: environment.now())
            errorMessage = nil
        } catch {
            setFavorite(!favorite, for: reference)
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer le favori.", bundle: .module)
        }
    }

    private func setFavorite(_ favorite: Bool, for reference: ExerciseReference) {
        if favorite { favorites.insert(reference) } else { favorites.remove(reference) }
    }

    /// Adds the exercise to the choice, or removes it. No effect when browsing; in single choice, it replaces the previous one.
    public func toggle(_ reference: ExerciseReference) {
        guard case .pick(let multiple) = mode else { return }
        if let index = selectionOrder.firstIndex(of: reference) {
            selectionOrder.remove(at: index)
        } else if multiple {
            selectionOrder.append(reference)
        } else {
            selectionOrder = [reference]
        }
    }

    /// The exercises chosen, in the order of the taps.
    public func confirm() -> [ExerciseReference] {
        selectionOrder
    }

    /// The detail screen of a library exercise.
    public func sheet(for reference: ExerciseReference) -> ExerciseSheetModel {
        ExerciseSheetModel(environment: environment, reference: reference)
    }

    /// The creation form of a custom exercise, named `name` if it is not empty (the search left without results).
    public func creator(name: String = "") -> CustomExerciseModel {
        CustomExerciseModel(environment: environment, draft: nil, editing: nil, name: name)
    }

    /// An exercise has just been created: the library is reloaded and, when picking, the exercise is chosen. True in single choice, where
    /// it is then the complete choice to return.
    public func didCreate(_ exercise: UserExercise) async -> Bool {
        await load()
        let reference = ExerciseReference.user(id: exercise.id)
        guard case .pick(let multiple) = mode else { return false }
        if !selectionOrder.contains(reference) { toggle(reference) }
        return !multiple
    }

    private func recentStart() -> Date? {
        environment.calendar.date(byAdding: .day, value: -Self.recentDays, to: environment.now())
    }
}
