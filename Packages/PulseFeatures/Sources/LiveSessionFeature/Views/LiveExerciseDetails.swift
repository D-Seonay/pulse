import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Sous le nom d'un exercice : sa note (reprise de la dernière fois, en tête, modifiable d'un appui), son super set, « Dernière
/// fois », la baisse du jour avec « Remettre », ce que le jour a changé, le RPE plafond, puis « Voir le mouvement », qui déplie
/// la silhouette de l'exercice (#183).
struct LiveExerciseDetails: View {
    let exercise: LiveExercise
    /// « A2 » : le repère de l'exercice dans son super set, `nil` hors groupe.
    var supersetLabel: String?
    /// L'illustration de l'exercice et ce qu'elle souligne ; `nil` pour un exercice sans illustration.
    var movement: LiveMovement?
    let onEditNote: () -> Void
    let onRestore: () -> Void
    @State private var isShowingMovement = false
    @Environment(\.pulseTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let accent = Color(PulsePalette.accent(for: theme).accent)
        if let note = exercise.note {
            Button(action: onEditNote) {
                Label {
                    Text(note).multilineTextAlignment(.leading)
                } icon: {
                    Image(systemName: "pin.fill").accessibilityHidden(true)
                }
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Note : \(note)", bundle: .module))
            .accessibilityHint(String(localized: "Modifie la note", bundle: .module))
        }
        if let supersetLabel {
            Text(LiveExerciseCard.supersetText(label: supersetLabel))
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
        }
        if let lastTime = exercise.lastTimeText {
            Text(lastTime)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .accessibilityLabel(exercise.lastTimeSpoken ?? lastTime)
        }
        if let drop = exercise.loadDrop {
            loadDrop(drop, accent: accent)
        }
        if let dayNote = exercise.dayNote {
            Label {
                Text(dayNote)
            } icon: {
                Image(systemName: "sparkles").accessibilityHidden(true)
            }
            .font(.footnote)
            .foregroundStyle(accent)
        }
        if let cap = exercise.rpeCap {
            Text(LiveExerciseCard.rpeCapText(cap)).font(.footnote.weight(.semibold)).foregroundStyle(PulsePalette.warn)
        }
        if let movement {
            movementToggle
            if isShowingMovement {
                // Trois allers-retours puis la pose de départ : la séance ne fait pas tourner l'animation sans fin.
                ExerciseIllustrationView(illustration: movement.illustration, equipment: movement.equipment,
                                         highlighted: movement.primaryMuscles, loops: Self.movementLoops)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .pulseTransition(.opacity)
            }
        }
    }

    /// « Voir le mouvement » / « Masquer le mouvement » : la silhouette reste repliée pour ne pas allonger la liste.
    private var movementToggle: some View {
        Button {
            PulseMotion.perform(.snappy(duration: 0.25), reduceMotion: reduceMotion) { isShowingMovement.toggle() }
        } label: {
            Label {
                Text(Self.movementToggleText(isShowing: isShowingMovement))
            } icon: {
                Image(systemName: isShowingMovement ? "chevron.up" : "figure.strengthtraining.traditional")
                    .accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PulsePalette.text2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityHint(Self.movementToggleHint(isShowing: isShowingMovement))
    }

    /// Les allers-retours joués en séance avant que la silhouette s'arrête ; replier puis déplier la relance.
    static let movementLoops = 3

    nonisolated static func movementToggleHint(isShowing: Bool) -> String {
        isShowing ? String(localized: "Masque la silhouette", bundle: .module)
            : String(localized: "Montre une silhouette qui fait le mouvement", bundle: .module)
    }

    nonisolated static func movementToggleText(isShowing: Bool) -> String {
        isShowing ? String(localized: "Masquer le mouvement", bundle: .module)
            : String(localized: "Voir le mouvement", bundle: .module)
    }

    /// « Reprise après 5 semaines : −15 % » et « Remettre 80 kg » : la baisse reste une proposition.
    private func loadDrop(_ drop: LiveLoadDrop, accent: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { dropLine(drop, accent: accent); restoreButton(drop) }
            VStack(alignment: .leading, spacing: 4) { dropLine(drop, accent: accent); restoreButton(drop) }
        }
    }

    private func dropLine(_ drop: LiveLoadDrop, accent: Color) -> some View {
        Label {
            Text(drop.text)
        } icon: {
            Image(systemName: "arrow.down.right").accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(accent)
    }

    private func restoreButton(_ drop: LiveLoadDrop) -> some View {
        Button(action: onRestore) {
            Text(Self.restoreText(drop))
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityHint(String(localized: "Reprend les charges de la dernière fois sur les séries qui restent",
                                  bundle: .module))
    }

    /// « Remettre 80 kg » (« Remettre 175 lb » en livres), ou « Remettre les charges » quand les séries n'avaient pas toutes la
    /// même.
    nonisolated static func restoreText(_ drop: LiveLoadDrop, units: PulseUnits = .current) -> String {
        guard let weight = drop.originalWeightKg else { return String(localized: "Remettre les charges", bundle: .module) }
        return String(localized: "Remettre \(units.weight(weight, maxFractionDigits: 2))", bundle: .module)
    }
}

/// Ce que la séance montre du mouvement d'un exercice du catalogue : son illustration, son matériel, ses muscles principaux.
struct LiveMovement: Equatable {
    let illustration: ExerciseIllustration
    let equipment: Equipment
    let primaryMuscles: [Muscle]

    /// Le mouvement d'un exercice du catalogue qui a une illustration ; `nil` pour un exercice de l'utilisateur ou sans dessin.
    init?(reference: ExerciseReference, library: ContentLibrary) {
        guard let id = reference.contentID, let exercise = library.exercise(id: id),
              let illustration = library.illustration(for: exercise) else { return nil }
        self.illustration = illustration
        equipment = exercise.equipment
        primaryMuscles = exercise.primaryMuscles
    }
}
