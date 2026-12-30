import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Under an exercise's name: its note (carried over from last time, at the top, editable with a tap), its superset, « Dernière
/// fois », the day's drop with « Remettre », what the day changed, the RPE cap, then « Voir le mouvement », which unfolds
/// the exercise's figure (#183).
struct LiveExerciseDetails: View {
    let exercise: LiveExercise
    /// The exercise's place in its superset, `nil` outside a group.
    var superset: SupersetPlace?
    /// The exercise's illustration and what it highlights; `nil` for an exercise without an illustration.
    var movement: LiveMovement?
    let onEditNote: () -> Void
    /// Opens the plate calculator; `nil` outside barbell exercises.
    var onShowPlates: (() -> Void)?
    let onRestore: () -> Void
    @State private var isShowingMovement = false
    @Environment(\.pulseTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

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
        if let superset {
            supersetBadge(superset, accent: accent)
        }
        // The « Précédent » column already shows each set of last time: the line only helps when last time had more sets.
        if let lastTime = exercise.lastTimeText, !exercise.previousColumnShowsLastTime {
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
                Text(LiveExerciseCard.dayNoteText(dayNote, exercise: exercise.name))
            } icon: {
                Image(systemName: "sparkles").accessibilityHidden(true)
            }
            .font(.footnote)
            .foregroundStyle(accent)
        }
        if let cap = exercise.rpeCap {
            Text(LiveExerciseCard.rpeCapText(cap)).font(.footnote.weight(.semibold)).foregroundStyle(PulsePalette.warn)
        }
        if movement != nil || onShowPlates != nil {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { movementAndPlates }
                VStack(alignment: .leading, spacing: 0) { movementAndPlates }
            }
        }
        if let movement {
            if isShowingMovement {
                // Three round trips then the starting pose: the session does not run the animation endlessly.
                ExerciseIllustrationView(illustration: movement.illustration, equipment: movement.equipment,
                                         highlighted: movement.primaryMuscles, loops: Self.movementLoops)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .pulseTransition(.opacity)
            }
        }
    }

    /// The « Super set A1 » badge, filled, then « avec Flexion des poignets »: the group is visible at a glance. At
    /// accessibility sizes, the neighbors go below the badge.
    ///
    /// The badge is a plain `HStack`, not a `Label`: in a list row, the list's label style gave the icon a column of its own
    /// and left the title no width: the capsule grew into a tall pill that held only the link icon.
    private func supersetBadge(_ superset: SupersetPlace, accent: Color) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            HStack(spacing: 4) {
                Image(systemName: "link")
                Text(LiveExerciseCard.supersetText(label: superset.label))
            }
            .font(.caption.weight(.bold))
            .lineLimit(1)
            .foregroundStyle(Color(PulsePalette.accent(for: theme).accentInk))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(accent))
            .fixedSize()
            if let partners = LiveExerciseCard.supersetPartnersText(superset.partners) {
                Text(partners)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LiveExerciseCard.supersetSpokenText(superset))
    }

    @ViewBuilder
    private var movementAndPlates: some View {
        if movement != nil { movementToggle }
        if let onShowPlates { platesButton(onShowPlates) }
    }

    /// « Disques à charger »: the plate calculator, on barbell exercises.
    private func platesButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(String(localized: "Disques à charger", bundle: .module))
            } icon: {
                Image(systemName: "circle.circle").accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PulsePalette.text2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    /// « Voir le mouvement » / « Masquer le mouvement »: the figure stays collapsed so as not to lengthen the list.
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

    /// The round trips played in the session before the figure stops; collapsing then expanding restarts it.
    static let movementLoops = 3

    nonisolated static func movementToggleHint(isShowing: Bool) -> String {
        isShowing ? String(localized: "Masque la silhouette", bundle: .module)
            : String(localized: "Montre une silhouette qui fait le mouvement", bundle: .module)
    }

    nonisolated static func movementToggleText(isShowing: Bool) -> String {
        isShowing ? String(localized: "Masquer le mouvement", bundle: .module)
            : String(localized: "Voir le mouvement", bundle: .module)
    }

    /// « Reprise après 5 semaines : −15 % » and « Remettre 80 kg »: the drop stays a suggestion.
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

    /// « Remettre 80 kg » (« Remettre 175 lb » in pounds), or « Remettre les charges » when the sets did not all have the
    /// same one.
    nonisolated static func restoreText(_ drop: LiveLoadDrop, units: PulseUnits = .current) -> String {
        guard let weight = drop.originalWeightKg else { return String(localized: "Remettre les charges", bundle: .module) }
        return String(localized: "Remettre \(units.weight(weight, maxFractionDigits: 2))", bundle: .module)
    }
}

/// What the session shows of the movement of a catalog exercise: its illustration, its equipment, its main muscles.
struct LiveMovement: Equatable {
    let illustration: ExerciseIllustration
    let equipment: Equipment
    let primaryMuscles: [Muscle]

    /// The movement of a catalog exercise that has an illustration; `nil` for a user exercise or one without a drawing.
    init?(reference: ExerciseReference, library: ContentLibrary) {
        guard let id = reference.contentID, let exercise = library.exercise(id: id),
              let illustration = library.illustration(for: exercise) else { return nil }
        self.illustration = illustration
        equipment = exercise.equipment
        primaryMuscles = exercise.primaryMuscles
    }
}
