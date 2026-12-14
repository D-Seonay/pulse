import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Le fuseau de la machine, celui que la réparation de `PersistenceStack` lit : ses minuits sont des jours sûrs.
private let device = Calendar.autoupdatingCurrent

private func deviceMidnight(_ offset: Int) -> Date {
    let start = device.startOfDay(for: Fixed.t0)
    return device.date(byAdding: .day, value: offset, to: start) ?? start
}

/// Ce que le magasin V14 du test contient, pour le retrouver après la migration.
private struct V14Lines {
    let program = UUID()
    let otherProgram = UUID()
    let planned = UUID()
    let moved = UUID()
    let validated = UUID()
    let session = UUID()
    let foreign = UUID()
    let older = UUID()
    let newer = UUID()
    let elsewhere = UUID()
    let deleted = UUID()
    var count: Int { 8 }
}

private func insert(_ id: UUID, on date: Date, program: UUID?, title: String, updatedAt: Date = Fixed.t1,
                    in context: ModelContext) -> PulseSchemaV14.StoredScheduledDay {
    let row = PulseSchemaV14.StoredScheduledDay()
    row.id = id
    row.date = date
    row.programID = program
    row.routineDayID = UUID()
    row.title = title
    row.createdAt = Fixed.t0
    row.updatedAt = updatedAt
    context.insert(row)
    return row
}

/// Écrit un magasin V14 : un jour planifié, un jour déplacé, un jour validé, la ligne d'un autre programme, deux lignes du même
/// jour (deux appareils), une ligne écrite à minuit d'un autre fuseau et une ligne déjà supprimée.
private func writeV14Store(_ lines: V14Lines, in directory: URL) throws {
    let container = try makeFrozenContainer(PulseSchemaV14.self, synced: PulseSchemaV14.syncedModels,
                                            local: PulseSchemaV14.localModels, in: directory)
    let context = ModelContext(container)
    _ = insert(lines.planned, on: deviceMidnight(0), program: lines.program, title: "Planifiée", in: context)
    let moved = insert(lines.moved, on: deviceMidnight(1), program: lines.program, title: "Déplacée", in: context)
    moved.movedFromDate = deviceMidnight(3)
    moved.moveReason = MoveReason.user.rawValue
    moved.moveReasonText = "Échange"
    let validated = insert(lines.validated, on: deviceMidnight(2), program: lines.program, title: "Validée", in: context)
    validated.kind = ScheduledDayKind.run.rawValue
    validated.status = ScheduledDayStatus.completed.rawValue
    validated.validatedManually = true
    validated.sessionID = lines.session
    _ = insert(lines.foreign, on: deviceMidnight(0), program: lines.otherProgram, title: "Autre programme", in: context)
    _ = insert(lines.older, on: deviceMidnight(4), program: lines.program, title: "Doublon ancien", in: context)
    _ = insert(lines.newer, on: deviceMidnight(4), program: lines.program, title: "Doublon récent", updatedAt: Fixed.t2, in: context)
    // Minuit d'un fuseau décalé d'une demi-heure : pas un minuit d'ici, son jour n'est qu'estimé. Seule dans ses trois jours :
    // au-delà de UTC±11 (Auckland en été), l'estimation la lit un jour à côté.
    _ = insert(lines.elsewhere, on: deviceMidnight(8).addingTimeInterval(1_800), program: lines.program, title: "Ailleurs",
               in: context)
    let deleted = insert(lines.deleted, on: deviceMidnight(6), program: lines.program, title: "Supprimée", in: context)
    deleted.deletedAt = Fixed.t1
    try context.save()
}

