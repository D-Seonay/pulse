import PhotosFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The session header (spec M4 §14.2): the chevron that minimizes the screen (live session only), the title, « Terminer »,
/// the « Abandonner » menu, then the elapsed time, the tonnage and the working sets done out of planned. A past session
/// (§19.4) shows its date, its entered duration, and « Annuler la saisie » in place of « Abandonner ». With `photos`, the
/// camera button comes before the menu. The confirmations are the caller's. From xxLarge the buttons go below the title (they
/// grow with the text and left it a few letters), and at accessibility sizes the stats go in a column.
struct LiveHeader: View {
    let session: LiveSession
    let onFinish: () -> Void
    let onAbandon: () -> Void
    var calendar: Calendar = .current
    /// The session's photos; `nil` without a photo button (no service, after-the-fact entry, or recap opened on top).
    var photos: SessionPhotosModel?
    /// Minimizes the screen, the session continues; `nil` without a chevron (after-the-fact entry).
    var onMinimize: (() -> Void)?
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let titleRow = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: PulseSpacing.xs))
            : AnyLayout(HStackLayout(spacing: PulseSpacing.sm))
        let statsRow = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout())
        VStack(spacing: PulseSpacing.xs) {
            titleRow {
                HStack(spacing: PulseSpacing.xs) {
                    if let onMinimize { minimizeButton(onMinimize) }
                    Text(Self.titleText(session.title))
                        .font(PulseFont.title(.title3))
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(isLarge ? nil : 2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
                // The buttons keep their width: the title wraps, never « Terminer ».
                HStack(spacing: PulseSpacing.sm) {
                    if let photos { LiveCameraButton(model: photos) }
                    menu
                    finishButton
                }
                .fixedSize()
            }
            if let pastEndedAt = session.pastEndedAt {
                Text(Self.pastDateText(start: session.startedAt, end: pastEndedAt, calendar: calendar))
                    .accessibilityLabel(Self.pastDateSpokenText(start: session.startedAt, end: pastEndedAt, calendar: calendar))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            statsRow {
                if let pastEndedAt = session.pastEndedAt {
                    let minutes = Self.minutes(from: session.startedAt, to: pastEndedAt)
                    stat(String(localized: "Durée", bundle: .module), spoken: Self.durationSpokenText(minutes: minutes)) {
                        Text(PulseFormat.duration(minutes: minutes))
                    }
                } else {
                    // The visible timer updates itself, with hours like the Live Activity (« 1:15:12 »); VoiceOver
                    // says the duration to the nearest minute.
                    TimelineView(.periodic(from: session.startedAt, by: 60)) { context in
                        stat(String(localized: "Durée", bundle: .module),
                             spoken: Self.elapsedSpokenText(from: session.startedAt, to: context.date), updatesFrequently: true) {
                            Text(timerInterval: session.startedAt...Date.distantFuture, pauseTime: nil, countsDown: false,
                                 showsHours: true)
                        }
                    }
                }
                stat(String(localized: "Tonnage", bundle: .module), spoken: Self.tonnageSpokenText(kg: session.tonnageKg),
                     numeric: session.tonnageKg) {
                    Text(Self.tonnageText(kg: session.tonnageKg))
                }
                stat(String(localized: "Séries", bundle: .module),
                     spoken: Self.progressAccessibilityText(done: session.doneWorkingSets, planned: session.plannedWorkingSets),
                     numeric: Double(session.doneWorkingSets)) {
                    Text(Self.progressText(done: session.doneWorkingSets, planned: session.plannedWorkingSets))
                }
            }
            SessionProgressBar(done: session.doneWorkingSets, planned: session.plannedWorkingSets)
                .padding(.top, 6)
        }
        .padding(.horizontal, PulseSpacing.lg)
        .padding(.top, PulseSpacing.xs)
        .padding(.bottom, PulseSpacing.sm)
        // A validated set rolls the tonnage and the set count.
        .pulseAnimation(.snappy, value: session.tonnageKg)
        .pulseAnimation(.snappy, value: session.doneWorkingSets)
    }

    /// « Terminer », on one line. Quiet while sets remain, like « Terminer » during a run: filled, it drew the eye for the whole
    /// session. Once every set is checked it fills in, a checkmark leads it and it breathes gently: it is the only thing left
    /// to do.
    private var finishButton: some View {
        let palette = PulsePalette.accent(for: theme)
        let isDone = session.isDone
        return Button(action: onFinish) {
            HStack(spacing: 6) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.black))
                        .pulseTransition(.scale.combined(with: .opacity))
                        .accessibilityHidden(true)
                }
                Text(String(localized: "Terminer", bundle: .module))
                    .font(PulseFont.title(.subheadline))
                    .lineLimit(1)
            }
            .foregroundStyle(isDone ? Color(palette.accentInk) : PulsePalette.text)
            .padding(.horizontal, 18)
            .frame(minHeight: PulseMetrics.minTapTarget)
            .background(isDone ? AnyShapeStyle(Color(palette.accent)) : AnyShapeStyle(PulsePalette.surface2), in: Capsule())
            .breathing(isDone, glow: Color(palette.accent))
            .contentShape(Capsule())
        }
        .buttonStyle(LivePressStyle())
        .pulseAnimation(.spring(response: 0.35, dampingFraction: 0.6), value: isDone)
        .accessibilityIdentifier(LiveSessionIdentifiers.finishButton)
    }

    /// The chevron that minimizes the screen, like the one on the run: the session continues and the « Reprendre » banner reopens it.
    private func minimizeButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "chevron.down")
                .font(.title3.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .frame(width: PulseMetrics.minTapTarget, height: PulseMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(LivePressStyle())
        .accessibilityLabel(String(localized: "Réduire la séance", bundle: .module))
        .accessibilityHint(String(localized: "La séance continue en arrière-plan", bundle: .module))
        .accessibilityIdentifier(LiveSessionIdentifiers.minimizeButton)
    }

    private var menu: some View {
        Menu {
            Button(role: .destructive, action: onAbandon) {
                Label(session.isPastEntry ? String(localized: "Annuler la saisie", bundle: .module)
                        : String(localized: "Abandonner", bundle: .module), systemImage: "xmark.circle")
            }
            .accessibilityIdentifier(LiveSessionIdentifiers.abandonButton)
        } label: {
            // The same circle as the camera next to it.
            IconChip(systemName: "ellipsis", size: PulseMetrics.minTapTarget)
                .contentShape(Circle())
        }
        .accessibilityLabel(String(localized: "Menu de la séance", bundle: .module))
        .accessibilityIdentifier(LiveSessionIdentifiers.menuButton)
    }

    /// A statistic: VoiceOver reads its name then `spoken`. `numeric` rolls the digits when the value changes;
    /// `updatesFrequently` for the running duration.
    private func stat(_ name: String, spoken: String, numeric: Double? = nil, updatesFrequently: Bool = false,
                      @ViewBuilder value: () -> some View) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        return VStack(alignment: isLarge ? .leading : .center, spacing: 0) {
            Text(name).pulseEyebrow()
            Group {
                if let numeric {
                    value().pulseNumericTransition(value: numeric)
                } else {
                    value()
                }
            }
            .font(PulseFont.value(.title2))
            .foregroundStyle(PulsePalette.text)
            // One line in a row of three: without a line limit « 12 450 kg » wraps before it shrinks.
            .lineLimit(isLarge ? nil : 1)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: isLarge ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(spoken)
        .accessibilityAddTraits(updatesFrequently ? .updatesFrequently : [])
    }
}

