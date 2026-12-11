import Foundation
import PulseDomain

/// Les photos de corps : la donnée la plus sensible de l'app, donc ni SwiftData, ni iCloud, ni export général (spec V2b §6).
/// Tout vit dans un dossier dédié, illisible quand l'iPhone est verrouillé (protection `complete`, chaque fichier écrit
/// avec `.completeFileProtection`) et exclu des sauvegardes. Disposition : `index.json` (`[BodyPhoto]`, dates ISO 8601),
/// `<id>.jpg` et `<id>-thumb.jpg`. L'index porte les dates ; celles des fichiers ne sont lues que pour reconstruire un index
/// abîmé (raison `C617.1` déclarée dans le `PrivacyInfo.xcprivacy` de l'app).
/// À n'appeler qu'au premier plan : un fichier protégé ne se lit pas en arrière-plan, iPhone verrouillé.
///
/// Deux index illisibles ne se traitent pas pareil. Un index dont les octets ne se lisent pas (iPhone verrouillé, protection
/// `complete`) est passager : rien n'est écrit ni balayé, et tout revient au déverrouillage. Un index dont les octets se lisent
/// mais ne se décodent pas est abîmé : il est reconstruit à partir des images présentes, sans jamais en supprimer une.
public actor FileBodyPhotoStore: BodyPhotoStore {
    /// L'index existe mais ses octets ne se lisent pas (iPhone verrouillé) : aucune écriture, sinon l'index réécrit sans les
    /// photos existantes les ferait balayer comme orphelines. « Tout supprimer » reste possible.
    public struct UnreadableIndexError: Error {}

    /// Préfixe des dossiers de travail de l'export. Celui d'un export interrompu (app tuée pendant la copie) est supprimé par le
    /// balayage (#288) : un export en cours ne peut pas en souffrir, il balaie avant de créer le sien et ne rend pas la main
    /// à l'acteur avant de l'avoir supprimé.
    private static let stagingPrefix = ".export-"
    private static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtection]
    /// Le début du nom des copies de l'index abîmé, gardées à côté de l'index reconstruit (les dates qu'on n'a pas su relire n'y
    /// sont pas perdues). Suivi de l'heure et d'un identifiant : chaque corruption garde sa propre copie.
    static let damagedIndexPrefix = "index-abime-"

    private let directory: URL
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    private let fileDate: @Sendable (URL) -> Date?

    /// `calendar`, `now` et `fileDate` ne servent qu'à dater les images retrouvées par la reconstruction d'un index abîmé
    /// (`BodyPhotoIndexRepair`).
    public init(directory: URL, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() },
                fileDate: @escaping @Sendable (URL) -> Date? = FileBodyPhotoStore.fileDate) {
        self.directory = directory
        self.calendar = calendar
        self.now = now
        self.fileDate = fileDate
    }

    /// La date de création du fichier, sinon celle de sa dernière modification (API à raison requise `C617.1` : fichiers du
    /// conteneur de l'app).
    public static func fileDate(_ url: URL) -> Date? {
        // swiftlint:disable:next silent_try - sans date lisible, la reconstruction en pose une
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return values?.creationDate ?? values?.contentModificationDate
    }

    public func photos() async throws -> [BodyPhoto] {
        let state = try readIndex()
        // Index illisible (iPhone verrouillé) : rien n'est ni rendu ni nettoyé, sinon un échec de lecture passager viderait le
        // dossier.
        if case .unreadable = state { return [] }
        let entries = state.entries
        let present = entries.filter { FileManager.default.fileExists(atPath: imageURL($0.id).path) }
        // Un fichier disparu (effacé à la main, restauration partielle) emporte son entrée : l'index reste le miroir du dossier.
        if present.count != entries.count {
            try writeIndex(present)
            let kept = Set(present.map(\.id))
            for gone in entries where !kept.contains(gone.id) {
                discard(thumbnailURL(gone.id))
            }
        }
        sweepOrphans(keeping: Set(present.map(\.id)))
        return present
    }

    public func image(of photoID: UUID) async throws -> PhotoImage? {
        guard let image = logger.attempt("Photo de corps illisible", { try Data(contentsOf: imageURL(photoID)) }),
              let thumbnail = logger.attempt("Vignette illisible", { try Data(contentsOf: thumbnailURL(photoID)) }) else { return nil }
        return PhotoImage(image: image, thumbnail: thumbnail)
    }

    /// Le seul fichier de la vignette (quelques dizaines de Ko), pas l'image entière (environ 600 Ko) : la liste des photos en
    /// lit une par photo. Même dossier protégé, même lecture au premier plan ; `nil` si la vignette ne se lit pas.
    public func thumbnail(of photoID: UUID) async throws -> Data? {
        logger.attempt("Vignette illisible", { try Data(contentsOf: thumbnailURL(photoID)) })
    }

    public func save(_ photo: BodyPhoto, image: PhotoImage) async throws {
        var entries = try writableEntries()
        try prepareDirectory()
        let isNew = !entries.contains { $0.id == photo.id }
        do {
            try image.image.write(to: imageURL(photo.id), options: Self.writeOptions)
            try image.thumbnail.write(to: thumbnailURL(photo.id), options: Self.writeOptions)
            entries.removeAll { $0.id == photo.id }
            entries.append(photo)
            try writeIndex(entries)
        } catch {
            // Une photo neuve qui n'a pas pu entrer dans l'index ne laisse pas de fichiers sans entrée.
            if isNew {
                discard(imageURL(photo.id))
                discard(thumbnailURL(photo.id))
            }
            throw error
        }
    }

    public func delete(photoID: UUID) async throws {
        // L'index d'abord : si une suppression de fichier échoue, il reste un fichier sans entrée, que `photos()` balaie.
        let entries = try writableEntries()
        let remaining = entries.filter { $0.id != photoID }
        if remaining.count != entries.count {
            try writeIndex(remaining)
        }
        let imageError = Result { try removeIfPresent(imageURL(photoID)) }
        let thumbnailError = Result { try removeIfPresent(thumbnailURL(photoID)) }
        try imageError.get()
        try thumbnailError.get()
    }

    public func deleteAll() async throws {
        try removeIfPresent(directory)
    }

    /// `Pulse-photos-de-corps-AAAA-MM-JJ.zip` dans `destination` : les images nommées `AAAA-MM-JJ-face|profil|dos.jpg`
    /// (jour de prise de vue, fuseau de l'appareil). Le dossier de travail est dans le dossier protégé, supprimé ensuite ;
    /// l'archive reçoit la protection complète, et une archive d'un export précédent est supprimée avant d'écrire.
    public func exportArchive(to destination: URL) async throws -> URL {
        let ordered = try await photos().sorted {
            ($0.takenAt, $0.createdAt, $0.id.uuidString) < ($1.takenAt, $1.createdAt, $1.id.uuidString)
        }
        try prepareDirectory()
        let stem = "Pulse-photos-de-corps"
        let staging = directory.appendingPathComponent("\(Self.stagingPrefix)\(UUID().uuidString)", isDirectory: true)
        let folder = staging.appendingPathComponent(stem, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { discard(staging) }

        var taken = Set<String>()
        for photo in ordered {
            // L'archive est la seule copie des photos de corps : une image illisible fait échouer l'export, jamais une archive partielle.
            let data = try Data(contentsOf: imageURL(photo.id))
            let name = Self.uniqueName(for: photo, taken: taken)
            taken.insert(name)
            try data.write(to: folder.appendingPathComponent(name), options: Self.writeOptions)
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        removePreviousArchives(in: destination, stem: stem)
        let archive = destination.appendingPathComponent("\(stem)-\(ExportNaming.dayStamp(Date(), timeZone: .current)).zip")
        try ZipArchiver.zip(directory: folder, to: archive)
        try protect(archive)
        return archive
    }

    /// L'archive reçoit la protection complète. Sur l'iPhone, un échec fait échouer l'export : une archive sans protection ne
    /// sort pas. Sur le Mac, où seuls les tests tournent, le volume d'une machine de CI ne connaît pas la protection des
    /// fichiers et refuse l'attribut : il est posé au mieux.
    private func protect(_ archive: URL) throws {
        let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
        #if os(iOS)
        try FileManager.default.setAttributes(attributes, ofItemAtPath: archive.path)
        #else
        // swiftlint:disable:next silent_try - Mac (tests) : protection posée au mieux, documenté
        try? FileManager.default.setAttributes(attributes, ofItemAtPath: archive.path)
        #endif
    }

    private func removePreviousArchives(in destination: URL, stem: String) {
        // swiftlint:disable:next silent_try - dossier de destination vide ou absent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? []
        for name in names where name.hasPrefix("\(stem)-") && name.hasSuffix(".zip") {
            discard(destination.appendingPathComponent(name))
        }
    }

    // MARK: - Noms d'export

    /// `AAAA-MM-JJ-face.jpg` ; une deuxième photo du même jour et de la même pose reçoit `-2`, puis `-3`…
    private static func uniqueName(for photo: BodyPhoto, taken: Set<String>) -> String {
        let stem = "\(ExportNaming.dayStamp(photo.takenAt, timeZone: .current))-\(poseWord(photo.pose))"
        var name = "\(stem).jpg"
        var copy = 2
        while taken.contains(name) {
            name = "\(stem)-\(copy).jpg"
            copy += 1
        }
        return name
    }

    private static func poseWord(_ pose: BodyPose) -> String {
        switch pose {
        case .front: "face"
        case .side: "profil"
        case .back: "dos"
        }
    }

    // MARK: - Fichiers

    private var indexURL: URL { directory.appendingPathComponent("index.json") }
    private func imageURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).jpg") }
    private func thumbnailURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString)-thumb.jpg") }

    /// Crée le dossier protégé s'il manque, et pose l'exclusion des sauvegardes à chaque appel : un dossier créé par un autre
    /// chemin (restauration, ancienne version) la reçoit aussi.
    private func prepareDirectory() throws {
        if !FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = directory
        try url.setResourceValues(values)
    }

    private enum IndexState {
        case absent
        case decoded([BodyPhoto])
        case unreadable

        /// Un index absent ou illisible n'a aucune entrée ; les écritures refusent l'index illisible (`writableEntries`).
        var entries: [BodyPhoto] {
            if case .decoded(let entries) = self { entries } else { [] }
        }
    }

    /// Les entrées de l'index avant une écriture ; jette `UnreadableIndexError` si l'index existe sans se lire.
    private func writableEntries() throws -> [BodyPhoto] {
        let state = try readIndex()
        if case .unreadable = state { throw UnreadableIndexError() }
        return state.entries
    }

    /// Octets illisibles : `unreadable` (passager). Octets lus mais non décodables : l'index est reconstruit et réécrit.
    private func readIndex() throws -> IndexState {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return .absent }
        guard let data = logger.attempt("Index des photos illisible", { try Data(contentsOf: indexURL) }) else { return .unreadable }
        if let entries = logger.attempt("Index des photos abîmé", { try Self.decoder.decode([BodyPhoto].self, from: data) }) {
            return .decoded(entries)
        }
        return .decoded(try rebuildIndex(from: data))
    }

    // MARK: - Reconstruction d'un index abîmé

    /// Un élément de l'index lu seul : une entrée abîmée n'emporte pas les autres.
    private struct SalvagedEntry: Decodable {
        let photo: BodyPhoto?

        init(from decoder: any Decoder) throws {
            // swiftlint:disable:next silent_try - une entrée abîmée est passée, les autres sont gardées (documenté)
            photo = try? BodyPhoto(from: decoder)
        }
    }

    /// Garde une copie de l'index abîmé, reprend les entrées encore lisibles, puis ajoute une entrée pour chaque image qui n'en a
    /// plus, datée et posée par `BodyPhotoIndexRepair` pour rester visible, supprimable et exportée. Aucune image n'est
    /// supprimée ; une vignette manquante est remplacée par une copie de l'image.
    /// Si la copie ne s'écrit pas, la reconstruction est abandonnée et l'erreur remonte : l'index abîmé n'est jamais écrasé
    /// sans copie.
    private func rebuildIndex(from damaged: Data) throws -> [BodyPhoto] {
        let name = "\(Self.damagedIndexPrefix)\(Int(now().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).json"
        try damaged.write(to: directory.appendingPathComponent(name), options: [.withoutOverwriting, .completeFileProtection])
        var entries: [BodyPhoto] = []
        // swiftlint:disable:next silent_try - reprise au mieux d'un index déjà signalé abîmé
        let salvaged = (try? Self.decoder.decode([SalvagedEntry].self, from: damaged))?.compactMap(\.photo) ?? []
        for photo in salvaged where !entries.contains(where: { $0.id == photo.id }) {
            entries.append(photo)
        }
        let known = Set(entries.map(\.id))
        // swiftlint:disable:next silent_try - dossier absent avant la première photo
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let unindexed = names.compactMap { name -> UUID? in
            guard name.hasSuffix(".jpg"), !name.hasSuffix("-thumb.jpg") else { return nil }
            return UUID(uuidString: String(name.dropLast(".jpg".count)))
        }
        .filter { !known.contains($0) }
        let images = unindexed.map { BodyPhotoIndexRepair.Image(id: $0, fileDate: fileDate(imageURL($0))) }
        entries += BodyPhotoIndexRepair.entries(for: images, existing: entries, now: now(), calendar: calendar)
        for photo in entries where !FileManager.default.fileExists(atPath: thumbnailURL(photo.id).path) {
            do {
                try FileManager.default.copyItem(at: imageURL(photo.id), to: thumbnailURL(photo.id))
            } catch {
                logger.failure("Vignette de remplacement non copiée", error)
            }
        }
        try writeIndex(entries)
        return entries
    }

    /// Supprime les `<id>.jpg` et `<id>-thumb.jpg` dont l'identifiant n'est pas dans l'index, et les dossiers de travail
    /// `.export-*` d'un export interrompu (#288). Seulement quand l'index a été lu (ou n'existe pas) : jamais après un échec de
    /// lecture. Les autres fichiers et dossiers sont laissés.
    private func sweepOrphans(keeping kept: Set<UUID>) {
        // swiftlint:disable:next silent_try - dossier absent avant la première photo
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(Self.stagingPrefix) {
            discard(directory.appendingPathComponent(name, isDirectory: true))
        }
        for name in names where name.hasSuffix(".jpg") {
            var stem = String(name.dropLast(".jpg".count))
            if stem.hasSuffix("-thumb") { stem = String(stem.dropLast("-thumb".count)) }
            guard let id = UUID(uuidString: stem), !kept.contains(id) else { continue }
            discard(directory.appendingPathComponent(name))
        }
    }

    private func writeIndex(_ entries: [BodyPhoto]) throws {
        try prepareDirectory()
        try Self.encoder.encode(entries).write(to: indexURL, options: Self.writeOptions)
    }

    /// Un nettoyage au mieux : l'échec est journalisé, rien d'autre (un fichier resté est balayé au passage suivant).
    private func discard(_ url: URL) {
        do {
            try removeIfPresent(url)
        } catch {
            logger.failure("Fichier de photo non supprimé", error)
        }
    }

    private func removeIfPresent(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
