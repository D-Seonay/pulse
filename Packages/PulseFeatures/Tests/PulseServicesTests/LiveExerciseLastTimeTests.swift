import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// A session card's « Dernière fois » line only helps when the « Précédent » column does not already show it all (#319).
struct LiveExerciseLastTimeTests {
    private func exercise(previous: [String?], lastTimeSetCount: Int?) -> LiveExercise {
        LiveExercise(exercise: .content(id: "bench-press-barbell"), name: "Développé couché", loadKind: .external,
                     tracksDuration: false, isBarbell: true, incrementKg: 2.5, restSeconds: 120,
                     lastTimeText: "Dernière fois 60 × 12 · 70 × 5 · 5", lastTimeSetCount: lastTimeSetCount,
                     sets: previous.map { LiveSet(proposed: ProposedSet(weightKg: 70, reps: 5), previous: $0) })
    }

    @Test func theColumnCoversEveryLastSet() {
        #expect(exercise(previous: ["60 × 12", "70 × 5", "70 × 5"], lastTimeSetCount: 3).previousColumnShowsLastTime)
        // An extra set with no previous changes nothing.
        #expect(exercise(previous: ["60 × 12", "70 × 5", "70 × 5", nil], lastTimeSetCount: 3).previousColumnShowsLastTime)
    }

    @Test func theLineStaysWhenTheColumnShowsLess() {
        // A set from last time is missing from the column (deleted during the session, shorter session today).
        #expect(!exercise(previous: ["60 × 12", "70 × 5"], lastTimeSetCount: 3).previousColumnShowsLastTime)
        // A session saved before has no count: it keeps its line.
        #expect(!exercise(previous: ["60 × 12", "70 × 5", "70 × 5"], lastTimeSetCount: nil).previousColumnShowsLastTime)
    }

    @Test func aSessionSavedBeforeStillDecodes() throws {
        let saved = exercise(previous: ["60 × 12"], lastTimeSetCount: nil)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        json.removeValue(forKey: "lastTimeSetCount")
        let decoded = try JSONDecoder().decode(LiveExercise.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.lastTimeSetCount == nil && decoded.lastTimeText == saved.lastTimeText)
    }
}
