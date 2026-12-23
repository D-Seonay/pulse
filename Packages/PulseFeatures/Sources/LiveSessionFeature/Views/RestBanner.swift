import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The rest banner (spec M4 §15.1): a ring and the time left, the next set, −30 s, +30 s and Skip. It disappears
/// when the rest ends, which vibrates once. The time is shown by `Text(timerInterval:)`, the ring by a `TimelineView`.
/// The start and end of the rest are announced by the screen (`announcement(for:endReached:in:)`), as the banner is read
/// after the list. Tapping the ring, or the « agrandir » button, opens the full-screen timer (`RestFullScreen`, issue #184).
struct RestBanner: View {
    let model: LiveSessionModel
    let rest: LiveRest
    /// Big enough for a time in `.title`: the timer reads with the phone on the floor, full screen off (the default setting).
    @ScaledMetric(relativeTo: .title) private var ringSize: CGFloat = 80
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
            let isOver = context.date >= rest.endsAt
            let secondsLeft = Self.secondsLeft(of: rest, at: context.date)
            ZStack {
                if !isOver { banner(at: context.date) }
                // Outside the `if`: the view that sees the end of the rest go by does not disappear with the banner.
                Color.clear
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
                    .onChange(of: isOver) { _, over in
                        if over { model.didReachRestEnd() }
                    }
                    // 3, 2, 1: one tick per second before the long vibration.
                    .onChange(of: secondsLeft) { _, seconds in
                        model.restCountdown(secondsLeft: seconds)
                    }
            }
        }
    }

    private func banner(at now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let next = Self.nextSetText(in: model.session) {
                    Text(next)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Self.nextSetSpokenLabel(in: model.session) ?? next)
                }
                Spacer(minLength: 0)
                expandButton
            }
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    ring(at: now)
                    buttons
                }
            } else {
                HStack(spacing: 6) {
                    ring(at: now)
                    buttons
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = UnevenRoundedRectangle(topLeadingRadius: PulseMetrics.radiusSmall,
                                               topTrailingRadius: PulseMetrics.radiusSmall, style: .continuous)
            shape.fill(PulsePalette.surface2)
                .overlay(alignment: .top) { elapsedLine(at: now) }
                .clipShape(shape)
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(LiveSessionIdentifiers.restBar)
    }

    /// The line at the top of the banner, which empties with the rest: you see at a glance what is left, even from afar.
    private func elapsedLine(at now: Date) -> some View {
        let fraction = Self.remainingFraction(of: rest, at: now)
        let isEnding = Self.isEnding(rest, at: now)
        return GeometryReader { proxy in
            Rectangle()
                .fill(isEnding ? PulsePalette.signal : PulsePalette.text.opacity(0.7))
                .frame(width: proxy.size.width * fraction, height: 2)
                .pulseAnimation(.linear(duration: 1), value: fraction)
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }

    /// The ring opens the full screen: VoiceOver reads it as a button, with the time left.
    private func ring(at now: Date) -> some View {
        Button {
            model.openRestFullScreen()
        } label: {
            RestRing(rest: rest, now: now, diameter: min(ringSize, 160), lineWidth: 4, font: PulseFont.value(.title))
                .contentShape(Circle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.95))
        .accessibilityLabel(String(localized: "Repos restant", bundle: .module))
        .accessibilityValue(Self.remainingSpokenText(of: rest, at: now))
        .accessibilityHint(Self.expandHint)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier(LiveSessionIdentifiers.restRing)
    }

    /// « Agrandir »: the same opening as the ring, for those who do not guess it can be tapped. The touch area covers 44 pt,
    /// without enlarging the next set row.
    private var expandButton: some View {
        Button {
            model.openRestFullScreen()
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.9))
        .padding(.vertical, -14)
        .padding(.trailing, -8)
        .accessibilityLabel(Self.expandLabel)
        .accessibilityIdentifier(LiveSessionIdentifiers.restExpand)
    }

    /// The three buttons, in a column at accessibility sizes so that each keeps the width of its text.
    private var buttons: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            button(Self.minus30Title, spoken: Self.minus30Spoken, identifier: LiveSessionIdentifiers.restMinus30) {
                await Self.restMinus30(on: model)
            }
            button(Self.plus30Title, spoken: Self.plus30Spoken, identifier: LiveSessionIdentifiers.restPlus30) {
                await model.restPlus30()
            }
            button(Self.skipTitle, spoken: Self.skipSpoken, identifier: LiveSessionIdentifiers.restSkip, isProminent: true) {
                await Self.skipRest(on: model)
            }
        }
    }

    private func button(_ title: String, spoken: String, identifier: String, isProminent: Bool = false,
                        action: @escaping () async -> Void) -> some View {
        let palette = PulsePalette.accent(for: theme)
        return Button {
            Task { await action() }
        } label: {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isProminent ? Color(palette.accentInk) : PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight)
                .background(isProminent ? AnyShapeStyle(Color(palette.accent)) : AnyShapeStyle(PulsePalette.surface), in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.95))
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - −30 s, Skip

