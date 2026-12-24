import Foundation
@testable import PulsePersistence
import Testing

/// Exports left in the temporary folder (#216) are removed at the next launch, without waiting for a new export.
@Test func leftoverExportsAreRemoved() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: directory.appendingPathComponent("Pulse-2026-12-06.json"))
    SwiftDataExporter.removeLeftoverExports(in: directory)
    #expect(!FileManager.default.fileExists(atPath: directory.path))
    // A missing folder is not an error.
    SwiftDataExporter.removeLeftoverExports(in: directory)
}

/// Body photo archives and GPX files live in their own temporary folders (#288): the launch cleanup
/// empties them along with exports. Only what predates the launch goes: an export started just after
/// (the cleanup runs in the background) stays intact.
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

/// The export folder is created with complete protection, which its files inherit.
@Test func exportDirectoryAsksForCompleteProtection() {
    #expect(SwiftDataExporter.directoryAttributes[.protectionKey] as? FileProtectionType == .complete)
}
