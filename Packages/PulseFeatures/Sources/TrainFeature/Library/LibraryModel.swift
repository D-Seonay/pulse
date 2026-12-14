import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

/// Ce que fait un toucher dans la bibliothèque.
public enum LibraryMode: Equatable, Sendable {
    /// Consultation : toucher une ligne ouvre la fiche.
    case browse
    /// Choix : toucher une ligne la (dé)sélectionne ; `multiple` autorise plusieurs exercices.
    case pick(multiple: Bool)
}

/// La bibliothèque d'exercices : le contenu non retiré et les exercices perso non archivés, recherchés et filtrés (spec M4 §10.1).
@MainActor
@Observable
public final class LibraryModel {
    /// Un exercice est « récent » quand il a été fait durant les 30 derniers jours.
    private static let recentDays = 30

    public let mode: LibraryMode
    /// Les exercices cachés de la liste : en séance, ceux déjà faits ou remplacés, qu'un remplacement ne doit pas reproposer.
    public let excluded: Set<ExerciseReference>
    public var query = ""
    /// Groupe musculaire, muscle précis, matériels, type, un côté à la fois, favoris seulement.
    public var filter = ExerciseFilter()
    public private(set) var errorMessage: String?
    /// Les exercices choisis, dans l'ordre des touches.
    private var selectionOrder: [ExerciseReference] = []
    private var exercises: [ExerciseInfo] { didSet { searchCache = nil } }
    private var recent: [ExerciseReference] = [] { didSet { searchCache = nil } }
    private var recentSet: Set<ExerciseReference> = []
    private var oneRepMaxes: [ExerciseReference: Double] = [:]
    private var favorites: Set<ExerciseReference> = [] { didSet { searchCache = nil } }

    @ObservationIgnored private let environment: TrainEnvironment
    /// Le dernier calcul de la recherche, rendu tant que le texte et les filtres n'ont pas changé ; une relecture des exercices,
    /// des récents ou des favoris l'oublie. La liste, la feuille de filtres et le compte sans filtres le partagent au lieu de
    /// relancer la recherche (et sa recherche approchée) à chaque rendu.
    @ObservationIgnored private var searchCache: SearchCache?
    /// Le nombre de recherches lancées, pour les tests.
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

    /// La recherche et les filtres appliqués : avec une recherche, les plus pertinents d'abord ; sinon les favoris, puis les
    /// récents, puis l'ordre alphabétique.
    public var outcome: ExerciseSearchOutcome {
        // Chaque entrée est lue même quand le calcul gardé sert : l'écran reste abonné à ce qui le change.
        let (query, filter, exercises, recent, favorites) = (query, filter, exercises, recent, favorites)
        if let searchCache, searchCache.query == query, searchCache.filter == filter { return searchCache.outcome }
        searchCount += 1
        let outcome = ExerciseBrowser.search(exercises, query: query, filter: filter, recent: recent, favorites: favorites)
        searchCache = SearchCache(query: query, filter: filter, outcome: outcome)
        return outcome
    }

    /// Les exercices de `outcome`.
    public var results: [ExerciseInfo] {
        outcome.exercises
    }

    /// Vrai quand une recherche est tapée : la liste est alors rangée par pertinence, sans sections.
    public var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Combien d'exercices répondraient à la recherche sans les filtres : la piste donnée quand les filtres vident la liste.
    public var countWithoutFilters: Int {
        let filtered = outcome
        if filter.isEmpty { return filtered.exercises.count }
        if let count = searchCache?.countWithoutFilters { return count }
        searchCount += 1
        let count = ExerciseBrowser.search(exercises, query: query, favorites: favorites).exercises.count
        searchCache?.countWithoutFilters = count
        return count
    }

    /// Retire tous les filtres, groupe compris ; la recherche reste.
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

    /// Le 1RM estimé actuel de l'exercice d'après ses records ; `nil` sans record.
    public func oneRepMax(for reference: ExerciseReference) -> Double? {
        oneRepMaxes[reference]
    }

    /// Relit les exercices de l'utilisateur, les séances récentes et les records. Chaque lecture qui échoue laisse l'état précédent
    /// en place et affiche une erreur.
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

    /// Relit les favoris seuls, au retour d'une fiche où l'étoile a pu changer. Un échec garde les favoris affichés.
    public func reloadFavorites() async {
        guard let settings = try? await environment.exerciseSettings.all() else { return }
        favorites = settings.favoriteExercises
    }

    /// Met l'exercice en favori, ou l'en retire, en gardant ses autres réglages. L'étoile change tout de suite ; si l'écriture
    /// échoue, elle revient et une erreur s'affiche.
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

    /// Ajoute l'exercice au choix, ou l'en retire. Sans effet en consultation ; en choix unique, il remplace le précédent.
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

    /// Les exercices choisis, dans l'ordre des touches.
    public func confirm() -> [ExerciseReference] {
        selectionOrder
    }

    /// La fiche d'un exercice de la bibliothèque.
    public func sheet(for reference: ExerciseReference) -> ExerciseSheetModel {
        ExerciseSheetModel(environment: environment, reference: reference)
    }

    /// Le formulaire de création d'un exercice perso, nommé `name` s'il n'est pas vide (la recherche restée sans résultat).
    public func creator(name: String = "") -> CustomExerciseModel {
        CustomExerciseModel(environment: environment, draft: nil, editing: nil, name: name)
    }

    /// Un exercice vient d'être créé : la bibliothèque est relue et, en choix, l'exercice est choisi. Vrai en choix unique, où
    /// il est alors le choix complet à rendre.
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
