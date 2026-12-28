import CoreData
import Foundation
import SwiftData

/// Signals when screens may have stale data: a SwiftData save (the day rolling over in the background, a notification's
/// « Pris » action, another screen), a successful iCloud import (another device wrote) or a time zone change
/// (the civil day may have changed). The session, run and mixed day drafts, rewritten every few seconds, do not count.
/// `onChange` fires on the queue that publishes the notification, or after the history read for an iCloud import.
public final class DataChangeObserver: @unchecked Sendable {
    /// Where the change comes from: a save by the app, or the outside (iCloud import, time zone change).
    /// `affectsRecords`: the change may have touched what records depend on (#275); never for a time zone
    /// change, since records read no civil date.
    public enum Kind: Sendable, Equatable {
        case save
        case external(affectsRecords: Bool)
    }

    /// The models touched by iCloud imports since the previous call (`CloudImportHistory`); `nil` when what precedes
    /// is unknown.
    public typealias ImportedEntities = @Sendable () async throws -> Set<String>?

    /// The models records depend on: sessions and their sets, custom exercises (load type), and the records
    /// themselves, which another device may have computed twice on the same set.
    static let recordSourceEntities: Set<String> = [
        String(describing: StoredWorkoutSession.self), String(describing: StoredWorkoutSet.self),
        String(describing: StoredUserExercise.self), String(describing: StoredPersonalRecord.self)
    ]

    /// The models rewritten continuously during a session, a run or a mixed day, which screens do not reread when the app comes
    /// back.
    static let transientEntities: Set<String> = [
        String(describing: StoredRunDraft.self), String(describing: StoredRunDraftChunk.self),
        String(describing: StoredActiveSessionSnapshot.self), String(describing: StoredMixedDraft.self)
    ]
    private static let identifierKeys = [ModelContext.NotificationKey.insertedIdentifiers, .updatedIdentifiers,
                                         .deletedIdentifiers].map(\.rawValue)

    private let center: NotificationCenter
    private let importedEntities: ImportedEntities?
    /// Written once, in `init`; hence `@unchecked Sendable`.
    private let observers: [any NSObjectProtocol]

    /// `importedEntities`: the read of the import history; without it, or if it fails, an import counts as
    /// touching records.
    public convenience init(center: NotificationCenter = .default, importedEntities: ImportedEntities? = nil,
                            onChange: @escaping @Sendable (Kind) -> Void) {
        self.init(center: center, importedEntities: importedEntities, isFinishedImport: Self.isFinishedImport,
                  onChange: onChange)
    }

    /// `isFinishedImport`: recognizes a finished, successful import; tests, which cannot build a CloudKit
    /// event, replace it.
    init(center: NotificationCenter, importedEntities: ImportedEntities?,
         isFinishedImport: @escaping @Sendable (Notification) -> Bool, onChange: @escaping @Sendable (Kind) -> Void) {
        self.center = center
        self.importedEntities = importedEntities
        observers = [
            center.addObserver(forName: ModelContext.didSave, object: nil, queue: nil) { notification in
                guard Self.isRelevant(entityNames: Self.entityNames(in: notification.userInfo)) else { return }
                onChange(.save)
            },
            center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
                               queue: nil) { notification in
                guard isFinishedImport(notification) else { return }
                Task {
                    let kind = await Self.importChange(importedEntities, ifNothing: .external(affectsRecords: false))
                    onChange(kind ?? .external(affectsRecords: false))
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

    /// The imports made since the last read, at launch: an import made while the app was closed or in the background may not have
    /// notified anyone. `nil` when nothing was imported.
    public func importsSinceLastRead() async -> Kind? {
        await Self.importChange(importedEntities, ifNothing: nil)
    }

    /// True for a finished, successful iCloud import.
    static func isFinishedImport(_ notification: Notification) -> Bool {
        let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
        guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event else { return false }
        return event.type == .import && event.endDate != nil && event.succeeded
    }

    /// The change after reading the history; `ifNothing` when the read finds no import.
    private static func importChange(_ importedEntities: ImportedEntities?, ifNothing: Kind?) async -> Kind? {
        guard let importedEntities else { return .external(affectsRecords: true) }
        let names: Set<String>?
        do {
            names = try await importedEntities()
        } catch {
            logger.failure("iCloud import history unreadable", error)
            names = nil
        }
        if names?.isEmpty == true { return ifNothing }
        return .external(affectsRecords: affectsRecords(importedEntities: names))
    }

    /// True if the save touches anything other than drafts; a save we know nothing about counts.
    static func isRelevant(entityNames: Set<String>?) -> Bool {
        guard let entityNames else { return true }
        return !entityNames.isSubset(of: transientEntities)
    }

    /// True if an import that touched these models can change the records; an import we know nothing about counts.
    static func affectsRecords(importedEntities: Set<String>?) -> Bool {
        guard let importedEntities else { return true }
        return !importedEntities.isDisjoint(with: recordSourceEntities)
    }

    /// The models touched by a `ModelContext.didSave`; `nil` if the notification does not say.
    static func entityNames(in userInfo: [AnyHashable: Any]?) -> Set<String>? {
        guard let userInfo else { return nil }
        let identifiers = identifierKeys.compactMap { userInfo[$0] as? [PersistentIdentifier] }
        guard !identifiers.isEmpty else { return nil }
        return Set(identifiers.joined().map(\.entityName))
    }
}
