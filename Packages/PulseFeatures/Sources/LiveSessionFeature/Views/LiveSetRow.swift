import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Une série : le numéro (son menu change le type), le précédent, la charge, les répétitions (ou secondes), le RPE et la coche.
/// Une machine de cardio n'a pas de charge : la durée, puis la distance.
/// Les cibles font 56 pt de haut et au moins 44 de large. Dès `xLarge`, la ligne passe sur deux lignes et chaque cellule
/// porte son titre.
struct LiveSetRow: View {
    static let targetHeight: CGFloat = 56
    /// Les largeurs des colonnes à la taille de texte par défaut, que l'en-tête des colonnes reprend ; elles suivent la taille
    /// du texte. Le précédent prend le reste.
    static let badgeWidth: CGFloat = 44
    static let weightWidth: CGFloat = 64
    static let valueWidth: CGFloat = 56
    static let rpeWidth: CGFloat = 48
    /// La marge de la ligne : 8 et non 12, pour que la pastille du type garde 44 pt de large.
    static let horizontalPadding: CGFloat = 8

    let model: LiveSessionModel
    let exercise: LiveExercise
    let exerciseIndex: Int
    let set: LiveSet
    let index: Int
    /// La série à faire maintenant (la suivante de la séance) : sa ligne est éclairée et son numéro passe en pastille.
    var isUpcoming = false
    @Binding var rpeSet: UUID?
    /// Compte les validations de la série : chacune fait jaillir l'anneau de la coche et passer un voile sur la ligne.
    @State private var validations = 0
    @ScaledMetric(relativeTo: .title2) private var weightWidth = LiveSetRow.weightWidth
    @ScaledMetric(relativeTo: .title2) private var valueWidth = LiveSetRow.valueWidth
    @ScaledMetric(relativeTo: .title2) private var rpeWidth = LiveSetRow.rpeWidth
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if Self.usesStackedLayout(typeSize) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        typeMenu
                        previous
                        checkButton
                    }
                    HStack(alignment: .bottom, spacing: 8) {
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
        .padding(.vertical, 4)
        .background { rowBackground }
        .pulseAnimation(.snappy(duration: 0.25), value: isUpcoming)
        .pulseAnimation(.snappy(duration: 0.25), value: isDone)
        .onChange(of: isDone) { _, done in
            if done { validations += 1 }
        }
        // Le rotor « Conteneurs » annonce la série en entier ; à l'intérieur, chaque cellule dit sa valeur.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.accessibilityText(for: set, index: index, loadKind: exercise.loadKind,
                                                   tracksDuration: exercise.tracksDuration,
                                                   reachesGoal: exercise.reachesGoal(set),
                                                   reachesLongTermGoal: reachesLongTermGoal))
    }

    /// Vrai pour la série qui atteint pour la première fois l'objectif à long terme de l'exercice (issue #150).
    private var reachesLongTermGoal: Bool {
        exercise.longTermGoal != nil && model.session.longTermGoalSetIDs.contains(set.id)
    }

    /// Une cellule et son titre visible, au-dessus, quand la ligne passe sur deux lignes. Le titre est muet : la cellule le dit.
    private func titled(_ title: String, @ViewBuilder cell: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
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

    /// Le fond de la ligne, en retrait de la carte : un lavis d'encre une fois validée, un peu plus marqué et cerné pour la
    /// série à faire ; le voile de la validation passe par-dessus.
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

    // MARK: Numéro et précédent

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
                // L'objectif du jour atteint : une pastille en coin, posée par-dessus, qui ne change pas la hauteur de la ligne.
                .overlay(alignment: .topTrailing) {
                    if exercise.reachesGoal(set) { goalMark }
                }
                // L'objectif à long terme atteint pour la première fois : un drapeau d'arrivée dans l'autre coin, lui aussi
                // posé par-dessus.
                .overlay(alignment: .bottomTrailing) {
                    if reachesLongTermGoal { longTermGoalMark }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Type de la série \(index + 1)", bundle: .module))
        .accessibilityValue(Self.typeName(set.setType) ?? String(localized: "normale", bundle: .module))
        // Le menu est aussi l'équivalent VoiceOver du balayage vers la gauche (issue #100) : l'indice le dit.
        .accessibilityHint(Self.typeMenuHint)
    }

    /// 🎯 : la série validée atteint son objectif du jour. Dite par l'étiquette de la ligne, pas ici.
    private var goalMark: some View {
        Image(systemName: "target")
            .font(.caption2.weight(.bold))
            // Plafonnée : les deux marques tiennent dans la case de 44 × 56 sans se recouvrir aux grandes tailles de texte.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(PulsePalette.ok)
            .padding(2)
            .background(PulsePalette.liveBackground, in: Circle())
            .offset(x: -2, y: 6)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }

    /// 🏁 : la série atteint l'objectif à long terme de la fiche, pour la première fois. Un drapeau d'arrivée doré, en bas, pour
    /// ne pas le confondre avec la cible de l'objectif du jour, en haut. Dit par l'étiquette de la ligne, pas ici.
    private var longTermGoalMark: some View {
        Image(systemName: "flag.checkered")
            .font(.caption2.weight(.bold))
            // Plafonnée : les deux marques tiennent dans la case de 44 × 56 sans se recouvrir aux grandes tailles de texte.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(PulsePalette.gold)
            .padding(2)
            .background(PulsePalette.liveBackground, in: Circle())
            .offset(x: -2, y: -6)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }

    private var typeBinding: Binding<SetType> {
        Binding(get: { set.setType }, set: { type in Task { await model.setType(type, set: set.id) } })
    }

    private var badgeColor: Color {
        switch set.setType {
        case .working: PulsePalette.text2
        case .warmup: PulsePalette.warn
        // Dégressive et à l'échec sont des techniques voulues, pas des alertes : l'encre pleine, la lettre les distingue (#331).
        case .drop, .failure: PulsePalette.text
        }
    }

    private var previous: some View {
        Text(set.previous ?? "\u{2014}")
            .font(.footnote.monospacedDigit())
            .foregroundStyle(PulsePalette.muted.opacity(isDone ? 0.6 : 1))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Self.targetHeight)
            .accessibilityLabel(Self.previousSpokenText(for: set))
    }

    // MARK: Valeurs

    private var weightCell: some View {
        let kind = KeypadField.Kind.weight
        return ValueCell(
            text: text(for: kind, saved: Self.weightText(set.weightKg, loadKind: exercise.loadKind)),
            isEmpty: set.weightKg == nil && exercise.loadKind == .external,
            isProposed: !isDone && Self.isProposed(kind, in: set), isFocused: model.focus == field(kind), width: width(weightWidth),
            label: Self.weightSpokenTitle(for: exercise.loadKind), hint: keypadHint,
            identifier: LiveSessionIdentifiers.weight(exercise: exerciseIndex, set: index)
        ) { model.focus(field(kind)); rpeSet = nil }
    }

    private var valueCell: some View {
        let kind = valueKind
        let saved = exercise.tracksDuration ? set.durationSeconds : set.reps
        // Une durée s'affiche en minutes et secondes, comme elle se tape : « 1:30 ».
        let savedText = exercise.tracksDuration ? saved.map(KeypadInput.durationText(seconds:)) : saved.map(String.init)
        let shown = text(for: kind, saved: savedText ?? "\u{2013}")
        return ValueCell(
            text: shown, isEmpty: saved == nil,
            spokenText: exercise.tracksDuration ? KeypadInput.durationSeconds(shown).map(PulseSpoken.duration(seconds:)) : nil,
            isProposed: !isDone && Self.isProposed(kind, in: set), isFocused: model.focus == field(kind), width: width(valueWidth),
            label: Self.valueLabel(tracksDuration: exercise.tracksDuration), hint: keypadHint,
            identifier: LiveSessionIdentifiers.reps(exercise: exerciseIndex, set: index)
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

    /// Vrai tant que le repos court : sa fin atteinte (`reachedRestEnd`, observé) retire l'action « Passer le repos ».
    private var isRestRunning: Bool {
        guard let rest = model.session.rest, model.reachedRestEnd != rest.startedAt else { return false }
        return model.restRemaining(at: .now) != nil
    }

    /// Une largeur qui suit le texte sur la ligne unique ; les cellules se partagent la ligne quand elle passe sur deux lignes.
    private func width(_ scaled: CGFloat) -> CGFloat? {
        Self.usesStackedLayout(typeSize) ? nil : scaled
    }

    private func field(_ kind: KeypadField.Kind) -> KeypadField {
        KeypadField(exercise: exercise.id, set: set.id, kind: kind)
    }

    /// Le champ que le clavier édite montre son tampon, virgule en attente comprise.
    private func text(for kind: KeypadField.Kind, saved: String) -> String {
        model.focus == field(kind) && !model.keypad.text.isEmpty ? KeypadInput.displayed(model.keypad.text) : saved
    }

    // MARK: Coche

    private var checkButton: some View {
        Button {
            Task { await model.tap(set: set.id) }
        } label: {
            // Validée : une coche pleine sur un disque d'encre ; à faire : un cercle cerclé, estompé. Le glyphe change, pas que
            // la couleur. La série à faire a une coche plus nette que les autres : c'est là que le pouce va.
            Image(systemName: isDone ? "checkmark" : "checkmark.circle")
                .font(isDone ? .title3.weight(.black) : .title2.weight(.regular))
                .foregroundStyle(isDone ? PulsePalette.liveBackground : (isUpcoming ? PulsePalette.text : PulsePalette.muted))
                .symbolEffect(.bounce, value: validations)
                .frame(width: Self.targetHeight, height: Self.targetHeight)
                .background(isDone ? PulsePalette.ok : PulsePalette.surface2, in: Circle())
                .overlay(Circle().strokeBorder(PulsePalette.ink.opacity(isUpcoming && !isDone ? 0.35 : 0), lineWidth: 1.5))
                // Une série validée s'allume : la lueur dit « fait » d'un coup d'œil, entre deux séries.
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
        // Le bandeau de repos est lu après toute la liste : on peut passer le repos depuis n'importe quelle coche.
        .accessibilityActions {
            if isRestRunning {
                Button(String(localized: "Passer le repos", bundle: .module)) {
                    Task { await RestBanner.skipRest(on: model) }
                }
            }
        }
    }
}

/// Une valeur touchable. Proposée par Pulse : grise dans un cadre pointillé, comme une suggestion ; saisie : à l'encre pleine
/// dans un cadre net ; vide : estompée. En noir et blanc, c'est le cadre et le gris qui font la différence, pas la couleur.
private struct ValueCell: View {
    let text: String
    let isEmpty: Bool
    /// Ce que VoiceOver dit à la place du texte : « 1 minute 30 » pour « 1:30 ».
    var spokenText: String?
    let isProposed: Bool
    let isFocused: Bool
    let width: CGFloat?
    let label: String
    let hint: String
    let identifier: String
    let action: () -> Void
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let accent = Color(PulsePalette.accent(for: theme).accent)
        Button(action: action) {
            Text(text)
                .font(PulseFont.value(.title2, weight: .bold))
                .padding(.horizontal, 4)
                .foregroundStyle(isEmpty ? PulsePalette.muted : (isProposed ? PulsePalette.text2 : PulsePalette.text))
                .pulseNumericTransition(value: Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: width)
                .frame(maxWidth: width == nil ? .infinity : nil, minHeight: LiveSetRow.targetHeight)
                .background(isFocused ? PulsePalette.surface2 : PulsePalette.surface, in: shape)
                .overlay(shape.strokeBorder(isFocused ? accent : PulsePalette.ink.opacity(isProposed ? 0.3 : 0.12),
                                            style: StrokeStyle(lineWidth: isFocused ? 2 : 1, dash: isProposed && !isFocused ? [3, 3] : [])))
                .contentShape(shape)
        }
        .buttonStyle(LivePressStyle())
        .pulseAnimation(.snappy(duration: 0.18), value: isFocused)
        .accessibilityLabel(label)
        .accessibilityValue(LiveSetRow.cellSpokenValue(text: spokenText ?? text, isEmpty: isEmpty, isProposed: isProposed))
        .accessibilityHint(hint)
        .accessibilityAddTraits(isFocused ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
    }
}

// MARK: - Distance

// Hors du corps de la structure, qui touche la limite de longueur de SwiftLint.
extension LiveSetRow {
    var keypadHint: String {
        String(localized: "Ouvre le clavier", bundle: .module)
    }

    /// La distance d'une série de cardio, à la place de la charge : jamais proposée, elle reste facultative.
    var distanceCell: some View {
        let kind = KeypadField.Kind.distance
        let saved = set.distanceMeters.map { PulseUnits.current.distanceNumber(meters: $0, maxFractionDigits: 2) }
        return ValueCell(
            text: text(for: kind, saved: saved ?? "\u{2013}"), isEmpty: saved == nil,
            spokenText: set.distanceMeters.map { PulseSpoken.kilometres($0 / 1_000) },
            isProposed: false, isFocused: model.focus == field(kind), width: width(weightWidth),
            label: Self.distanceSpokenTitle(), hint: keypadHint,
            identifier: LiveSessionIdentifiers.distance(exercise: exerciseIndex, set: index)
        ) { model.focus(field(kind)); rpeSet = nil }
    }
}
