import Foundation
@testable import PulsePersistence
import Testing

/// Les exports laissés dans le dossier temporaire (#216) sont retirés au lancement suivant, sans attendre un nouvel export.
@Test func leftoverExportsAreRemoved() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: directory.appendingPathComponent("Pulse-2026-12-06.json"))
    SwiftDataExporter.removeLeftoverExports(in: directory)
    #expect(!FileManager.default.fileExists(atPath: directory.path))
    // Un dossier absent n'est pas une erreur.
    SwiftDataExporter.removeLeftoverExports(in: directory)
}

/// Les archives de photos de corps et les GPX vivent dans leurs propres dossiers temporaires (#288) : le nettoyage du
/// lancement les vide avec celui des exports. Seul ce qui date d'avant le lancement part : un export commencé juste après
/// (le nettoyage tourne en tâche de fond) reste intact.
@Test func leftoverExportsFromBeforeTheLaunchAreRemovedFromEveryDirectory() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let directories = ["PulseExports", "PulseBodyPhotoExport", "PulseGPX"].map { root.appendingPathComponent($0, isDirectory: true) }
    let launch = Date()
    let before = launch.addingTimeInterval(-3_600)
    for directory in directories {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let old = directory.appendingPathComponent("ancien")
        try Data("x".utf8).write(to: old)
        try FileManager.default.setAttributes([.creationDate: before, .modificationDate: before], ofItemAtPath: old.path)
        let oldFolder = directory.appendingPathComponent("ancien-dossier", isDirectory: true)
        try FileManager.default.createDirectory(at: oldFolder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.creationDate: before, .modificationDate: before], ofItemAtPath: oldFolder.path)
        try Data("y".utf8).write(to: directory.appendingPathComponent("nouveau"))
    }
    let absent = root.appendingPathComponent("absent", isDirectory: true)
    SwiftDataExporter.removeLeftoverExports(in: directories + [absent], before: launch)
    for directory in directories {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names == ["nouveau"])
    }
}

/// Le dossier d'export est créé avec la protection complète, que ses fichiers héritent.
@Test func exportDirectoryAsksForCompleteProtection() {
    #expect(SwiftDataExporter.directoryAttributes[.protectionKey] as? FileProtectionType == .complete)
}