// MARK: - Texts

extension LiveHeader {
    /// The session title; « Séance » when it has none.
    nonisolated static func titleText(_ title: String) -> String {
        title.isEmpty ? String(localized: "Séance", bundle: .module) : title
    }

    /// « 4 / 14 »: the working sets done out of planned.
    nonisolated static func progressText(done: Int, planned: Int) -> String {
        "\(done) / \(planned)"
    }

    /// « 4 séries faites sur 14 ».
    nonisolated static func progressAccessibilityText(done: Int, planned: Int) -> String {
        done == 1 ? String(localized: "1 série faite sur \(planned)", bundle: .module)
            : String(localized: "\(done) séries faites sur \(planned)", bundle: .module)
    }

    /// « Mercredi 28 octobre · 18:00 – 19:05 », in the time of the app's calendar.
    nonisolated static func pastDateText(start: Date, end: Date, calendar: Calendar) -> String {
        let locale = PulseLocale.current
        let day = start.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.wide).day().month(.wide))
        let time = { (date: Date) in FinishFlowModel.timeText(date, calendar: calendar) }
        return "\(day.prefix(1).uppercased())\(day.dropFirst()) · \(time(start)) – \(time(end))"
    }

    /// « Mercredi 28 octobre, de 18 heures à 19 heures 5 »: `pastDateText` said in words.
    nonisolated static func pastDateSpokenText(start: Date, end: Date, calendar: Calendar) -> String {
        let weekday = PulseSpoken.weekday(start, calendar: calendar)
        let day = "\(weekday.prefix(1).uppercased())\(weekday.dropFirst()) \(PulseSpoken.date(start, calendar: calendar))"
        let clock = { (date: Date) in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return PulseSpoken.clock(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        }
        return String(localized: "\(day), de \(clock(start)) à \(clock(end))", bundle: .module)
    }

    /// The entered duration, in rounded minutes.
    nonisolated static func minutes(from start: Date, to end: Date) -> Int {
        Int((max(0, end.timeIntervalSince(start)) / 60).rounded())
    }

    /// « 1 240 kg », « 62,5 kg ».
    nonisolated static func tonnageText(kg: Double) -> String {
        PulseUnits.current.weight(kg, maxFractionDigits: 1, grouped: true)
    }

    /// « 1 240 kilos ».
    nonisolated static func tonnageSpokenText(kg: Double) -> String {
        PulseSpoken.kilos((kg * 10).rounded() / 10)
    }

    /// « 1 heure 5 minutes »: the entered duration of a past session.
    nonisolated static func durationSpokenText(minutes: Int) -> String {
        PulseSpoken.duration(seconds: max(0, minutes) * 60)
    }

    /// « 12 minutes »: the elapsed time to the nearest minute; « Moins d'une minute » at the start.
    nonisolated static func elapsedSpokenText(from start: Date, to now: Date) -> String {
        let minutes = Int(max(0, now.timeIntervalSince(start)) / 60)
        guard minutes > 0 else { return String(localized: "Moins d'une minute", bundle: .module) }
        return durationSpokenText(minutes: minutes)
    }
}
