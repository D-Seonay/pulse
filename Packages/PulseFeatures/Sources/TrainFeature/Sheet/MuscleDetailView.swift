import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La fiche d'un muscle : la silhouette où il est seul allumé, son emplacement et son rôle, deux conseils, ses séries des
/// 7 derniers jours face au repère de 10 à 20, puis les exercices où il est principal et ceux où il est secondaire. Toucher
/// un exercice ouvre sa fiche.
public struct MuscleDetailView: View {
    @State private var model: MuscleDetailModel
    @State private var opened: ExerciseReference?
    @State private var showsSecondary = false
    @Environment(\.pulseTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Au-delà, les exercices où le muscle aide se replient derrière « Voir les autres ».

    public init(model: MuscleDetailModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                ObsidianCard {
                    MuscleMapView(levels: MuscleIntensity.levels(weights: [model.muscle: 1]),
                                  label: String(localized: "Emplacement : \(model.muscle.localizedName)", bundle: .module),
                                  height: 240)
                        .frame(maxWidth: .infinity)
                }
                aboutCard
                tipsSection
                if let sets = model.weeklySets {
                    weekCard(sets)
                }
                exercisesSection(String(localized: "Muscle principal dans", bundle: .module), model.primaryExercises,
                                 empty: String(localized: "Aucun exercice du catalogue n'en fait son muscle principal.", bundle: .module))
                secondarySection
            }
            .padding(PulseMetrics.spacing)
        }
        .background(PulsePalette.background)
        .navigationTitle(model.muscle.localizedName)
        .pulseInlineTitle()
        .navigationDestination(item: $opened) { reference in
            ExerciseSheetView(model: model.sheet(for: reference))
        }
        .task { await model.load() }
    }

    private var aboutCard: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 14) {
                paragraph(String(localized: "Emplacement", bundle: .module), model.guide.anatomy.localized)
                Divider().overlay(PulsePalette.line)
                paragraph(String(localized: "Rôle", bundle: .module), model.guide.function.localized)
            }
        }
    }

    private func paragraph(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PulsePalette.muted)
                .textCase(.uppercase)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var tipsSection: some View {
        let tips = model.guide.tips.localized
        if !tips.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                PulseSectionHeader(String(localized: "Conseils", bundle: .module))
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(tips.indices, id: \.self) { index in
                            Label {
                                Text(tips[index])
                                    .font(.subheadline)
                                    .foregroundStyle(PulsePalette.text2)
                                    .fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: "scope")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(PulsePalette.text)
                                    .accessibilityHidden(true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }

    /// « 6 séries » sur une jauge qui va jusqu'au haut du repère, la plage de 10 à 20 marquée.
    private func weekCard(_ sets: Double) -> some View {
        let range = MuscleWeekLoad.recommendedWeeklySets
        let accent = Color(PulsePalette.accent(for: theme).accent)
        let text = Self.setsText(sets)
        return VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Tes 7 derniers jours", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(text)
                        .font(PulseFont.value(.title2))
                        .foregroundStyle(PulsePalette.text)
                    // Le rail a un bord en `muted` et la plage conseillée deux repères d'encre qui dépassent de la jauge : un fond
                    // pâle ne se voyait pas sur la carte (1,2:1).
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        ZStack(alignment: .leading) {
                            ZStack(alignment: .leading) {
                                Capsule().fill(PulsePalette.surface2)
                                Capsule().fill(accent)
                                    .frame(width: max(8, width * min(sets, range.upperBound) / range.upperBound))
                            }
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(PulsePalette.muted, lineWidth: 1))
                            .frame(height: 10)
                            ForEach([range.lowerBound, range.upperBound], id: \.self) { mark in
                                Rectangle()
                                    .fill(PulsePalette.ink)
                                    .frame(width: 2, height: 16)
                                    .offset(x: min(max(0, width * mark / range.upperBound - 1), width - 2))
                            }
                        }
                    }
                    .frame(height: 16)
                    .accessibilityHidden(true)
                    HStack {
                        Text(verbatim: "0")
                        Spacer()
                        Text(verbatim: "10")
                        Spacer()
                        Text(verbatim: "20")
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
                    Text(Self.weekComment(sets))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The exercises where the muscle only helps, folded behind « Voir les 5 exercices où il aide ».
    @ViewBuilder
    private var secondarySection: some View {
        let all = model.secondaryExercises
        if !all.isEmpty {
            if showsSecondary {
                exercisesSection(String(localized: "Muscle secondaire dans", bundle: .module), all, empty: "")
            }
            Button(showsSecondary ? String(localized: "Masquer les exercices où il aide", bundle: .module)
                       : Self.helpsText(all.count)) {
                PulseMotion.perform(.default, reduceMotion: reduceMotion) { showsSecondary.toggle() }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    @ViewBuilder
    private func exercisesSection(_ title: String, _ exercises: [ExerciseInfo], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(title)
            if exercises.isEmpty, !empty.isEmpty {
                Text(empty)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            }
            if !exercises.isEmpty {
                PulseListCard {
                    ForEach(exercises) { exercise in
                        Button { opened = exercise.reference } label: { row(exercise) }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(detail(of: exercise).map { "\(exercise.name), \($0)" } ?? exercise.name)
                            .accessibilityHint(String(localized: "Ouvre la fiche de l'exercice", bundle: .module))
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
        }
    }

    private func row(_ exercise: ExerciseInfo) -> some View {
        HStack(spacing: PulseSpacing.md) {
            ExerciseIllustrationChip(illustration: exercise.illustration, equipment: exercise.equipment,
                                     fallbackSystemName: exercise.pattern.symbolName)
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                Text(exercise.name)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                    .multilineTextAlignment(.leading)
                if let detail = detail(of: exercise) {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.muted)
                .accessibilityHidden(true)
        }
        .pulseListRow()
    }

    /// « Barre · fait le 26 oct. » for an exercise done this past year, else the equipment alone.
    private func detail(of exercise: ExerciseInfo) -> String? {
        let equipment = exercise.equipment.localizedName
        guard let date = model.lastDone[exercise.reference] else { return equipment }
        return String(localized: "\(equipment) · fait le \(Self.shortDate(date, calendar: model.calendar))", bundle: .module)
    }

    /// « 26 oct. ».
    static func shortDate(_ date: Date, calendar: Calendar) -> String {
        PulseDateText.formatted(date, calendar: calendar, french: "d MMM", template: "dMMM")
    }

    /// « Voir les 5 exercices où il aide », « Voir l'exercice où il aide ».
    static func helpsText(_ count: Int) -> String {
        count == 1 ? String(localized: "Voir l'exercice où il aide", bundle: .module)
            : String(localized: "Voir les \(count) exercices où il aide", bundle: .module)
    }

    // MARK: - Textes

    /// « 0 série », « 1,5 série », « 4,5 séries » ; en anglais, le singulier pour 1 seulement.
    static func setsText(_ sets: Double) -> String {
        let number = sets.formatted(.number.precision(.fractionLength(0...1)).locale(PulseLocale.current))
        let singular = PulseLocale.isFrench(PulseLocale.current) ? sets < 2 : sets == 1
        return singular ? String(localized: "\(number) série", bundle: .module) : String(localized: "\(number) séries", bundle: .module)
    }

    static func weekComment(_ sets: Double) -> String {
        let range = MuscleWeekLoad.recommendedWeeklySets
        let position = if sets == 0 {
            String(localized: "Aucune série ces 7 derniers jours.", bundle: .module)
        } else if sets < range.lowerBound {
            String(localized: "Sous le repère de 10 à 20 séries par semaine pour progresser.", bundle: .module)
        } else if sets <= range.upperBound {
            String(localized: "Dans le repère de 10 à 20 séries par semaine pour progresser.", bundle: .module)
        } else {
            String(localized: "Au-dessus de 20 séries par semaine : surveille la récupération.", bundle: .module)
        }
        return position + " " + String(localized: "Une série en muscle secondaire compte pour une demie.", bundle: .module)
    }
}
