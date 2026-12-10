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
/// lancement les vide avec celui des exports.
@Test func leftoverExportsAreRemovedFromEveryDirectory() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let directories = ["PulseExports", "PulseBodyPhotoExport", "PulseGPX"].map { root.appendingPathComponent($0, isDirectory: true) }
    for directory in directories {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: directory.appendingPathComponent("fichier"))
    }
    let absent = root.appendingPathComponent("absent", isDirectory: true)
    SwiftDataExporter.removeLeftoverExports(in: directories + [absent])
    #expect(directories.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    try? FileManager.default.removeItem(at: root)
}

/// Le dossier d'export est créé avec la protection complète, que ses fichiers héritent.
@Test func exportDirectoryAsksForCompleteProtection() {
    #expect(SwiftDataExporter.directoryAttributes[.protectionKey] as? FileProtectionType == .complete)
}