/// The gestures of the banner and of the full screen go through here: a single announcement, whichever view is touched.
extension RestBanner {
    /// Removes 30 s; if the rest stops, the banner (or the full screen) disappears and it says that the rest is over.
    static func restMinus30(on model: LiveSessionModel) async {
        await model.restMinus30()
        guard model.session.rest == nil else { return }
        PulseAnnouncement.post(restEndedText(next: nextSetSpokenText(in: model.session)))
    }

    /// Skips the rest and says so: the banner (or the full screen), which had focus, disappears.
    static func skipRest(on model: LiveSessionModel) async {
        await model.skipRest()
        guard model.session.rest == nil else { return }
        PulseAnnouncement.post(restSkippedText(next: nextSetSpokenText(in: model.session)))
    }

    static var minus30Title: String { String(localized: "\u{2212}30 s", bundle: .module) }
    static var minus30Spoken: String { String(localized: "Retirer 30 secondes", bundle: .module) }
    static var plus30Title: String { String(localized: "+30 s", bundle: .module) }
    static var plus30Spoken: String { String(localized: "Ajouter 30 secondes", bundle: .module) }
    static var skipTitle: String { String(localized: "Passer", bundle: .module) }
    static var skipSpoken: String { String(localized: "Passer le repos", bundle: .module) }
    /// The « agrandir » button of the banner.
    nonisolated static var expandLabel: String { String(localized: "Minuteur en plein écran", bundle: .module) }
    /// The hint of the banner ring, which opens the full screen.
    nonisolated static var expandHint: String { String(localized: "Ouvre le minuteur en plein écran.", bundle: .module) }
}

// MARK: - Texts

/// A rest announcement and what identifies it: the same rest is announced only once when it starts (even after +30 s or
/// −30 s, which only touch the end) and once when it ends.
struct RestAnnouncement: Equatable {
    enum Event: Hashable {
        case started(Date)
        case ended(Date)
    }

    let event: Event
    let text: String
}

extension RestBanner {
    typealias Announcement = RestAnnouncement

    /// The announcement of the current rest: « Repos de 1 minute 30 » while it runs, « Repos terminé. Série suivante : … » once
    /// its end is reached (`endReached`, the start of the rest whose end has rung); `nil` with no rest.
    nonisolated static func announcement(for rest: LiveRest?, endReached: Date?, in session: LiveSession) -> Announcement? {
        guard let rest else { return nil }
        if endReached == rest.startedAt {
            return Announcement(event: .ended(rest.startedAt), text: restEndedText(next: nextSetSpokenText(in: session)))
        }
        let seconds = Int(rest.endsAt.timeIntervalSince(rest.startedAt).rounded())
        return Announcement(event: .started(rest.startedAt), text: restStartedText(seconds: seconds))
    }

    /// « Repos de 1 minute 30 ».
    nonisolated static func restStartedText(seconds: Int) -> String {
        String(localized: "Repos de \(PulseSpoken.duration(seconds: seconds))", bundle: .module)
    }

