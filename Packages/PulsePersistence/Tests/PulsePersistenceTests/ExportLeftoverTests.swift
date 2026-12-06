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

/// Le dossier d'export est créé avec la protection complète, que ses fichiers héritent.
@Test func exportDirectoryAsksForCompleteProtection() {
    #expect(SwiftDataExporter.directoryAttributes[.protectionKey] as? FileProtectionType == .complete)
}
