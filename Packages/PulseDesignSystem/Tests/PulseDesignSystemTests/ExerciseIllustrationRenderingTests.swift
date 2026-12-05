import Foundation
import PulseDomain
import PulseLocaleTesting
import SwiftUI
import Testing

@testable import PulseDesignSystem

/// Le dessin des illustrations (#183) : la boucle, le cadrage, la trame et les muscles soulignés.
@Suite("Dessin des illustrations")
struct ExerciseIllustrationRenderingTests {
    private let pose = PoseKeyframe(at: PosePoint(x: 50, y: 76.4), torso: -90, arms: [PoseArm(upper: 90, fore: 90)],
                                    legs: [PoseLeg(thigh: 90, shin: 90)])

    private func curl() -> ExerciseIllustration {
        var end = pose
        end.arms = [PoseArm(upper: 96, fore: -52)]
        return ExerciseIllustration(id: "standing-curl", anchor: .ankleNear, start: pose, end: end, load: [.joint(.handNear)],
                                    cables: [PosePoint(x: 66, y: 76)],
                                    description: LocalizedText(fr: "Monter la charge.", en: "Curl the weight."))
    }

    @Test("la boucle part du départ, marque une pause à l'arrivée et revient, en douceur")
    func loopPhase() {
        let period = ExerciseIllustrationView.period
        #expect(ExerciseIllustrationView.phase(at: 0) == 0)
        #expect(ExerciseIllustrationView.phase(at: period * 0.5) == 1)
        #expect(ExerciseIllustrationView.phase(at: period) == 0)
        #expect(ExerciseIllustrationView.phase(at: -period * 0.5) == 1)
        #expect(ExerciseIllustrationView.phase(at: .infinity) == 0)
        let going = ExerciseIllustrationView.phase(at: period * 0.3)
        let back = ExerciseIllustrationView.phase(at: period * 0.7)
        #expect(going > 0 && going < 1 && abs(going - back) < 1e-9)
        let samples = stride(from: 0.0, through: period * 2, by: period / 97).map(ExerciseIllustrationView.phase(at:))
        #expect(samples.allSatisfy { (0...1).contains($0) })
    }

    @Test("le cadre suit le mouvement, matériel compris, sans le montant de la poulie")
    func boundsFollowTheMovement() {
        let still = ExerciseIllustration(id: "still", anchor: .ankleNear, start: pose, end: pose,
                                         description: LocalizedText(fr: "Debout.", en: "Standing."))
        let curlBounds = IllustrationRenderer.bounds(for: curl(), equipment: .barbell)
        let stillBounds = IllustrationRenderer.bounds(for: still, equipment: .bodyweight)
        #expect(curlBounds.width > stillBounds.width)
        #expect(curlBounds.minY > 0 && curlBounds.maxY <= PoseCanvas.defaultFloor + 3.01)
        let cable = IllustrationRenderer.bounds(for: curl(), equipment: .cable)
        #expect(cable.minY == curlBounds.minY)
        let transform = IllustrationRenderer.transform(fitting: curlBounds, in: CGSize(width: 300, height: 200))
        let fitted = curlBounds.applying(transform)
        #expect(fitted.minX >= -0.01 && fitted.maxX <= 300.01 && fitted.minY >= -0.01 && fitted.maxY <= 200.01)
    }

    @Test("chaque muscle souligne un segment, le matériel suit l'exercice")
    func highlightsAndEquipment() {
        #expect(IllustrationRenderer.segments(for: Set(Muscle.allCases)).isSubset(of: Set(IllustrationSegment.allCases)))
        #expect(IllustrationRenderer.segments(for: [.biceps, .triceps]) == [.upperArm])
        #expect(IllustrationRenderer.segments(for: [.quads, .calves]) == [.thigh, .shin])
        let joints = PoseKinematics.joints(for: curl(), progress: 0)
        let bodyweight = IllustrationEquipment.strokes(for: curl(), joints: joints, equipment: .bodyweight)
        let barbell = IllustrationEquipment.strokes(for: curl(), joints: joints, equipment: .barbell)
        let cable = IllustrationEquipment.strokes(for: curl(), joints: joints, equipment: .cable)
        #expect(bodyweight.count == 1)
        #expect(barbell.count == 4)
        #expect(cable.contains { !$0.framed && $0.style == .line })
    }

    @Test("la trame se cale sur une seule grille et respecte le niveau")
    func halftoneDots() {
        let rect = CGRect(x: 10, y: 10, width: 30, height: 20)
        let full = IllustrationRenderer.dots(in: rect, spacing: 4, level: 1)
        let faint = IllustrationRenderer.dots(in: rect, spacing: 4, level: 0.25)
        #expect(!full.isEmpty && full.boundingRect.width > faint.boundingRect.width - 4)
        #expect(IllustrationRenderer.dots(in: rect, spacing: 4, level: 0).isEmpty)
        #expect(IllustrationRenderer.dots(in: .zero, spacing: 4, level: 1).isEmpty)
        let shifted = IllustrationRenderer.dots(in: rect.offsetBy(dx: 2, dy: 0), spacing: 4, level: 1)
        // Les rangées se décalent d'un demi-pas : deux morceaux voisins tombent toujours sur les mêmes colonnes.
        let offset = abs(full.boundingRect.minX - shifted.boundingRect.minX)
        #expect(abs(offset / 2 - (offset / 2).rounded()) < 1e-9)
    }

    @Test("une capsule effilée couvre ses deux bouts")
    func capsule() {
        let shape = IllustrationBody.capsule(PosePoint(x: 0, y: 0), 3, PosePoint(x: 10, y: 0), 1.5)
        #expect(shape.contains(CGPoint(x: -2.5, y: 0)) && shape.contains(CGPoint(x: 11, y: 0)) && shape.contains(CGPoint(x: 5, y: 1.5)))
        #expect(!shape.contains(CGPoint(x: 11, y: 2)))
        let degenerate = IllustrationBody.capsule(PosePoint(x: 0, y: 0), 3, PosePoint(x: 0.5, y: 0), 1)
        #expect(degenerate.boundingRect.width == 6)
    }

    @Test("VoiceOver lit la description dans la langue de l'app")
    func spokenLabel() {
        #expect(ExerciseIllustrationView.spokenLabel(curl()) == "Illustration du mouvement : Monter la charge.")
        AppLanguage.inEnglish {
            #expect(ExerciseIllustrationView.spokenLabel(curl()) == "Movement illustration: Curl the weight.")
        }
    }
}
