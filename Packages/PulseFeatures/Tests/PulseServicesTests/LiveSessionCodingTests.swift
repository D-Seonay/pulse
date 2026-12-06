import Foundation
import PulseDomain
import PulseServices
import Testing

struct LiveSessionCodingTests {
    private typealias Fix = LiveFixtures

    private func session() -> LiveSession {
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.plank, order: 1, sets: 1, reps: 30...60)])
        var session = Fix.session(Fix.launch(day, .normal), history: [Fix.bench: Fix.rampingBench])
        session.exercises[0].sets[0].completedAt = .t1
        session.exercises[0].sets[0].weightKg = 65
        session.exercises[0].sets[0].isEdited = true
        session.exercises[0].sets[0].rpe = 8.5
        session.rest = LiveRest(startedAt: .t1, endsAt: .t2, exerciseID: session.exercises[0].id)
        return session
    }

    @Test func aSnapshotRoundTripsAndRejectsAnUnknownFormat() throws {
        let session = session()
        let data = try session.encoded()
        #expect(try JSONDecoder().decode(LiveSession.self, from: data) == session)
        #expect(LiveSession.decode(data) == session)

        var future = session
        future.formatVersion = 99
        #expect(LiveSession.decode(try future.encoded()) == nil)
    }

    /// Une séance enregistrée avant M8 n'a pas les textes parlés : elle se relit, sans eux.
    @Test func aSnapshotSavedBeforeTheSpokenTextsStillDecodes() throws {
        let session = session()
        #expect(session.exercises[0].lastTimeSpoken != nil && session.exercises[0].sets.contains { $0.previousSpoken != nil })
        var json = try #require(try JSONSerialization.jsonObject(with: session.encoded()) as? [String: Any])
        var exercises = try #require(json["exercises"] as? [[String: Any]])
        for index in exercises.indices {
            exercises[index]["lastTimeSpoken"] = nil
            var sets = try #require(exercises[index]["sets"] as? [[String: Any]])
            for setIndex in sets.indices { sets[setIndex]["previousSpoken"] = nil }
            exercises[index]["sets"] = sets
        }
        json["exercises"] = exercises
        let old = try JSONSerialization.data(withJSONObject: json)
        #expect(String(bytes: old, encoding: .utf8)?.contains("Spoken") == false)

        var expected = session
        for index in expected.exercises.indices {
            expected.exercises[index].lastTimeSpoken = nil
            for setIndex in expected.exercises[index].sets.indices {
                expected.exercises[index].sets[setIndex].previousSpoken = nil
            }
        }
        #expect(LiveSession.decode(old) == expected)
    }

    @Test func anUnreadableSnapshotIsNil() throws {
        #expect(LiveSession.decode(Data("pas du JSON".utf8)) == nil)
        #expect(LiveSession.decode(Data("{}".utf8)) == nil)
        #expect(LiveSession.decode(Data()) == nil)
        // Format connu mais contenu tronqué.
        #expect(LiveSession.decode(Data("{\"formatVersion\":1}".utf8)) == nil)
    }

    @Test func aFutureFormatIsRejectedEvenWhenItsShapeChanged() {
        #expect(LiveSession.decode(Data("{\"formatVersion\":2,\"exercises\":\"autre chose\"}".utf8)) == nil)
    }

    @Test func theCurrentFormatIsOne() {
        #expect(LiveSession.currentFormat == 1 && session().formatVersion == 1)
    }

    /// Une séance enregistrée avant la montre n'a pas `watchWorkoutBeganAt` : elle se relit, au même format.
    @Test func snapshotWithoutWatchFieldStillDecodes() throws {
        let data = Data(frozenSnapshot.utf8)
        let decoded = try #require(LiveSession.decode(data))
        #expect(decoded.formatVersion == 1 && decoded.watchWorkoutBeganAt == nil && LiveSession.currentFormat == 1)
        var withWatch = decoded
        withWatch.watchWorkoutBeganAt = .t1
        #expect(LiveSession.decode(try withWatch.encoded())?.watchWorkoutBeganAt == .t1)
    }

    /// Le JSON d'une séance de la forme d'avant la montre, figé : aucune clé watchWorkoutBeganAt, formatVersion 1.
    private let frozenSnapshot = #"""
    {
      "appliedAdjustments": [
        {
          "kind": "rest",
          "reason": "Repos rallongés de 15 secondes",
          "value": 15
        },
        {
          "kind": "load",
          "reason": "Développé couché à la barre : +2,5 kg sur 1 série, 12 répétitions atteintes la dernière fois",
          "value": 2.5
        }
      ],
      "exercises": [
        {
          "barType": "olympic",
          "dayNote": "Développé couché à la barre : +2,5 kg sur 1 série, 12 répétitions atteintes la dernière fois, repos 1:45",
          "exercise": {
            "content": "bench-press-barbell"
          },
          "id": "100BB2E9-61DD-438D-B97B-30B2C10FD7DA",
          "incrementKg": 2.5,
          "isBarbell": true,
          "lastTimeSpoken": "Dernière fois : 60 kilos, 12 répétitions, puis 70 kilos, 5 répétitions, puis 5 répétitions",
          "lastTimeText": "Dernière fois 60 × 12 · 70 × 5 · 5",
          "loadKind": "external",
          "name": "Développé couché à la barre",
          "restSeconds": 105,
          "sets": [
            {
              "goal": {
                "isIncrease": true,
                "reps": 10,
                "weightKg": 62.5
              },
              "id": "9EF86F7F-3A09-4A48-8794-16E25B71BE4C",
              "isEdited": false,
              "previous": "60 × 12",
              "previousSpoken": "60 kilos, 12 répétitions",
              "proposed": {
                "isIncrease": true,
                "reps": 10,
                "weightKg": 62.5
              },
              "reps": 10,
              "setType": "working",
              "weightKg": 62.5
            }
          ],
          "tracksDuration": false
        }
      ],
      "formatVersion": 1,
      "id": "F185A153-0816-4CD5-B941-A21605CA5240",
      "lastActionAt": 815295600,
      "policy": {
        "allowsIncrease": true
      },
      "refusedAdjustments": [],
      "routineDayID": "67620DC1-07A8-4E45-AE4B-30A2FC0C8EE6",
      "startedAt": 815295600,
      "title": "Push"
    }
    """#
}
