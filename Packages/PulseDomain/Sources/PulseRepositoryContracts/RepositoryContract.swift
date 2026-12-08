import Foundation
import PulseDomain

/// Tests seulement (#216). Les mêmes vérifications pour un vrai dépôt SwiftData et pour sa doublure en mémoire : chaque
/// fonction part d'un dépôt vide et rend les écarts constatés, aucun quand le dépôt suit le contrat. Elles ne lisent pas
/// `updatedAt` : le vrai dépôt y pose l'heure de l'écriture, la doublure garde celui qu'on lui donne, pour que les tests des
/// services le comparent à leur horloge.
public enum RepositoryContract {
    private static let t0 = Date(timeIntervalSince1970: 1_794_700_000)
    private static let day: TimeInterval = 86_400

    private struct Report {
        var violations: [String] = []

        mutating func expect(_ condition: Bool, _ message: String) {
            if !condition { violations.append(message) }
        }

        mutating func expect(_ conditions: [Bool], _ message: String) {
            expect(conditions.allSatisfy { $0 }, message)
        }
    }

    /// Exercices perso : tri par nom (comme le Finder, sans casse ni accents) puis par date de création, archives filtrées,
    /// suppression qui retire l'exercice, réécriture qui le remet.
    public static func userExercises(_ repository: any UserExerciseRepository) async throws -> [String] {
        var report = Report()
        func exercise(_ name: String, created: Double, archived: Bool = false) -> UserExercise {
            UserExercise(name: name, primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .machine, pattern: .horizontalPull,
                         region: .upper, isUnilateral: false, defaultIncrementKg: 2.5, defaultRestSeconds: 90, isArchived: archived,
                         createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        // Créés dans l'ordre inverse des noms : un tri par date d'abord les rendrait à l'envers.
        let zercher = exercise("Zercher", created: 0)
        let bench10 = exercise("Banc 10", created: 1)
        let bench2 = exercise("Banc 2", created: 2)
        let ecarte = exercise("écarté", created: 3)
        let abs = exercise("abdos", created: 4, archived: true)
        let twin = exercise("Banc 2", created: 5)
        for saved in [zercher, bench10, bench2, ecarte, abs, twin] { try await repository.save(saved) }
        let all = try await repository.all(includeArchived: true).map(\.id)
        report.expect(all == [abs.id, bench2.id, twin.id, bench10.id, ecarte.id, zercher.id],
                      "exercices perso : tri par nom puis date attendu")
        report.expect(try await repository.all(includeArchived: false).map(\.id) == [bench2.id, twin.id, bench10.id, ecarte.id, zercher.id],
                      "exercices perso : les archives sont filtrées")
        try await repository.delete(id: bench2.id)
        try await repository.delete(id: UUID())
        report.expect(try await repository.all(includeArchived: true).contains { $0.id == bench2.id } == false,
                      "exercices perso : un exercice supprimé n'est plus rendu")
        var renamed = bench2
        renamed.name = "Arraché"
        try await repository.save(renamed)
        try await repository.save(renamed)
        let after = try await repository.all(includeArchived: true)
        report.expect([after.filter { $0.id == bench2.id }.count == 1, after.first?.id == abs.id,
                       after.dropFirst().first?.id == bench2.id],
                      "exercices perso : réécrit après suppression, l'exercice revient une seule fois, à sa place")
        return report.violations
    }

    /// Séances : tri par début puis création, bornes `[from, to)`, suppression, réécriture, lecture par exercice et début de
    /// l'historique.
    public static func workouts(_ repository: any WorkoutRepository) async throws -> [String] {
        var report = Report()
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let squat = ExerciseReference.content(id: "back-squat-barbell")
        func session(_ offset: Double, created: Double = 0, _ exercises: [ExerciseReference]) -> WorkoutSession {
            let sets = exercises.enumerated().map {
                WorkoutSet(order: $0.offset, exercise: $0.element, exerciseName: "Exercice", setType: .working, actualWeightKg: 60,
                           actualReps: 5)
            }
            return WorkoutSession(startedAt: t0.addingTimeInterval(offset * day), kind: .strength, source: .pulse, status: .completed,
                                  title: "Séance", sets: sets, createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        let late = session(2, [squat])
        let twinB = session(0, created: 2, [bench, squat])
        let twinA = session(0, created: 1, [bench])
        let middle = session(1, [bench])
        for saved in [late, twinB, twinA, middle] { try await repository.save(saved) }
        let all = try await repository.sessions(from: .distantPast, to: .distantFuture)
        report.expect(all.map(\.id) == [twinA.id, twinB.id, middle.id, late.id], "séances : tri par début puis création attendu")
        report.expect(try await repository.sessions(from: t0, to: t0.addingTimeInterval(2 * day)).map(\.id)
            == [twinA.id, twinB.id, middle.id], "séances : la borne haute est exclue, la basse incluse")
        report.expect([try await repository.sessionHeaders(from: .distantPast, to: .distantFuture).map(\.id) == all.map(\.id),
            try await repository.sessionHeaders(from: .distantPast, to: .distantFuture).allSatisfy { $0.sets.isEmpty }],
                      "séances : les en-têtes sont les mêmes séances sans séries")
        report.expect(try await repository.sessions(containing: [squat], from: .distantPast, to: .distantFuture).map(\.id)
            == [twinB.id, late.id], "séances : la lecture par exercice rend les séances de l'exercice, dans l'ordre")
        report.expect([try await repository.sessions(containing: [bench], from: .distantPast, to: .distantFuture).first?.sets.count == 1,
            try await repository.sessions(containing: [squat], from: t0, to: t0.addingTimeInterval(day)).first?.sets.count == 2],
                      "séances : la lecture par exercice rend les séances entières, dans la fenêtre")
        report.expect([try await repository.oldestRecordedStart() == t0,
            try await repository.oldestRecordedStart(before: .distantFuture, excluding: twinA.id) == t0,
            try await repository.oldestRecordedStart(before: t0, excluding: nil) == nil],
                      "séances : le début de l'historique suit la borne et l'exclusion")
        try await repository.delete(id: twinA.id)
        try await repository.delete(id: UUID())
        report.expect([try await repository.session(id: twinA.id) == nil,
            try await repository.sessions(from: .distantPast, to: .distantFuture).map(\.id) == [twinB.id, middle.id, late.id]],
                      "séances : une séance supprimée n'est plus rendue")
        report.expect(try await repository.lastSets(for: bench, startedBefore: t0.addingTimeInterval(day)).count == 1,
                      "séances : la dernière fois ignore la séance supprimée")
        try await repository.save(twinA)
        report.expect([try await repository.sessions(from: .distantPast, to: .distantFuture).map(\.id) == all.map(\.id),
            try await repository.session(id: twinA.id)?.sets.count == 1],
                      "séances : réécrite après suppression, la séance revient avec ses séries")
        return report.violations
    }

    /// Compléments et prises : tris, archives, fenêtre des prises, suppressions.
    public static func supplements(_ repository: any SupplementRepository) async throws -> [String] {
        var report = Report()
        func supplement(_ name: String, order: Int, created: Double, archived: Bool = false) -> Supplement {
            Supplement(name: name, form: .powder, dose: 5, unit: .gram, timing: .afterWorkout, days: .custom, isArchived: archived,
                       order: order, createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        let second = supplement("Créatine", order: 1, created: 0)
        let twin = supplement("Zinc", order: 0, created: 2)
        let first = supplement("Magnésium", order: 0, created: 1)
        let archived = supplement("Caféine", order: 2, created: 0, archived: true)
        for saved in [second, twin, first, archived] { try await repository.save(saved) }
        report.expect(try await repository.supplements(includeArchived: true).map(\.id) == [first.id, twin.id, second.id, archived.id],
                      "compléments : tri par ordre puis création attendu")
        report.expect(try await repository.supplements(includeArchived: false).map(\.id) == [first.id, twin.id, second.id],
                      "compléments : les archives sont filtrées")
        func intake(_ offset: Double, created: Double = 0) -> SupplementIntake {
            SupplementIntake(supplementID: first.id, takenAt: t0.addingTimeInterval(offset * day), dose: 5,
                             createdAt: t0.addingTimeInterval(created), updatedAt: t0)
        }
        let (later, sameB, sameA) = (intake(1), intake(0, created: 2), intake(0, created: 1))
        for saved in [later, sameB, sameA] { try await repository.save(saved) }
        report.expect(try await repository.intakes(from: .distantPast, to: .distantFuture).map(\.id) == [sameA.id, sameB.id, later.id],
                      "prises : tri par heure puis création attendu")
        report.expect(try await repository.intakes(from: t0, to: t0.addingTimeInterval(day)).map(\.id) == [sameA.id, sameB.id],
                      "prises : la borne haute est exclue, la basse incluse")
        try await repository.delete(intakeID: sameA.id)
        try await repository.delete(id: first.id)
        report.expect([try await repository.intakes(from: .distantPast, to: .distantFuture).map(\.id) == [sameB.id, later.id],
            try await repository.supplements(includeArchived: true).map(\.id) == [twin.id, second.id, archived.id]],
                      "compléments : une prise ou un complément supprimé n'est plus rendu, ses autres prises restent")
        try await repository.save(first)
        report.expect(try await repository.supplements(includeArchived: true).map(\.id) == [first.id, twin.id, second.id, archived.id],
                      "compléments : réécrit après suppression, le complément revient à sa place")
        return report.violations
    }

    /// Records : du plus récent au plus ancien, filtre par exercice, suppression, remplacement entier ou limité à des exercices
    /// (un record de même série, type et charge garde son identifiant).
    public static func personalRecords(_ repository: any PersonalRecordRepository) async throws -> [String] {
        var report = Report()
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let squat = ExerciseReference.user(id: UUID())
        let (setA, setB, setC) = (UUID(), UUID(), UUID())
        func record(_ exercise: ExerciseReference, set: UUID, _ kind: RecordKind, _ value: Double, on offset: Double) -> PersonalRecord {
            PersonalRecord(exercise: exercise, exerciseName: "Exercice", kind: kind, value: value,
                           date: t0.addingTimeInterval(offset * day), sessionID: UUID(), setID: set, createdAt: t0, updatedAt: t0)
        }
        let old = record(bench, set: setA, .maxWeight, 70, on: 0)
        let estimate = record(bench, set: setA, .estimatedOneRepMax, 90, on: 1)
        let other = record(squat, set: setB, .maxWeight, 120, on: 2)
        for saved in [old, other, estimate] { try await repository.save(saved) }
        report.expect(try await repository.records(for: nil).map(\.id) == [other.id, estimate.id, old.id],
                      "records : du plus récent au plus ancien attendu")
        report.expect(try await repository.records(for: bench).map(\.id) == [estimate.id, old.id], "records : filtre par exercice")
        try await repository.replace(with: [record(bench, set: setA, .maxWeight, 75, on: 0),
                                            record(bench, set: setC, .maxWeight, 80, on: 3),
                                            record(squat, set: setC, .maxWeight, 999, on: 3)], for: [bench])
        let benchRecords = try await repository.records(for: bench)
        report.expect(benchRecords.count == 2 && benchRecords.last?.id == old.id && benchRecords.last?.value == 75,
                      "records : le remplacement limité garde l'identifiant du record de même clé et retire les autres")
        report.expect([try await repository.records(for: squat).map(\.id) == [other.id],
            try await repository.records(for: squat).first?.value == 120],
                      "records : le remplacement limité ne touche pas aux autres exercices")
        try await repository.replaceAll(with: [record(squat, set: setB, .maxWeight, 125, on: 2)])
        let all = try await repository.records(for: nil)
        report.expect(all.map(\.id) == [other.id] && all.first?.value == 125, "records : le remplacement entier retire les absents")
        try await repository.delete(id: other.id)
        report.expect(try await repository.records(for: nil).isEmpty, "records : un record supprimé n'est plus rendu")
        return report.violations
    }

    /// Douleurs (#245) : de la plus récente à la plus ancienne (début), réécriture qui remplace l'épisode du même identifiant,
    /// suppression qui le retire, identifiant inconnu sans effet.
    public static func painEpisodes(_ repository: any PainEpisodeRepository) async throws -> [String] {
        var report = Report()
        func episode(_ area: PainArea, started offset: Double) -> PainEpisode {
            PainEpisode(area: area, intensity: .pain, startedAt: t0.addingTimeInterval(offset * day), createdAt: t0, updatedAt: t0)
        }
        // Enregistrés dans le désordre : seul le tri par début les rend dans l'ordre.
        let knee = episode(.knees, started: 1)
        let shoulder = episode(.shoulders, started: 5)
        let back = episode(.lowerBack, started: 3)
        for saved in [knee, shoulder, back] { try await repository.save(saved) }
        report.expect(try await repository.episodes().map(\.id) == [shoulder.id, back.id, knee.id],
                      "douleurs : de la plus récente à la plus ancienne attendu")
        var healed = knee
        healed.intensity = .unusable
        healed.lastAskedAt = t0.addingTimeInterval(4 * day)
        healed.healedAt = t0.addingTimeInterval(6 * day)
        try await repository.save(healed)
        let read = try await repository.episodes()
        report.expect([read.count == 3, read.last?.id == knee.id, read.last?.intensity == .unusable,
                       read.last?.lastAskedAt == healed.lastAskedAt, read.last?.healedAt == healed.healedAt],
                      "douleurs : la réécriture remplace l'épisode du même identifiant")
        try await repository.delete(id: back.id)
        try await repository.delete(id: UUID())
        report.expect(try await repository.episodes().map(\.id) == [shoulder.id, knee.id],
                      "douleurs : un épisode supprimé n'est plus rendu")
        var cleared = healed
        cleared.healedAt = nil
        try await repository.save(cleared)
        report.expect(try await repository.episodes().last?.healedAt == nil, "douleurs : une guérison retirée se relit sans date")
        return report.violations
    }
}
