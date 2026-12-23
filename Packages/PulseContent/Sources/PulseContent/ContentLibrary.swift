import Foundation
import PulseDomain

/// Error while loading the bundled content.
public enum ContentError: Error, Equatable {
    case missingResource(String)
    case decoding(file: String, detail: String)
}

/// The bundled content: exercises and program templates, loaded once from the bundle (spec M2 §4.5).
public struct ContentLibrary: Sendable {
    public let contentVersion: String
    public let exercises: [Exercise]
    public let programTemplates: [ProgramTemplate]
    /// Hevy exercise names (folded by `SearchText.fold`) mapped to a content identifier.
    public let hevyNames: [String: String]
    /// The exercise illustrations (#183), shared between exercises of the same movement.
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

    /// The exercises that are not retired.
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

    /// The exercise's illustration, or `nil` when it has none (the screen then falls back on the movement symbol).
    public func illustration(for exercise: Exercise) -> ExerciseIllustration? {
        exercise.illustration.flatMap(illustration(id:))
    }

    /// The illustration of a content exercise, by its identifier.
    public func illustration(forExerciseID id: String) -> ExerciseIllustration? {
        exercise(id: id).flatMap(illustration(for:))
    }

    /// The content identifier matching a Hevy exercise name, ignoring case, accents and punctuation.
    public func exerciseID(forHevyName name: String) -> String? {
        hevyNames[SearchText.fold(name)]
    }

    /// The package's resource bundle (for tests).
    public static var resourceBundle: Bundle { .module }

    /// The bundle content; invalid content is fatal (the validation tests keep it from getting here).
    public static let bundled: ContentLibrary = {
        do {
            return try load(from: resourceBundle)
        } catch {
            fatalError("Contenu Pulse invalide : \(error)")
        }
    }()

    /// Reads `exercises.json`, `hevy-exercises.json`, `programs.json`, then `Programs/<id>.json` for each listed identifier, and
    /// the illustrations, which are optional.
    public static func load(from bundle: Bundle) throws -> ContentLibrary {
        let catalog: ExerciseCatalog = try decode("exercises", from: bundle)
        let index: ProgramIndex = try decode("programs", from: bundle)
        let templates = try index.programs.map { id -> ProgramTemplate in try decode(id, subdirectory: "Programs", from: bundle) }
        let hevy: HevyNameTable = try decode("hevy-exercises", from: bundle)
        return ContentLibrary(catalog: catalog, templates: templates, hevyNames: hevy.names, illustrations: loadIllustrations(from: bundle))
    }

    /// The bundle's illustrations (#183). They are only decoration: a missing or unreadable file is logged and yields zero
    /// illustrations (screens fall back on the movement symbol) instead of blocking launch. The validator, for its part,
    /// reports each orphan reference, so the tests fail.
    public static func loadIllustrations(from bundle: Bundle) -> [ExerciseIllustration] {
        guard let url = bundle.url(forResource: "exercise-illustrations", withExtension: "json") else {
            log.error("exercise-illustrations.json absent du bundle : aucune illustration")
            return []
        }
        do {
            return decodeIllustrations(try Data(contentsOf: url))
        } catch {
            log.failure("Lecture de exercise-illustrations.json", error)
            return []
        }
    }

    /// The illustrations of an `exercise-illustrations.json`; none if the file does not decode.
    public static func decodeIllustrations(_ data: Data) -> [ExerciseIllustration] {
        do {
            return try JSONDecoder().decode(IllustrationCatalog.self, from: data).illustrations
        } catch {
            log.failure("Décodage de exercise-illustrations.json", error)
            return []
        }
    }

    private static let log = PulseLog.logger("content")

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
