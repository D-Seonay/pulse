import Foundation
import PulseDomain

/// Erreur de chargement du contenu embarqué.
public enum ContentError: Error, Equatable {
    case missingResource(String)
    case decoding(file: String, detail: String)
}

/// Le contenu embarqué : exercices et modèles de programme, chargés une fois depuis le bundle (spec M2 §4.5).
public struct ContentLibrary: Sendable {
    public let contentVersion: String
    public let exercises: [Exercise]
    public let programTemplates: [ProgramTemplate]
    /// Noms d'exercices Hevy (repliés par `SearchText.fold`) vers un identifiant du contenu.
    public let hevyNames: [String: String]
    /// Les illustrations des exercices (#183), partagées entre exercices du même mouvement.
    public let illustrations: [ExerciseIllustration]
    private let exercisesByID: [String: Exercise]
    private let templatesByID: [String: ProgramTemplate]
    private let illustrationsByID: [String: ExerciseIllustration]

    public init(catalog: ExerciseCatalog, templates: [ProgramTemplate], hevyNames: [String: String] = [:],
                illustrations: [ExerciseIllustration] = []) {
        contentVersion = catalog.contentVersion
        exercises = catalog.exercises
        programTemplates = templates
        self.illustrations = illustrations
        exercisesByID = Dictionary(catalog.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        templatesByID = Dictionary(templates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        illustrationsByID = Dictionary(illustrations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.hevyNames = Dictionary(hevyNames.map { (SearchText.fold($0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
    }

    /// Les exercices non retirés.
    public var activeExercises: [Exercise] {
        exercises.filter { !$0.retired }
    }

    public func exercise(id: String) -> Exercise? {
        exercisesByID[id]
    }

    public func programTemplate(id: String) -> ProgramTemplate? {
        templatesByID[id]
    }

    public func illustration(id: String) -> ExerciseIllustration? {
        illustrationsByID[id]
    }

    /// L'illustration de l'exercice, ou `nil` quand il n'en a pas (l'écran se replie alors sur le symbole du mouvement).
    public func illustration(for exercise: Exercise) -> ExerciseIllustration? {
        exercise.illustration.flatMap(illustration(id:))
    }

    /// L'illustration d'un exercice du contenu, par son identifiant.
    public func illustration(forExerciseID id: String) -> ExerciseIllustration? {
        exercise(id: id).flatMap(illustration(for:))
    }

    /// L'identifiant du contenu associé à un nom d'exercice Hevy, sans tenir compte de la casse, des accents ni de la ponctuation.
    public func exerciseID(forHevyName name: String) -> String? {
        hevyNames[SearchText.fold(name)]
    }

    /// Le bundle de ressources du package (pour les tests).
    public static var resourceBundle: Bundle { .module }

    /// Le contenu du bundle ; un contenu invalide est fatal (les tests de validation l'empêchent d'arriver là).
    public static let bundled: ContentLibrary = {
        do {
            return try load(from: resourceBundle)
        } catch {
            fatalError("Contenu Pulse invalide : \(error)")
        }
    }()

    /// Lit `exercises.json`, `hevy-exercises.json`, `exercise-illustrations.json`, `programs.json`, puis `Programs/<id>.json`
    /// pour chaque identifiant listé.
    public static func load(from bundle: Bundle) throws -> ContentLibrary {
        let catalog: ExerciseCatalog = try decode("exercises", from: bundle)
        let index: ProgramIndex = try decode("programs", from: bundle)
        let templates = try index.programs.map { id -> ProgramTemplate in try decode(id, subdirectory: "Programs", from: bundle) }
        let hevy: HevyNameTable = try decode("hevy-exercises", from: bundle)
        let illustrations: IllustrationCatalog = try decode("exercise-illustrations", from: bundle)
        return ContentLibrary(catalog: catalog, templates: templates, hevyNames: hevy.names, illustrations: illustrations.illustrations)
    }

    private struct HevyNameTable: Decodable {
        var schemaVersion: Int
        var names: [String: String]
    }

    private struct ProgramIndex: Decodable {
        var schemaVersion: Int
        var programs: [String]
    }

    private static func decode<T: Decodable>(_ name: String, subdirectory: String? = nil, from bundle: Bundle) throws -> T {
        let file = (subdirectory.map { "\($0)/" } ?? "") + "\(name).json"
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: subdirectory)
            ?? bundle.url(forResource: name, withExtension: "json") else {
            throw ContentError.missingResource(file)
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
        } catch {
            throw ContentError.decoding(file: file, detail: String(describing: error))
        }
    }
}
