import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La carte musculaire de la fiche, puis une ligne par muscle sollicité : son rôle dans l'exercice (principal ou secondaire)
/// et ce qu'il fait. Toucher une ligne ouvre la fiche du muscle.
struct ExerciseMusclesCard: View {
    let info: ExerciseInfo
    let levels: [MuscleMapRegion: Int]
    let onOpen: (Muscle) -> Void
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let accent = PulsePalette.accent(for: theme).accent
        let muscles = info.primaryMuscles.map { ($0, true) } + info.secondaryMuscles.map { ($0, false) }
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                MuscleMapView(levels: levels, label: mapLabel, height: 170)
                    .frame(maxWidth: .infinity)
                ForEach(muscles.indices, id: \.self) { index in
                    let (muscle, isPrimary) = muscles[index]
                    if index > 0 {
                        Divider().overlay(PulsePalette.line)
                    }
                    row(muscle, isPrimary: isPrimary,
                        color: MuscleIntensity.color(level: isPrimary ? 4 : 2, accent: accent))
                }
            }
        }
    }

    private func row(_ muscle: Muscle, isPrimary: Bool, color: Color) -> some View {
        let role = isPrimary ? String(localized: "Principal", bundle: .module) : String(localized: "Secondaire", bundle: .module)
        let function = muscle.guide.function.localized
        return Button { onOpen(muscle) } label: {
            HStack(alignment: .center, spacing: PulseSpacing.md) {
                Circle()
                    .fill(color)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.sm) {
                        Text(muscle.localizedName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PulsePalette.text)
                        Text(role)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PulsePalette.muted)
                    }
                    Text(function)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: PulseMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(muscle.localizedName), \(role). \(function)", bundle: .module))
        .accessibilityHint(String(localized: "Ouvre la fiche du muscle", bundle: .module))
        .accessibilityAddTraits(.isButton)
    }

    private var mapLabel: String {
        let primary = info.primaryMuscles.map(\.localizedName).joined(separator: ", ")
        let secondary = info.secondaryMuscles.map(\.localizedName).joined(separator: ", ")
        return secondary.isEmpty
            ? String(localized: "Muscles sollicités. Principaux : \(primary).", bundle: .module)
            : String(localized: "Muscles sollicités. Principaux : \(primary). Secondaires : \(secondary).", bundle: .module)
    }
}
