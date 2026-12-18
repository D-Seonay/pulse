import Foundation
import PulseDomain
import Testing

/// Le modèle de pose des illustrations (#183) : interpolation, cinématique, garde-fous et décodage.
@Suite("Illustrations d'exercice")
struct ExerciseIllustrationTests {
    private let standing = PoseKeyframe(at: PosePoint(x: 50, y: 76.4), torso: -90, arms: [PoseArm(upper: 90, fore: 90)],
                                        legs: [PoseLeg(thigh: 90, shin: 90)])
    private let curled = PoseKeyframe(at: PosePoint(x: 50, y: 76.4), torso: -90, arms: [PoseArm(upper: 96, fore: -52)],
                                      legs: [PoseLeg(thigh: 90, shin: 90)])

    private func curl() -> ExerciseIllustration {
        ExerciseIllustration(id: "standing-curl", anchor: .ankleNear, start: standing, end: curled, load: [.joint(.handNear)],
                             description: LocalizedText(fr: "Monter la charge.", en: "Curl the weight."))
    }

    @Test("t = 0 donne le départ, t = 1 l'arrivée, t est borné")
    func interpolationEndpoints() {
        let start = standing.resolved(view: .side)
        let end = curled.resolved(view: .side)
        #expect(PoseKeyframe.interpolate(standing, curled, progress: 0, view: .side) == start)
        #expect(PoseKeyframe.interpolate(standing, curled, progress: 1, view: .side) == end)
        #expect(PoseKeyframe.interpolate(standing, curled, progress: -2, view: .side) == start)
        #expect(PoseKeyframe.interpolate(standing, curled, progress: 7, view: .side) == end)
        #expect(PoseKeyframe.interpolate(standing, curled, progress: .nan, view: .side) == start)
    }

    @Test("un angle va de sa valeur de départ à celle d'arrivée : le JSON fixe le sens, pas le plus court chemin")
    func interpolationFollowsTheWrittenDirection() {
        var from = standing
        var to = standing
        // Une traction : bras au-dessus de la tête (−88) jusqu'au long du corps (100), en passant devant (6), pas derrière la tête.
        from.arms = [PoseArm(upper: -88, fore: -90)]
        to.arms = [PoseArm(upper: 100, fore: -62)]
        let middle = PoseKeyframe.interpolate(from, to, progress: 0.5, view: .side)
        #expect(abs(middle.arms[0].upper - 6) < 0.001)
        from.torso = 170
        to.torso = 190
        #expect(abs(PoseKeyframe.interpolate(from, to, progress: 0.5, view: .side).torso - 180) < 0.001)
        let quarter = PoseKeyframe.interpolate(standing, curled, progress: 0.25, view: .side)
        #expect(abs((quarter.arms[0].fore) - (90 - 142 * 0.25)) < 0.001)
    }

    @Test("une pose implicite se remplit : second bras et seconde jambe, main, pied, échelles")
    func resolvedFillsDefaults() {
        let pose = standing.resolved(view: .side)
        #expect(pose.arms.count == 2 && pose.legs.count == 2)
        #expect(pose.arms[1] == pose.arms[0])
        #expect(pose.arms[0].hand == 90 && pose.arms[0].upperScale == 1)
        #expect(pose.legs[0].foot == 0)
        #expect(standing.resolved(view: .front).legs[0].foot == 90)
    }

    @Test("la cinématique pose l'ancrage où il faut et empile le corps")
    func kinematics() {
        let joints = PoseKinematics.joints(for: standing, view: .side, anchor: .ankleNear)
        #expect(joints[.ankleNear] == PosePoint(x: 50, y: 76.4))
        #expect(abs(joints[.hip].y - (76.4 - PoseProportions.shin - PoseProportions.thigh)) < 0.001)
        #expect(joints[.head].y < joints[.neck].y && joints[.neck].y < joints[.hip].y)
        #expect(joints[.toeNear].x > joints[.ankleNear].x)
        let front = PoseKinematics.joints(for: standing, view: .front, anchor: .hip)
        #expect(front[.shoulderNear].x < front[.shoulderFar].x)
        #expect(abs(front[.shoulderFar].x - front[.shoulderNear].x - 2 * PoseProportions.shoulderHalfWidth) < 0.001)
    }

