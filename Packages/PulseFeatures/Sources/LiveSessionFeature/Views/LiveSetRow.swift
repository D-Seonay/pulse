import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// A set: the number (its menu changes the type), the previous, the load, the reps (or seconds), the RPE and the checkmark.
/// A cardio machine has no load: the duration, then the distance.
/// The targets are 56 pt high and at least 44 wide. From `xLarge`, the row goes onto two lines and each cell
/// carries its title.
struct LiveSetRow: View {
    /// The height of a filled button: a set row is touched as surely as a button.
    static let targetHeight: CGFloat = PulseMetrics.minButtonHeight
    /// The column widths at the default text size, which the column header reuses; they follow the text size.
    /// The previous one takes the rest.
    static let badgeWidth: CGFloat = 44
    static let weightWidth: CGFloat = 64
    static let valueWidth: CGFloat = 56
    static let rpeWidth: CGFloat = 48
    /// The row's margin: 8 and not 12, so that the type badge keeps 44 pt of width.
    static let horizontalPadding: CGFloat = 8

    let model: LiveSessionModel
    let exercise: LiveExercise
    let exerciseIndex: Int
    let set: LiveSet
    let index: Int
    /// The set to do now (the session's next one): its row is lit and its number becomes a badge.
    var isUpcoming = false
    @Binding var rpeSet: UUID?
    /// Counts the set's validations: each one makes the checkmark's ring burst out and a veil pass over the row.
    @State private var validations = 0
    @ScaledMetric(relativeTo: .title2) private var weightWidth = LiveSetRow.weightWidth
    @ScaledMetric(relativeTo: .title2) private var valueWidth = LiveSetRow.valueWidth
    @ScaledMetric(relativeTo: .title2) private var rpeWidth = LiveSetRow.rpeWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if Self.usesStackedLayout(typeSize) {
                VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                    HStack(spacing: PulseSpacing.sm) {
                        typeMenu
                        previous
                        checkButton
                    }
                    HStack(alignment: .bottom, spacing: PulseSpacing.sm) {
                        if exercise.showsLoad {
                            titled(Self.cellTitle(for: .weight, loadKind: exercise.loadKind)) { weightCell }
                        }
                        titled(Self.cellTitle(for: valueKind, loadKind: exercise.loadKind)) { valueCell }
                        if !exercise.showsLoad {
                            titled(Self.cellTitle(for: .distance, loadKind: exercise.loadKind)) { distanceCell }
                        }
                        if exercise.asksRPE {
                            titled(String(localized: "RPE", bundle: .module)) { rpeCell }
                        }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    typeMenu
                    previous
                    if exercise.showsLoad { weightCell }
                    valueCell
                    if !exercise.showsLoad { distanceCell }
                    if exercise.asksRPE { rpeCell }
                    checkButton
                }
            }
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, PulseSpacing.xs)
        .background { rowBackground }
        .pulseAnimation(.snappy(duration: 0.25), value: isUpcoming)
        .pulseAnimation(.snappy(duration: 0.25), value: isDone)
        .onChange(of: isDone) { _, done in
            if done { validations += 1 }
        }
        // The « Conteneurs » rotor announces the whole set; inside, each cell says its value.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.accessibilityText(for: set, index: index, loadKind: exercise.loadKind,
                                                   tracksDuration: exercise.tracksDuration,
                                                   reachesGoal: exercise.reachesGoal(set),
                                                   reachesLongTermGoal: reachesLongTermGoal))
    }

    /// True for the set that reaches the exercise's long-term goal for the first time (issue #150).
    private var reachesLongTermGoal: Bool {
        exercise.longTermGoal != nil && model.session.longTermGoalSetIDs.contains(set.id)
    }

    /// A cell and its visible title, above it, when the row goes onto two lines. The title is mute: the cell says it.
    private func titled(_ title: String, @ViewBuilder cell: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            cell()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var isDone: Bool {
        self.set.completedAt != nil
    }

    /// The row background, inset from the card: an ink wash once validated, a bit stronger and outlined for the set to
    /// do; the validation veil passes over it.
    private var rowBackground: some View {
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
        return shape
            .fill(PulsePalette.ink.opacity(isUpcoming ? 0.07 : (isDone ? 0.045 : 0)))
            .overlay(shape.strokeBorder(PulsePalette.ink.opacity(isUpcoming ? 0.16 : 0), lineWidth: 1))
            .validationFlash(trigger: validations, color: PulsePalette.ink.opacity(0.16), in: shape)
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .accessibilityHidden(true)
    }

    private var valueKind: KeypadField.Kind {
        exercise.tracksDuration ? .duration : .reps
    }

    // MARK: Number and previous

    private var typeMenu: some View {
        Menu {
            Picker(String(localized: "Type de série", bundle: .module), selection: typeBinding) {
                Text(String(localized: "Échauffement", bundle: .module)).tag(SetType.warmup)
                Text(String(localized: "Normale", bundle: .module)).tag(SetType.working)
                Text(String(localized: "Dégressive", bundle: .module)).tag(SetType.drop)
                Text(String(localized: "À l'échec", bundle: .module)).tag(SetType.failure)
            }
            Button(role: .destructive) {
                Task { await model.requestDeleteSet(set.id) }
            } label: {
                Label(String(localized: "Supprimer la série", bundle: .module), systemImage: "trash")
            }
        } label: {
            Text(Self.badge(for: set.setType, index: index))
                .font(PulseFont.value(.headline, weight: isUpcoming ? .bold : .medium))
                .foregroundStyle(isUpcoming ? PulsePalette.liveBackground : badgeColor)
                .frame(minWidth: 30, minHeight: 30)
                .background(PulsePalette.text.opacity(isUpcoming ? 1 : 0), in: Capsule())
                .frame(width: Self.badgeWidth, height: Self.targetHeight)
                // The day's goal reached: a badge in the corner, laid on top, that does not change the row height.
                .overlay(alignment: .topTrailing) {
                    if exercise.reachesGoal(set) { goalMark }
                }
                // The long-term goal reached for the first time: a finish flag in the other corner, also
                // laid on top.
                .overlay(alignment: .bottomTrailing) {
                    if reachesLongTermGoal { longTermGoalMark }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Type de la série \(index + 1)", bundle: .module))
        .accessibilityValue(Self.typeName(set.setType) ?? String(localized: "normale", bundle: .module))
        // The menu is also the VoiceOver equivalent of the swipe to the left (issue #100): the hint says so.
        .accessibilityHint(Self.typeMenuHint)
    }

    /// 🎯: the validated set reaches its day's goal. Said by the row's label, not here.
    private var goalMark: some View {
        Image(systemName: "target")
            .font(.caption2.weight(.bold))
            // Capped: the two marks fit in the 44 × 56 cell without overlapping at large text sizes.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(PulsePalette.ok)
            .padding(PulseSpacing.xxs)
            .background(PulsePalette.liveBackground, in: Circle())
            .offset(x: -2, y: 6)
            .pulseTransition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }

    /// 🏁: the set reaches the long-term goal of the detail screen, for the first time. A golden finish flag, at the bottom, so
    /// as not to confuse it with the day's goal target, at the top. Said by the row's label, not here.
    private var longTermGoalMark: some View {
        Image(systemName: "flag.checkered")
            .font(.caption2.weight(.bold))
            // Capped: the two marks fit in the 44 × 56 cell without overlapping at large text sizes.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(PulsePalette.gold)
            .padding(PulseSpacing.xxs)
            .background(PulsePalette.liveBackground, in: Circle())
            .offset(x: -2, y: -6)
            .pulseTransition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }

    private var typeBinding: Binding<SetType> {
        Binding(get: { set.setType }, set: { type in Task { await model.setType(type, set: set.id) } })
    }

    private var badgeColor: Color {
        switch set.setType {
        case .working: PulsePalette.text2
        case .warmup: PulsePalette.warn
        // Drop sets and failure sets are intended techniques, not alerts: full ink, the letter tells them apart (#331).
        case .drop, .failure: PulsePalette.text
        }
    }

    private var previous: some View {
        Text(set.previous ?? "\u{2014}")
            .font(.footnote.monospacedDigit())
            .foregroundStyle(PulsePalette.muted)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Self.targetHeight)
            .accessibilityLabel(Self.previousSpokenText(for: set))
    }

    // MARK: Values

    private var weightCell: some View {
        let kind = KeypadField.Kind.weight
        return ValueCell(
            text: text(for: kind, saved: Self.weightText(set.weightKg, loadKind: exercise.loadKind)),
            isEmpty: set.weightKg == nil && exercise.loadKind == .external,
            isProposed: !isDone && Self.isProposed(kind, in: set), isFocused: model.focus == field(kind), width: width(weightWidth),
            label: Self.weightSpokenTitle(for: exercise.loadKind), hint: keypadHint,
            identifier: LiveSessionIdentifiers.weight(exercise: exerciseIndex, set: index), adjust: adjuster(kind)
        ) { model.focus(field(kind)); rpeSet = nil }
    }

    private var valueCell: some View {
        let kind = valueKind
        let saved = exercise.tracksDuration ? set.durationSeconds : set.reps
        // A duration is shown in minutes and seconds, as it is typed: « 1:30 ».
        let savedText = exercise.tracksDuration ? saved.map(KeypadInput.durationText(seconds:)) : saved.map(String.init)
        let shown = text(for: kind, saved: savedText ?? "\u{2013}")
        return ValueCell(
            text: shown, isEmpty: saved == nil,
            spokenText: exercise.tracksDuration ? KeypadInput.durationSeconds(shown).map(PulseSpoken.duration(seconds:)) : nil,
            isProposed: !isDone && Self.isProposed(kind, in: set), isFocused: model.focus == field(kind), width: width(valueWidth),
            label: Self.valueLabel(tracksDuration: exercise.tracksDuration), hint: keypadHint,
            identifier: LiveSessionIdentifiers.reps(exercise: exerciseIndex, set: index), adjust: adjuster(kind)
        ) { model.focus(field(kind)); rpeSet = nil }
    }

    private var rpeCell: some View {
        ValueCell(
            text: set.rpe.map { PulseFormat.decimal($0, maxFractionDigits: 1) } ?? "\u{2013}", isEmpty: set.rpe == nil,
            isProposed: false, isFocused: rpeSet == set.id, width: width(rpeWidth), label: String(localized: "RPE", bundle: .module),
            hint: String(localized: "Ouvre le choix du RPE", bundle: .module),
            identifier: LiveSessionIdentifiers.rpe(exercise: exerciseIndex, set: index)
        ) {
            model.focus(nil)
            rpeSet = rpeSet == set.id ? nil : set.id
        }
    }

    /// True while the rest runs: reaching its end (`reachedRestEnd`, observed) removes the « Passer le repos » action.
    private var isRestRunning: Bool {
        guard let rest = model.session.rest, model.reachedRestEnd != rest.startedAt else { return false }
        return model.restRemaining(at: .now) != nil
    }

    /// A width that follows the text on a single line; the cells share the row when it goes onto two lines.
    private func width(_ scaled: CGFloat) -> CGFloat? {
        Self.usesStackedLayout(typeSize) ? nil : scaled
    }

    private func field(_ kind: KeypadField.Kind) -> KeypadField {
        KeypadField(exercise: exercise.id, set: set.id, kind: kind)
    }

    /// The field the keypad is editing shows its buffer, including a pending comma.
    private func text(for kind: KeypadField.Kind, saved: String) -> String {
        model.focus == field(kind) && !model.keypad.text.isEmpty ? KeypadInput.displayed(model.keypad.text) : saved
    }

    // MARK: Checkmark

    private var checkButton: some View {
        Button {
            Task { await model.tap(set: set.id) }
        } label: {
            // Validated: a solid checkmark on an ink disc; to do: a circled outline, faded. The glyph changes, not only
            // the color. The set to do has a sharper checkmark than the others: that is where the thumb goes.
            Image(systemName: isDone ? "checkmark" : "checkmark.circle")
                .font(isDone ? .title3.weight(.black) : .title2.weight(.regular))
                .foregroundStyle(isDone ? PulsePalette.liveBackground : (isUpcoming ? PulsePalette.text : PulsePalette.muted))
                .symbolEffect(.bounce, value: validations)
                .frame(width: Self.targetHeight, height: Self.targetHeight)
                .background(isDone ? PulsePalette.ok : PulsePalette.surface2, in: Circle())
                .overlay(Circle().strokeBorder(PulsePalette.ink.opacity(isUpcoming && !isDone ? 0.35 : 0), lineWidth: 1.5))
                // A validated set lights up: the glow says « fait » at a glance, between two sets.
                .shadow(color: isDone ? PulsePalette.ok.opacity(0.45) : .clear, radius: 10)
                .validationRing(trigger: validations, color: PulsePalette.ok)
                .scaleEffect(isDone ? 1 : 0.92)
                .pulseAnimation(.spring(response: 0.3, dampingFraction: 0.5), value: isDone)
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.86))
        .accessibilityLabel(Self.checkSpokenLabel(index: index, type: set.setType))
        .accessibilityValue(Self.checkSpokenValue(isDone: isDone))
        .accessibilityHint(isDone ? String(localized: "Annule la validation de la série", bundle: .module)
                            : String(localized: "Valide la série", bundle: .module))
        .accessibilityIdentifier(LiveSessionIdentifiers.check(exercise: exerciseIndex, set: index))
        // The rest banner is read after the whole list: the rest can be skipped from any checkmark.
        .accessibilityActions {
            if isRestRunning {
                Button(String(localized: "Passer le repos", bundle: .module)) {
                    Task { await RestBanner.skipRest(on: model) }
                }
            }
        }
    }
}

