/// The tables of the store, in export order. The last five are local, never exported.
public enum StoreTable: String, Sendable, CaseIterable {
    case profile
    case programs
    case routineDays
    case routineExercises
    case userExercises
    case exerciseSettings
    case workoutSessions
    case workoutSets
    case runTracks
    case sessionPhotos
    case scheduledDays
    case dailyRecoveries
    case checkIns
    case journalEntries
    case painEpisodes
    case supplements
    case supplementIntakes
    case bodyMeasurements
    case personalRecords
    case cachedHealthSamples
    case healthQueryAnchors
    case activeSessionSnapshots
    case runDrafts
    case runHealthSummaries

    /// CSV file name, in snake_case.
    public var fileName: String {
        rawValue.reduce(into: "") { result, character in
            if character.isUppercase {
                result.append("_")
                result.append(contentsOf: character.lowercased())
            } else {
                result.append(character)
            }
        }
    }

    /// The tables that go into the JSON and CSV export.
    public static var exported: [StoreTable] {
        allCases.filter {
            ![.cachedHealthSamples, .healthQueryAnchors, .activeSessionSnapshots, .runDrafts, .runHealthSummaries].contains($0)
        }
    }
}
