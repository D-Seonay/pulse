import CoreData
import Foundation
import SwiftData

/// Prévient quand les écrans ont peut-être des données périmées : un enregistrement SwiftData (passage du jour en arrière-plan,
/// action « Pris » d'une notification, autre écran), un import iCloud réussi (un autre appareil a écrit) ou un changement de fuseau
/// (le jour civil a pu changer). Les brouillons de la séance et de la course, réécrits toutes les quelques secondes, ne comptent
/// pas. `onChange` part sur la file qui publie la notification, ou après la lecture de l'historique pour un import iCloud.
public final class DataChangeObserver: @unchecked Sendable {
    /// D'où vient le changement : un enregistrement de l'app, ou l'extérieur (import iCloud, changement de fuseau).
    /// `affectsRecords` : le changement a pu toucher à ce dont les records dépendent (#275) ; jamais pour un changement de
    /// fuseau, les records ne lisant aucune date civile.
    public enum Kind: Sendable, Equatable {
        case save
        case external(affectsRecords: Bool)
    }

    /// Les modèles dont les records dépendent : les séances et leurs séries, les exercices perso (type de charge), et les records
    /// eux-mêmes, qu'un autre appareil a pu calculer en double sur la même série.
    static let recordSourceEntities: Set<String> = [
        String(describing: StoredWorkoutSession.self), String(describing: StoredWorkoutSet.self),
        String(describing: StoredUserExercise.self), String(describing: StoredPersonalRecord.self)
    ]

    /// Les modèles réécrits en continu pendant une séance ou une course, que les écrans ne relisent pas au retour dans l'app.
    static let transientEntities: Set<String> = [
        String(describing: StoredRunDraft.self), String(describing: StoredRunDraftChunk.self),
        String(describing: StoredActiveSessionSnapshot.self)
    ]
    private static let identifierKeys = [ModelContext.NotificationKey.insertedIdentifiers, .updatedIdentifiers,
                                         .deletedIdentifiers].map(\.rawValue)

    private let center: NotificationCenter
    /// Écrit une fois, dans `init` ; d'où `@unchecked Sendable`.
    private let observers: [any NSObjectProtocol]

    /// `importedEntities` : les modèles touchés par les imports iCloud depuis l'appel précédent (`CloudImportHistory`) ; `nil`,
    /// ou une lecture ratée, et l'import compte comme touchant aux records.
    public init(center: NotificationCenter = .default,
                importedEntities: (@Sendable () async throws -> Set<String>)? = nil,
                onChange: @escaping @Sendable (Kind) -> Void) {
        self.center = center
        observers = [
            center.addObserver(forName: ModelContext.didSave, object: nil, queue: nil) { notification in
                guard Self.isRelevant(entityNames: Self.entityNames(in: notification.userInfo)) else { return }
                onChange(.save)
            },
            center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
                               queue: nil) { notification in
                let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
                guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                      event.type == .import, event.endDate != nil, event.succeeded else { return }
                guard let importedEntities else { return onChange(.external(affectsRecords: true)) }
                Task {
                    let names: Set<String>?
                    do {
                        names = try await importedEntities()
                    } catch {
                        logger.failure("Historique de l'import iCloud illisible", error)
                        names = nil
                    }
                    onChange(.external(affectsRecords: Self.affectsRecords(importedEntities: names)))
                }
            },
            center.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: nil) { _ in
                onChange(.external(affectsRecords: false))
            }
        ]
    }

    deinit {
        for observer in observers { center.removeObserver(observer) }
    }

    /// Vrai si l'enregistrement touche autre chose que les brouillons ; un enregistrement dont on ne sait rien compte.
    static func isRelevant(entityNames: Set<String>?) -> Bool {
        guard let entityNames else { return true }
        return !entityNames.isSubset(of: transientEntities)
    }

    /// Vrai si un import qui a touché ces modèles peut changer les records ; un import dont on ne sait rien compte.
    static func affectsRecords(importedEntities: Set<String>?) -> Bool {
        guard let importedEntities else { return true }
        return !importedEntities.isDisjoint(with: recordSourceEntities)
    }

    /// Les modèles touchés par un `ModelContext.didSave` ; `nil` si la notification ne le dit pas.
    static func entityNames(in userInfo: [AnyHashable: Any]?) -> Set<String>? {
        guard let userInfo else { return nil }
        let identifiers = identifierKeys.compactMap { userInfo[$0] as? [PersistentIdentifier] }
        guard !identifiers.isEmpty else { return nil }
        return Set(identifiers.joined().map(\.entityName))
    }
}