/// Un magasin V14 réel avec des jours planifiés, déplacés et validés : à l'ouverture en V15, aucune ligne n'est perdue, chacune
/// garde ses champs et sa date, celles d'ici prennent leurs clés, le doublon le plus ancien est marqué supprimé (pas effacé),
/// la ligne d'un autre fuseau reste sans clé et se relit quand même.
@Test func v14StoreWithScheduledDaysOpensAsV15WithoutLosingALine() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let lines = V14Lines()
    try writeV14Store(lines, in: directory)

    let container = try PersistenceStack.makeContainer(directory: directory)
    let context = ModelContext(container)
    let rows = try context.fetch(FetchDescriptor<StoredScheduledDay>())
    #expect(rows.count == lines.count)
    let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
    let moved = try #require(byID[lines.moved])
    #expect(moved.date == deviceMidnight(1) && moved.dayKey == DayKey.key(for: deviceMidnight(1), calendar: device))
    #expect(moved.movedFromDate == deviceMidnight(3) && moved.movedFromDayKey == DayKey.key(for: deviceMidnight(3), calendar: device))
    #expect(moved.moveReason == MoveReason.user.rawValue && moved.moveReasonText == "Échange" && moved.title == "Déplacée")
    let validated = try #require(byID[lines.validated])
    #expect(validated.status == ScheduledDayStatus.completed.rawValue && validated.validatedManually)
    #expect(validated.sessionID == lines.session && validated.kind == ScheduledDayKind.run.rawValue && validated.dayKey != nil)
    #expect(byID[lines.planned]?.dayKey == byID[lines.foreign]?.dayKey && byID[lines.foreign]?.deletedAt == nil)
    #expect(byID[lines.older]?.deletedAt != nil && byID[lines.older]?.title == "Doublon ancien")
    #expect(byID[lines.newer]?.deletedAt == nil && byID[lines.newer]?.dayKey != nil)
    #expect(byID[lines.elsewhere]?.dayKey == nil && byID[lines.elsewhere]?.deletedAt == nil)
    #expect(byID[lines.deleted]?.deletedAt == Fixed.t1 && byID[lines.deleted]?.dayKey == nil)
    #expect(rows.allSatisfy { $0.createdAt == Fixed.t0 && $0.programID != nil && $0.routineDayID != nil })

    let repository = SwiftDataScheduledDayRepository(modelContainer: container, calendar: device)
    let week = try await repository.days(from: deviceMidnight(0), to: deviceMidnight(7))
    #expect(week.map(\.title).sorted() == ["Autre programme", "Doublon récent", "Déplacée", "Planifiée", "Validée"])
    #expect(week.map(\.date) == [0, 0, 1, 2, 4].map(deviceMidnight))
    #expect(week.first { $0.id == lines.moved }?.movedFromDate == deviceMidnight(3))
    let elsewhere = try await repository.days(from: deviceMidnight(7), to: deviceMidnight(10))
    #expect(elsewhere.map(\.id) == [lines.elsewhere])
}

/// La même migration, rouverte une seconde fois : la réparation ne retouche plus rien.
@Test func reopeningTheMigratedStoreChangesNothing() throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try writeV14Store(V14Lines(), in: directory)
    func snapshot() throws -> [String] {
        let container = try PersistenceStack.makeContainer(directory: directory)
        return try ModelContext(container).fetch(FetchDescriptor<StoredScheduledDay>(sortBy: [SortDescriptor(\.title)]))
            .map { "\($0.title)|\($0.date)|\($0.dayKey ?? "-")|\($0.movedFromDayKey ?? "-")|\($0.updatedAt)|\($0.deletedAt != nil)" }
    }
    let first = try snapshot()
    #expect(first.count == 8)
    #expect(try snapshot() == first)
}

/// Un magasin V9 avec une ligne de la semaine datée : toutes les étapes s'enchaînent jusqu'à la V15, et la ligne prend sa clé.
@Test func v9StoreWithAScheduledDayMigratesThroughEveryStageToV15() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let id = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV9.self, synced: PulseSchemaV9.syncedModels,
                                                local: PulseSchemaV9.localModels, in: directory)
        let context = ModelContext(container)
        let row = insert(id, on: deviceMidnight(0), program: UUID(), title: "Depuis la V9", in: context)
        row.movedFromDate = deviceMidnight(-1)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let row = try #require(try ModelContext(container).fetch(FetchDescriptor<StoredScheduledDay>()).first)
    #expect(row.id == id && row.title == "Depuis la V9" && row.date == deviceMidnight(0))
    #expect(row.dayKey == DayKey.key(for: deviceMidnight(0), calendar: device))
    #expect(row.movedFromDayKey == DayKey.key(for: deviceMidnight(-1), calendar: device))
}

private func makeStoreDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// Ouvre un conteneur sans plan de migration sur `synced.store` et `local.store` de `directory`, pour une version figée.
private func makeFrozenContainer(_ version: any VersionedSchema.Type, synced: [any PersistentModel.Type],
                                 local: [any PersistentModel.Type], in directory: URL) throws -> ModelContainer {
    let configurations = [
        ModelConfiguration("synced", schema: Schema(synced), url: directory.appending(path: "synced.store"), cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(local), url: directory.appending(path: "local.store"), cloudKitDatabase: .none)
    ]
    return try ModelContainer(for: Schema(versionedSchema: version), configurations: configurations)
}
