import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// The 7-day strip (mockup `planning`): today filled, a filled dot for a completed day, hollow for a planned day, a small dash
/// for a missed day (nothing for a rest day).
/// Two short bars for a paused day. It duplicates the « Cette semaine » list: the caller
/// caps it at `...xxxLarge`, seven columns do not fit beyond that.
struct WeekStrip: View {
    let model: PlanningModel
    let onSelect: (PlanningDay) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(model.days) { day in
                Button { onSelect(day) } label: {
                    VStack(spacing: 4) {
                        Text(model.weekdayText(day))
                            .font(.caption2)
                        Text(model.dayNumber(day))
                            .font(.headline.monospacedDigit())
                        mark(day)
                    }
                    .foregroundStyle(day.isToday ? PulsePalette.page : PulsePalette.text)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 64)
                    .background {
                        RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny)
                            .fill(day.isToday ? PulsePalette.ink : PulsePalette.surface)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                // « Aujourd'hui » is said in the label: the day is not a selection, so no `.isSelected` trait.
                .accessibilityLabel(model.accessibilityText(of: day))
                .accessibilityIdentifier(PlanningIdentifiers.stripPrefix + model.dayNumber(day))
            }
        }
    }

    @ViewBuilder
    private func mark(_ day: PlanningDay) -> some View {
        let color = day.isToday ? PulsePalette.page : PulsePalette.ink
        switch day.state {
        case .done:
            Circle().fill(color).frame(width: 6, height: 6)
        case .planned:
            Circle().strokeBorder(color, lineWidth: 1).frame(width: 6, height: 6)
        case .missed:
            // A dash, not a dot: missed is confused neither with done nor with planned, nor with a rest day (nothing).
            Capsule().fill(color).frame(width: 8, height: 2).frame(height: 6)
        case .paused:
            // Two short bars, like a pause sign: neither done, planned, missed nor a plain rest.
            HStack(spacing: 2) {
                Capsule().fill(color).frame(width: 2, height: 6)
                Capsule().fill(color).frame(width: 2, height: 6)
            }
            .frame(height: 6)
        case .caughtUp, .rest, .mandatoryRest:
            Color.clear.frame(width: 6, height: 6)
        }
    }
}

/// The day card: the session and its launch (« Courir » on a run day), « Séance faite » once completed, « Reprendre »
/// during a session.
struct TodayPlanCard: View {
    let model: PlanningModel
    let train: TrainModel
    let day: PlanningDay
    let onStart: () -> Void
    let onResume: () -> Void
    /// Starts the day's run; `nil`, the card of a run day has no button.
    let onStartRun: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        OpalCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconChip(systemName: model.icon(of: day), tone: .inverted)
                    VStack(alignment: .leading, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(heading(spoken: false))
                                .pulseEyebrow(PulsePalette.opalMuted)
                                .accessibilityLabel(heading(spoken: true))
                            Text(model.title(of: day))
                                .font(PulseFont.title(.title2, weight: .semibold))
                                .foregroundStyle(PulsePalette.opalInk)
                        }
                        // The small-caps header is not printed on the halftone (#169).
                        .opalClearing()
                        // At accessibility sizes, the badge moves below the title: beside it, it would crush it.
                        if isLightened, dynamicTypeSize.isAccessibilitySize { adjustedBadge }
                    }
                    Spacer(minLength: 0)
                    if isLightened, !dynamicTypeSize.isAccessibilitySize { adjustedBadge }
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.opalMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .opalClearing()
                if let reminder = model.spacingReminder(for: day) {
                    Label(reminder, systemImage: "clock")
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.opalInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .opalClearing()
                }
                action
            }
        }
        .accessibilityIdentifier(PlanningIdentifiers.todayCard)
    }

    private var isLightened: Bool {
        train.today?.isLightened == true && day.routine?.kind == .strength
    }

    private var adjustedBadge: some View {
        Text(String(localized: "Ajustée", bundle: .module))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay(Capsule().strokeBorder(PulsePalette.opalLine))
    }

    private func heading(spoken: Bool) -> String {
        PlanningText.todayHeading(weekday: model.weekdayName(day.date), number: model.dayNumber(day), spoken: spoken)
    }

    private var subtitle: String {
        if day.state == .done || day.scheduled.map(AntiInterference.isRule) == true { return model.detail(of: day) }
        if let routine = day.routine, routine.kind == .run { return PlanningText.run(routine) }
        // Under the title « Repos », the line does not repeat it: « Prochaine séance : Push, demain ».
        if day.routine == nil, let rest = train.restSubtitle { return rest }
        return train.strengthSubtitle
    }

    @ViewBuilder
    private var action: some View {
        if let title = train.activeSessionTitle {
            Button(String(localized: "Reprendre « \(title) »", bundle: .module), action: onResume)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(PlanningIdentifiers.resume)
        } else if day.state == .done {
            Label(String(localized: "Séance faite", bundle: .module), systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.opalInk)
        } else if day.routine?.kind == .strength, train.launchToday() != nil {
            Button(String(localized: "Lancer la séance", bundle: .module), action: onStart)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(PlanningIdentifiers.start)
        } else if day.routine?.kind == .run, let onStartRun {
            Button(String(localized: "Courir", bundle: .module), action: onStartRun)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityLabel(String(localized: "Courir : \(model.title(of: day))", bundle: .module))
                .accessibilityIdentifier(PlanningIdentifiers.startRun)
        }
    }
}

