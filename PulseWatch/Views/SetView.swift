import PulseWatchLink
import SwiftUI

/// La série à faire (spec V2c §4.3) : l'exercice, « Série 2 sur 4 », les valeurs réglables à la couronne, « Valider » en pleine
/// largeur, puis la FC et la durée de la séance. Écran toujours allumé : une version épurée, sans commande ni secondes.
struct SetView: View {
    let model: WatchSessionModel

    var body: some View {
        if let state = model.state, let set = state.current {
            SetScreen(model: model, state: state, set: set)
        }
    }
}

/// Les valeurs affichées : modifiées sur la montre, sinon celles de l'iPhone. Les textes viennent de `WatchSessionText`.
struct SetValues {
    let set: WatchSet
    let unit: WatchWeightUnit
    let weightKg: Double?
    let reps: Int?
    let durationSeconds: Int?
    private let editedOnWatch: Set<WatchValueField>

    @MainActor
    init(model: WatchSessionModel, set: WatchSet, unit: WatchWeightUnit) {
        self.set = set
        self.unit = unit
        weightKg = model.editedWeightKg ?? set.weightKg
        reps = model.editedReps ?? set.reps
        durationSeconds = model.editedDurationSeconds ?? set.durationSeconds
        var edited: Set<WatchValueField> = []
        if model.editedWeightKg != nil { edited.insert(.weight) }
        if model.editedReps != nil { edited.insert(.reps) }
        if model.editedDurationSeconds != nil { edited.insert(.duration) }
        editedOnWatch = edited
    }

    var fields: [WatchValueField] { WatchCrownStepper.fields(in: set) }

    var canValidate: Bool {
        WatchCrownStepper.canValidate(weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, in: set)
    }

    var spokenSet: String {
        WatchSessionText.spokenSet(set, weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, unit: unit)
    }

    func text(_ field: WatchValueField) -> String {
        WatchSessionText.fieldText(field, in: set, weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, unit: unit)
    }

    func spoken(_ field: WatchValueField) -> String {
        WatchSessionText.spokenFieldValue(field, in: set, weightKg: weightKg, reps: reps, durationSeconds: durationSeconds, unit: unit)
    }

    func isMissing(_ field: WatchValueField) -> Bool {
        switch field {
        case .weight: set.load == .external && weightKg == nil
        case .reps: reps == nil
        case .duration: durationSeconds == nil
        }
    }

    /// La proposition de l'iPhone, ni modifiée sur la montre ni sur l'iPhone.
    func isProposed(_ field: WatchValueField) -> Bool {
        !set.isEdited && !editedOnWatch.contains(field) && !isMissing(field)
    }
}

private struct SetScreen: View {
    let model: WatchSessionModel
    let state: WatchSessionState
    let set: WatchSet

    @FocusState private var focus: WatchValueField?
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let values = SetValues(model: model, set: set, unit: state.weightUnit)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                SetHeader(set: set, spokenSet: values.spokenSet)
                SetValueRow(model: model, values: values, focus: $focus)
                if !isLuminanceReduced {
                    ValidateButton(model: model, set: set, canValidate: values.canValidate)
                    SessionStatusView(model: model)
                }
                SessionFooter(heartRate: model.heartRate, startedAt: isLuminanceReduced ? nil : state.startedAt)
            }
        }
        // La valeur sélectionnée prend la couronne ; sans sélection, la couronne fait défiler l'écran.
        .onChange(of: model.focusedField, initial: true) { _, field in focus = field }
        .onChange(of: focus) { _, field in
            if model.focusedField != field { model.focusedField = field }
        }
    }
}

/// « Développé couché », « Série 2 sur 4 » ; VoiceOver lit la série entière avec ses valeurs.
private struct SetHeader: View {
    let set: WatchSet
    let spokenSet: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(set.exerciseName)
                .font(.headline)
            Text(WatchSessionText.setTitle(set))
                .font(.footnote)
                .foregroundStyle(WatchStyle.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSet)
        .accessibilityIdentifier(WatchAccessibilityID.setHeader)
    }
}

/// « 70 kg × 5 » : sur une ligne, ou une valeur par ligne aux tailles d'accessibilité.
private struct SetValueRow: View {
    let model: WatchSessionModel
    let values: SetValues
    var focus: FocusState<WatchValueField?>.Binding

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(Array(values.fields.enumerated()), id: \.element) { index, field in
                if index > 0 {
                    Text(verbatim: "\u{00D7}")
                        .font(.title3)
                        .foregroundStyle(WatchStyle.secondary)
                        .accessibilityHidden(true)
                }
                valueField(field)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func valueField(_ field: WatchValueField) -> ValueField {
        ValueField(
            field: field, text: values.text(field), name: WatchSessionText.fieldName(field, in: values.set),
            spokenValue: values.spoken(field), isProposed: values.isProposed(field), isMissing: values.isMissing(field),
            focus: focus, isSelected: model.focusedField == field,
            select: { model.focusedField = model.focusedField == field ? nil : field },
            step: { steps in
                model.focusedField = field
                Task { await model.crown(steps: steps) }
            }
        )
    }
}

/// « Valider », puis « Envoi… » jusqu'à la réponse de l'iPhone. Grisé hors de portée, pendant un envoi ou tant qu'une valeur manque.
private struct ValidateButton: View {
    let model: WatchSessionModel
    let set: WatchSet
    let canValidate: Bool

    var body: some View {
        Button {
            Task { await model.validate() }
        } label: {
            Text(model.isSending ? WatchSessionText.sending : WatchSessionText.validate)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!model.canSendCommands || !canValidate)
        .accessibilityLabel(model.isSending ? WatchSessionText.sending : WatchSessionText.spokenValidate(set))
        .accessibilityIdentifier(WatchAccessibilityID.validate)
    }
}

#if DEBUG
#Preview("Série") {
    WatchPreview(.set) { SetView(model: $0) }
}

#Preview("Série, texte le plus grand") {
    WatchPreview(.set) { SetView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("Série, toujours allumé") {
    WatchPreview(.set) { SetView(model: $0) }
        .environment(\.isLuminanceReduced, true)
}

#Preview("Série modifiée") {
    WatchPreview(.setEdited) { SetView(model: $0) }
}

#Preview("Valeur manquante, texte le plus grand") {
    WatchPreview(.setMissingValue) { SetView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("iPhone injoignable") {
    WatchPreview(.setUnreachable) { SetView(model: $0) }
}

#Preview("Non envoyé, texte le plus grand") {
    WatchPreview(.setNotSent) { SetView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("Santé refusée") {
    WatchPreview(.setHealthDenied) { SetView(model: $0) }
}
#endif