// MARK: - Distance

// Outside the structure body, which hits SwiftLint's length limit.
extension LiveSetRow {
    var keypadHint: String {
        String(localized: "Ouvre le clavier", bundle: .module)
    }

    /// The distance of a cardio set, in place of the load: never proposed, it stays optional.
    var distanceCell: some View {
        let kind = KeypadField.Kind.distance
        let saved = set.distanceMeters.map { PulseUnits.current.distanceNumber(meters: $0, maxFractionDigits: 2) }
        return ValueCell(
            text: text(for: kind, saved: saved ?? "\u{2013}"), isEmpty: saved == nil,
            spokenText: set.distanceMeters.map { PulseSpoken.kilometres($0 / 1_000) },
            isProposed: false, isFocused: model.focus == field(kind), width: width(weightWidth),
            label: Self.distanceSpokenTitle(), hint: keypadHint,
            identifier: LiveSessionIdentifiers.distance(exercise: exerciseIndex, set: index), adjust: adjuster(kind)
        ) { model.focus(field(kind)); rpeSet = nil }
    }

    /// VoiceOver's « ajuster » gesture on a field: the keypad's −/+ step, without opening it.
    func adjuster(_ kind: KeypadField.Kind) -> (Bool) -> Void {
        let target = field(kind)
        return { up in Task { await model.adjust(target, up: up) } }
    }
}
