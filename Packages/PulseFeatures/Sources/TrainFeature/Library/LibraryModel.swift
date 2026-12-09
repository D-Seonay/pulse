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
    public var query = ""
    /// Groupe musculaire, muscle précis, matériels, type, un côté à la fois, favoris seulement.
    public var filter = ExerciseFilter()
    public private(set) var errorMessage: String?
    /// Les exercices choisis, dans l'ordre des touches.
    private var selectionOrder: [ExerciseReference] = []
    private var exercises: [ExerciseInfo]
    private var recent: [ExerciseReference] = []
    private var recentSet: Set<ExerciseReference> = []
    private var oneRepMaxes: [ExerciseReference: Double] = [:]
    private var favorites: Set<ExerciseReference> = []

    @ObservationIgnored private let environment: TrainEnvironment

    public init(environment: TrainEnvironment, mode: LibraryMode) {
        self.environment = environment
        self.mode = mode
        exercises = ExerciseDirectory(library: environment.library, userExercises: []).active
    }

    /// La recherche et les filtres appliqués : avec une recherche, les plus pertinents d'abord ; sinon les favoris, puis les
    /// récents, puis l'ordre alphabétique.
    public var outcome: ExerciseSearchOutcome {
        ExerciseBrowser.search(exercises, query: query, filter: filter, recent: recent, favorites: favorites)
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
        ExerciseBrowser.search(exercises, query: query, favorites: favorites).exercises.count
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