/// A day of the week, a row of the « Cette semaine » card: the date (« lun. 16 »), the session and, on the right, its state:
/// « ✓ 11 240 kg » and a chevron for a session done, « Rattraper » as a link on a missed day (also in the context menu and as a
/// VoiceOver action), « Aujourd'hui » on the current day, whose row is tinted. A rest day fits on one line, indented.
/// « Déplacer à… » on long press on an upcoming day. At accessibility sizes, the state moves below the name.
struct WeekDayRow: View {
    let model: PlanningModel
    let day: PlanningDay
    /// Opens the session done; `nil` without a session done.
    let onOpen: (() -> Void)?
    /// « Garder le jour prévu »: the caller gives the day back to the template week and reloads the day's session.
    let onKeepPlanned: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var dateWidth: CGFloat = 58

    var body: some View {
        Group {
            if let onOpen {
                Button(action: onOpen) { row }
                    .buttonStyle(PressableButtonStyle())
            } else {
                row
            }
        }
        .contextMenu {
            if !model.targets(for: day).isEmpty {
                Button { model.moving = day } label: {
                    Label(String(localized: "Déplacer à…", bundle: .module), systemImage: "arrow.left.arrow.right")
                }
            }
            if model.canCatchUp(day) {
                Button { model.catchingUp = day } label: {
                    Label(String(localized: "Rattraper…", bundle: .module), systemImage: "arrow.uturn.forward")
                }
            }
            if model.canKeepPlanned(day) {
                Button(action: onKeepPlanned) {
                    Label(String(localized: "Garder le jour prévu", bundle: .module), systemImage: "arrow.uturn.backward")
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.accessibilityText(of: day))
        // Only the actions possible that day, like the long-press menu.
        .accessibilityActions {
            if !model.targets(for: day).isEmpty {
                Button(String(localized: "Déplacer", bundle: .module)) { model.moving = day }
            }
            if model.canCatchUp(day) {
                Button(String(localized: "Rattraper", bundle: .module)) { model.catchingUp = day }
            }
            if model.canKeepPlanned(day) {
                Button(String(localized: "Garder le jour prévu", bundle: .module), action: onKeepPlanned)
            }
        }
        .accessibilityIdentifier(PlanningIdentifiers.dayPrefix + model.dayNumber(day))
    }

    private var isRest: Bool {
        day.state == .rest || day.state == .mandatoryRest
    }

    /// The name of a rest, missed or caught-up day fades next to the sessions to do and done.
    private var isDimmed: Bool {
        isRest || day.state == .missed || day.state == .caughtUp || day.state == .paused
    }

    /// The date, the session and the state side by side; at accessibility sizes, the date above and the state below the name.
    private var row: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            date
                .frame(width: isLarge ? nil : dateWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.title(of: day))
                    .font(isRest ? .subheadline : .headline)
                    .foregroundStyle(isDimmed ? PulsePalette.text2 : PulsePalette.text)
                if let subtitle = model.rowSubtitle(of: day) {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .pulseListRow(tinted: day.isToday)
    }

    /// « lun. 16 » on one line.
    private var date: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(model.weekdayText(day))
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
            Text(model.dayNumber(day))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isRest ? PulsePalette.text2 : PulsePalette.text)
        }
        .lineLimit(1)
    }

    /// « Rattraper » in plain sight, as an underlined link: without it, the catch-up only existed on long press. VoiceOver already
    /// has the « Rattraper » action on the row, so the button is not added a second time.
    private var catchUpButton: some View {
        Button { model.catchingUp = day } label: {
            Text(String(localized: "Rattraper", bundle: .module))
                .font(.footnote.weight(.semibold))
                .underline()
                .foregroundStyle(PulsePalette.text)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHidden(true)
    }

    /// The day's state, on the right of the row.
    @ViewBuilder
    private var trailing: some View {
        if let result = model.resultText(of: day) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                    Text(result)
                }
                .font(.footnote.weight(.medium).monospacedDigit())
                .foregroundStyle(PulsePalette.text)
                if onOpen != nil { RowChevron() }
            }
        } else if model.canCatchUp(day) {
            catchUpButton
        } else if day.isToday {
            Text(String(localized: "Aujourd'hui", bundle: .module))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
        } else if let icon = stateIcon {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .accessibilityHidden(true)
        }
    }

    /// The pictogram of a missed day with no catch-up possible, caught up, moved or settled by the anti-interference rule.
    private var stateIcon: String? {
        if day.state == .missed { return "minus.circle" }
        if day.state == .paused { return "pause.circle" }
        if day.state == .caughtUp { return "arrow.uturn.forward" }
        if day.movedFrom != nil { return "arrow.left.arrow.right" }
        if day.scheduled.map(AntiInterference.isRule) == true { return "arrow.triangle.2.circlepath" }
        return nil
    }
}