    /// « Repos terminé. Série suivante : Développé couché, série 3 : 70 kilos, 5 répétitions »; « Repos terminé » when everything
    /// is validated.
    nonisolated static func restEndedText(next: String?) -> String {
        guard let next else { return String(localized: "Repos terminé", bundle: .module) }
        return String(localized: "Repos terminé. Série suivante : \(next)", bundle: .module)
    }

    /// « Repos passé. Série suivante : … »; « Repos passé » when everything is validated.
    nonisolated static func restSkippedText(next: String?) -> String {
        guard let next else { return String(localized: "Repos passé", bundle: .module) }
        return String(localized: "Repos passé. Série suivante : \(next)", bundle: .module)
    }

    /// « 1 minute 30 »: the time left, rounded up to the next second like the displayed timer.
    nonisolated static func remainingSpokenText(of rest: LiveRest, at now: Date) -> String {
        let seconds = Int(max(0, rest.endsAt.timeIntervalSince(now)).rounded(.up))
        return PulseSpoken.duration(seconds: seconds)
    }

    /// « Développé couché, série 3 : 70 kilos, 5 répétitions »: the next set said in words; `nil` when everything is validated.
    nonisolated static func nextSetSpokenText(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet) else { return nil }
        let exercise = session.exercises[next.exerciseIndex]
        let set = exercise.sets[next.setIndex]
        let title = String(localized: "\(exercise.name), série \(next.setIndex + 1)", bundle: .module)
        guard let planned = LiveSetRow.plannedSpokenText(for: set, loadKind: exercise.loadKind,
                                                         tracksDuration: exercise.tracksDuration) else { return title }
        return String(localized: "\(title) : \(planned)", bundle: .module)
    }

    /// « Série suivante : Développé couché, série 3 : 70 kilos, 5 répétitions ».
    nonisolated static func nextSetSpokenLabel(in session: LiveSession) -> String? {
        nextSetSpokenText(in: session).map { String(localized: "Série suivante : \($0)", bundle: .module) }
    }

    /// « Développé couché, série 3 : 70 kg × 5 »: the unvalidated set after the last validated one; `nil` when everything is
    /// validated.
    nonisolated static func nextSetText(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet), let title = nextSetTitle(in: session) else { return nil }
        let exercise = session.exercises[next.exerciseIndex]
        guard let planned = exercise.plannedText(for: exercise.sets[next.setIndex]) else {
            return title
        }
        return String(localized: "\(title) : \(planned)", bundle: .module)
    }

    /// « 70 kg × 5 »: the next set's planned values on their own; `nil` without values or once every set is checked.
    nonisolated static func nextSetPlannedText(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet) else { return nil }
        let exercise = session.exercises[next.exerciseIndex]
        return exercise.plannedText(for: exercise.sets[next.setIndex])
    }

    /// « Développé couché, série 3 »: the same next set, without its planned values, for the « Reprendre la
    /// séance » banner where space is short; `nil` when everything is validated.
    nonisolated static func nextSetTitle(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet) else { return nil }
        return String(localized: "\(session.exercises[next.exerciseIndex].name), série \(next.setIndex + 1)", bundle: .module)
    }

    /// The seconds left, rounded up like the displayed timer.
    nonisolated static func secondsLeft(of rest: LiveRest, at now: Date) -> Int {
        Int(max(0, rest.endsAt.timeIntervalSince(now)).rounded(.up))
    }

    /// True in the last 5 seconds of the rest.
    nonisolated static func isEnding(_ rest: LiveRest, at now: Date) -> Bool {
        let seconds = secondsLeft(of: rest, at: now)
        return seconds > 0 && seconds <= 5
    }

    /// The share of the rest that is left, from 1 to 0. +30 s lengthens the reference duration, only the end moving.
    nonisolated static func remainingFraction(of rest: LiveRest, at now: Date) -> Double {
        let total = rest.endsAt.timeIntervalSince(rest.startedAt)
        guard total > 0 else { return 0 }
        return min(1, max(0, rest.endsAt.timeIntervalSince(now) / total))
    }
}