    @Test("un point accroché suit son segment, puis les axes de la toile")
    func attachedPoints() {
        let joints = PoseKinematics.joints(for: standing, view: .side, anchor: .ankleNear)
        let hip = joints[.hip]
        // Le tronc monte : `along` monte, `across` part vers l'avant (la droite).
        let point = joints.point(.joint(.hip, PoseOffset(along: 2, across: 3, dx: 1, dy: -1)))
        #expect(abs(point.x - (hip.x + 3 + 1)) < 0.001)
        #expect(abs(point.y - (hip.y - 2 - 1)) < 0.001)
        #expect(joints.point(.fixed(PosePoint(x: 4, y: 5))) == PosePoint(x: 4, y: 5))
    }

    @Test("une pose debout et un curl sont plausibles, sans NaN, à chaque instant")
    func plausiblePoses() {
        #expect(PosePlausibility.issues(in: curl()).isEmpty)
        for step in 0...20 {
            let joints = PoseKinematics.joints(for: curl(), progress: Double(step) / 20)
            #expect(joints.points.values.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        }
    }

    @Test("les garde-fous attrapent un genou plié à l'envers, un coude hors amplitude, un NaN et le sol traversé")
    func implausiblePoses() {
        var backwards = standing
        backwards.legs = [PoseLeg(thigh: 90, shin: 40)]
        #expect(PosePlausibility.frameIssues(backwards, view: .side).contains { $0.hasPrefix("genou") })
        var elbow = standing
        elbow.arms = [PoseArm(upper: 90, fore: 270)]
        #expect(PosePlausibility.frameIssues(elbow, view: .side).contains { $0.hasPrefix("coude") })
        var broken = standing
        broken.torso = .nan
        #expect(PosePlausibility.frameIssues(broken, view: .side) == ["valeur non finie"])
        var sunk = curl()
        sunk.start.at = PosePoint(x: 50, y: 90)
        #expect(PosePlausibility.issues(in: sunk).contains { $0.contains("sous le sol") })
        #expect(PosePlausibility.kneeFlexion(PoseLeg(thigh: 10, shin: 115)) == 105)
        #expect(PosePlausibility.hipFlexion(PoseLeg(thigh: 0, shin: 90), torso: -90) == 90)
        #expect(PosePlausibility.shoulderFlexion(PoseArm(upper: -90, fore: -90), torso: -90) == 180)
    }

    @Test("les garde-fous regardent aussi les poses intermédiaires : un bras qui passe derrière la tête est refusé")
    func intermediatePosesAreChecked() {
        let hanging = PoseKeyframe(at: PosePoint(x: 54, y: 9), torso: -88, arms: [PoseArm(upper: -88, fore: -90)],
                                   legs: [PoseLeg(thigh: 100, shin: 140)])
        var top = hanging
        top.arms = [PoseArm(upper: 100, fore: -62, upperScale: 0.8)]
        let forward = ExerciseIllustration(id: "pull-up", anchor: .handNear, start: hanging, end: top,
                                           description: LocalizedText(fr: "Traction.", en: "Pull-up."))
        #expect(PosePlausibility.issues(in: forward).isEmpty)
        var behind = forward
        behind.end.arms = [PoseArm(upper: -260, fore: -62, upperScale: 0.8)]
        #expect(PosePlausibility.frameIssues(behind.end, view: .side).isEmpty)
        #expect(PosePlausibility.issues(in: behind).contains { $0.hasPrefix("t = 0,5 : coude") })
    }

    @Test("an abducted arm may look bent backwards from the side; the flag survives interpolation")
    func abductedArm() throws {
        let rack = PoseKeyframe(at: PosePoint(x: 52, y: 76.4), torso: -90, arms: [PoseArm(upper: 120, fore: -76, foreScale: 0.62)],
                                legs: [PoseLeg(thigh: 90, shin: 90)])
        #expect(PosePlausibility.frameIssues(rack, view: .side).contains { $0.hasPrefix("coude") })
        var abducted = rack
        abducted.arms = [PoseArm(upper: 120, fore: -76, foreScale: 0.62, abducted: true)]
        #expect(PosePlausibility.frameIssues(abducted, view: .side).isEmpty)
        var folded = abducted
        folded.arms = [PoseArm(upper: 120, fore: -60, abducted: true)]
        #expect(PosePlausibility.frameIssues(folded, view: .side).contains { $0.hasPrefix("coude") })
        let middle = PoseKeyframe.interpolate(standing, abducted, progress: 0.5, view: .side)
        #expect(middle.arms.allSatisfy { $0.abducted == true })
        let arm = try JSONDecoder().decode(PoseArm.self, from: Data(#"{"upper": 120, "fore": -76, "abducted": true}"#.utf8))
        #expect(arm.abducted == true)
    }

    @Test("le JSON se lit : points en tableau, articulations nommées ou décalées, champs facultatifs")
    func decoding() throws {
        let json = """
        {"id": "demo", "anchor": "ankleNear", "load": ["handNear", {"joint": "neck", "along": -1, "across": -3}, [10, 20]],
         "cables": [[66, 76]],
         "props": [{"kind": "pad", "from": [1, 2], "to": {"joint": "hip", "dy": 2}, "size": 3, "front": true}],
         "start": {"at": [50, 76.4], "torso": -90, "arms": [{"upper": 90, "fore": 90}], "legs": [{"thigh": 90, "shin": 90}]},
         "end": {"at": [50, 76.4], "torso": -90, "arms": [{"upper": 90, "fore": -50, "hand": -40}],
                 "legs": [{"thigh": 90, "shin": 90, "foot": 10}]},
         "description": {"fr": "Démo", "en": "Demo"}}
        """
        let illustration = try JSONDecoder().decode(ExerciseIllustration.self, from: Data(json.utf8))
        #expect(illustration.view == .side && illustration.floor == PoseCanvas.defaultFloor && illustration.showsLegs)
        #expect(illustration.load == [.joint(.handNear), .joint(.neck, PoseOffset(along: -1, across: -3)),
                                      .fixed(PosePoint(x: 10, y: 20))])
        #expect(illustration.props[0].to == .joint(.hip, PoseOffset(dy: 2)) && illustration.props[0].front)
        #expect(illustration.pivot == nil && illustration.cables == [PosePoint(x: 66, y: 76)])
        let encoded = try JSONEncoder().encode(illustration)
        #expect(try JSONDecoder().decode(ExerciseIllustration.self, from: encoded) == illustration)
    }

    @Test("un exercice sans illustration se décode toujours")
    func exerciseWithoutIllustration() throws {
        let json = """
        {"id": "x", "name": {"fr": "X"}, "primaryMuscles": ["chest"], "secondaryMuscles": [], "equipment": "barbell",
         "pattern": "horizontalPush", "region": "upper", "isCompound": true, "isUnilateral": false, "loadKind": "external",
         "defaultIncrementKg": 2.5, "defaultRestSeconds": 120, "cues": {"fr": []}, "mistakes": {"fr": []}, "alternatives": []}
        """
        let exercise = try JSONDecoder().decode(Exercise.self, from: Data(json.utf8))
        #expect(exercise.illustration == nil)
        let illustrated = try JSONDecoder().decode(Exercise.self, from: Data(json.replacingOccurrences(
            of: "\"alternatives\": []", with: "\"alternatives\": [], \"illustration\": \"flat-press\"").utf8))
        #expect(illustrated.illustration == "flat-press")
    }
}
