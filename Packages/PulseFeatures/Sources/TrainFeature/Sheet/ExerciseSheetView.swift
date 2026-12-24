import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// An exercise's detail screen (spec M4 §10.2): technique, progression, alternatives. It shows in a navigation stack,
/// where tapping an alternative pushes its detail screen.
public struct ExerciseSheetView: View {
    @State private var model: ExerciseSheetModel
    @State private var opened: ExerciseReference?
    @State private var openedMuscle: Muscle?
    @State private var isEditing = false
    @State private var hasLoaded = false
    @Environment(\.dismiss) private var dismiss

    /// The model is kept by the screen: the first one received wins, as `@State` requires.
    public init(model: ExerciseSheetModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if model.info != nil {
                    Picker(String(localized: "Sections de la fiche", bundle: .module), selection: $model.tab) {
                        ForEach(ExerciseSheetTab.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.bad)
                    }
                    if let note = model.pinnedNote {
                        Label(note, systemImage: "pin.fill")
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .accessibilityLabel(String(localized: "Note de la dernière séance : \(note)", bundle: .module))
                    }
                    pane
                } else if hasLoaded {
                    Text(String(localized: "Cet exercice est introuvable.", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                } else {
                    ProgressView()
                        .accessibilityLabel(String(localized: "Chargement de la fiche", bundle: .module))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .background(PulsePalette.background)
        .navigationTitle(model.info?.name ?? String(localized: "Exercice", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            if model.info != nil {
                ToolbarItem(placement: .primaryAction) {
                    FavoriteStar(name: model.info?.name ?? "", isFavorite: model.isFavorite) {
                        Task { await model.toggleFavorite() }
                    }
                    .accessibilityIdentifier(TrainIdentifiers.sheetFavorite)
                }
            }
            if model.userExercise != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button(String(localized: "Modifier", bundle: .module)) { isEditing = true }
                }
            }
        }
        .navigationDestination(item: $opened) { reference in
            ExerciseSheetView(model: model.sheet(for: reference))
        }
        .navigationDestination(item: $openedMuscle) { muscle in
            MuscleDetailView(model: model.muscleDetail(for: muscle))
        }
        .sheet(isPresented: $isEditing) {
            NavigationStack {
                if let editor = model.editor() {
                    CustomExerciseForm(model: editor, onSaved: { _ in Task { await model.load() } }, onArchived: { dismiss() })
                }
            }
        }
        .pulseAnnounceError(model.errorMessage)
        .task {
            await model.load()
            hasLoaded = true
        }
    }

    @ViewBuilder
    private var pane: some View {
        switch model.tab {
        case .technique:
            TechniquePane(model: model) { openedMuscle = $0 }
        case .progression:
            ProgressionPane(model: model) { opened = $0 }
        case .alternatives:
            AlternativesPane(base: model.info, alternatives: model.alternatives) { opened = $0 }
        }
    }
}

private extension ExerciseSheetTab {
    var title: String {
        switch self {
        case .technique: String(localized: "Technique", bundle: .module)
        case .progression: String(localized: "Progression", bundle: .module)
        case .alternatives: String(localized: "Alternatives", bundle: .module)
        }
    }
}

// MARK: - Technique

/// The figure doing the movement (#183), the pain reminder, the cues and the mistakes to avoid, then the muscle map with
/// each muscle's role, the equipment and the movement plane, and the grips and variants with what they change.
/// A custom exercise only has what it owns: no illustration, no variants, no cues, no mistakes.
private struct TechniquePane: View {
    let model: ExerciseSheetModel
    let onOpenMuscle: (Muscle) -> Void
    /// The cue number circle follows the text, which grows with Dynamic Type.
    @ScaledMetric(relativeTo: .footnote) private var cueBadge: CGFloat = 26

    var body: some View {
        if let info = model.info {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if let illustration = info.illustration {
                    ObsidianCard {
                        ExerciseIllustrationView(illustration: illustration, equipment: info.equipment,
                                                 highlighted: info.primaryMuscles)
                            .frame(maxWidth: .infinity)
                            .frame(height: 210)
                    }
                }
                if let reminder = model.painReminder {
                    painCard(reminder)
                }
                // What is read at the gym comes first: the cues and the mistakes, right under the figure.
                if let content = info.content {
                    cues(content.cues.localized)
                    mistakes(content.mistakes.localized)
                }
                ExerciseMusclesCard(info: info, levels: model.muscleLevels, onOpen: onOpenMuscle)
                facts(info)
                if let content = info.content {
                    ExerciseVariantsSection(variants: content.variants)
                }
            }
        }
    }

    private func facts(_ info: ExerciseInfo) -> some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 8) {
                fact(String(localized: "Matériel", bundle: .module), info.equipment.localizedName)
                fact(String(localized: "Famille de mouvement", bundle: .module), info.pattern.localizedName)
                fact(String(localized: "Charge", bundle: .module), info.loadKind.localizedName)
            }
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func cues(_ cues: [String]) -> some View {
        if !cues.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                PulseSectionHeader(String(localized: "Consignes qui comptent", bundle: .module))
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(cues.indices, id: \.self) { index in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(verbatim: "\(index + 1)")
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(PulsePalette.text)
                                    .frame(width: cueBadge, height: cueBadge)
                                    .background(PulsePalette.surface2, in: Circle())
                                    .accessibilityHidden(true)
                                Text(cues[index])
                                    .font(.subheadline)
                                    .foregroundStyle(PulsePalette.text2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel(String(localized: "Consigne \(index + 1) : \(cues[index])", bundle: .module))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func mistakes(_ mistakes: [String]) -> some View {
        if !mistakes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                PulseSectionHeader(String(localized: "À éviter", bundle: .module))
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(mistakes.indices, id: \.self) { index in
                            Label {
                                Text(mistakes[index])
                                    .font(.subheadline)
                                    .foregroundStyle(PulsePalette.text2)
                                    .fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(PulsePalette.muted)
                                    .accessibilityHidden(true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }

    private func painCard(_ reminder: String) -> some View {
        ObsidianCard {
            Label {
                Text(reminder)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                // The declared pain is the real risk on the detail screen: it takes the signal color, the technique mistakes take ink.
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(PulsePalette.signal)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
