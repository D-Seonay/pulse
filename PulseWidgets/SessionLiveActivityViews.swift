import AppIntents
import PulseDesignSystem
import PulseLiveActivity
import SwiftUI
import WidgetFeature

/// The Live Activity's colors. The widgets follow the profile's theme (`WidgetThemeStore`), not the Live Activity: it
/// takes the default accent (Ivory), whose dark variant is barely distinguishable from Steel's.
/// The session is always dark (black background): the accent, its ink and the text are fixed to their dark variants. With the
/// dynamic variant, the system's light appearance would render the accent as black ink on the activity's black (1.1:1).
enum SessionActivityStyle {
    static let accent = Color(PulsePalette.accent(for: .amber).accent.dark)
    static let accentInk = Color(PulsePalette.accent(for: .amber).accentInk.dark)
    static let text = Color(PulsePalette.textRGBA)
    static let text2 = Color(PulsePalette.text2RGBA)
    static let muted = Color(PulsePalette.mutedRGBA)
}

extension View {
    /// The Live Activity sets a black background whatever the system appearance: its views always compose in dark.
    func sessionActivityDark() -> some View {
        environment(\.colorScheme, .dark)
    }
}

/// The displayed state of the activity. A stale activity (`staleDate` = rest end) counts as out of rest: the Lock Screen and
/// the Dynamic Island do not wait for an app update to hide the finished rest and its buttons.
struct SessionActivityModel {
    let content: PulseSessionAttributes.ContentState
    let isStale: Bool

    var title: String { content.title }
    var startedAt: Date { content.startedAt }
    var nextSet: String? { content.nextSet }
    var plannedSets: Int { max(content.plannedSets ?? 0, 0) }
    var doneSets: Int { min(max(content.doneSets ?? 0, 0), plannedSets) }

    /// A session with no planned set (empty free session) shows no progress.
    var showsProgress: Bool { plannedSets > 0 }

    /// The interval of the current rest; `nil` outside rest. Countdowns start from dates, never from a counter.
    var restInterval: ClosedRange<Date>? {
        guard !isStale, let restEndsAt = content.restEndsAt else { return nil }
        return min(content.restStartedAt ?? restEndsAt, restEndsAt)...restEndsAt
    }

    /// What VoiceOver reads for the title, the progress and the next set; the system timer reads the time itself.
    var spokenLabel: String {
        SessionActivityText.accessibilityLabel(title: title, isResting: restInterval != nil, nextSet: nextSet,
                                               doneSets: doneSets, plannedSets: plannedSets)
    }
}

/// The rest ring: a system timer that empties until `restEndsAt`.
struct SessionRestRing: View {
    let interval: ClosedRange<Date>

    var body: some View {
        ProgressView(timerInterval: interval, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(SessionActivityStyle.accent)
        .accessibilityHidden(true)
    }
}

/// The ring of validated work sets, like the bar at the top of the session screen. A dumbbell in the center when there is room.
struct SessionSetsRing: View {
    let state: SessionActivityModel
    var showsIcon = true

    var body: some View {
        ProgressView(value: Double(state.doneSets), total: Double(max(state.plannedSets, 1))) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(SessionActivityStyle.accent)
        .overlay {
            if showsIcon {
                Image(systemName: "dumbbell.fill")
                    .font(.caption2)
                    .imageScale(.small)
                    .foregroundStyle(SessionActivityStyle.accent)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The bar of validated work sets, under the Lock Screen header.
struct SessionProgressBar: View {
    let state: SessionActivityModel

    var body: some View {
        ProgressView(value: Double(state.doneSets), total: Double(max(state.plannedSets, 1)))
            .progressViewStyle(.linear)
            .tint(SessionActivityStyle.accent)
            .accessibilityHidden(true)
    }
}

/// Leading the header: the rest ring during a rest, otherwise the sets ring, or the dumbbell with no planned set.
struct SessionLeadingGlyph: View {
    let state: SessionActivityModel
    let iconFont: Font

    var body: some View {
        if let interval = state.restInterval {
            SessionRestRing(interval: interval)
        } else if state.showsProgress {
            SessionSetsRing(state: state)
        } else {
            Image(systemName: "dumbbell.fill")
                .font(iconFont)
                .foregroundStyle(SessionActivityStyle.accent)
                .accessibilityHidden(true)
        }
    }
}

/// The remaining rest time, or the time elapsed since the session started, as a system timer.
struct SessionClockText: View {
    let state: SessionActivityModel

    var body: some View {
        Group {
            if let interval = state.restInterval {
                Text(timerInterval: interval, pauseTime: nil, countsDown: true, showsHours: false)
            } else {
                Text(timerInterval: state.startedAt...Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// A rest button: −30 s, +30 s or Skip.
struct SessionRestButton<Intent: AppIntent>: View {
    let intent: Intent
    let title: String
    let label: String
    var isPrimary = false
    var height: CGFloat = 44

    var body: some View {
        Button(intent: intent) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: height)
                .foregroundStyle(isPrimary ? SessionActivityStyle.accentInk : SessionActivityStyle.text)
                .background(isPrimary ? SessionActivityStyle.accent : SessionActivityStyle.text.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The three rest buttons. Lower in the Dynamic Island, which caps at 160 pt of height.
struct SessionRestButtons: View {
    var height: CGFloat = 44

    var body: some View {
        HStack(spacing: 8) {
            SessionRestButton(intent: RestMinus30Intent(), title: SessionActivityText.minus30Title,
                              label: SessionActivityText.minus30Label, height: height)
            SessionRestButton(intent: RestPlus30Intent(), title: SessionActivityText.plus30Title,
                              label: SessionActivityText.plus30Label, height: height)
            SessionRestButton(intent: SkipRestIntent(), title: SessionActivityText.skipTitle,
                              label: SessionActivityText.skipLabel, isPrimary: true, height: height)
        }
    }
}

/// The next set (« Développé couché à la barre · série 3 · 12 kg × 6 »), without a caption: it reads fine on its own, and
/// VoiceOver says it with the title.
struct SessionNextSetText: View {
    let nextSet: String
    let lineLimit: Int

    var body: some View {
        Text(nextSet)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(SessionActivityStyle.text2)
            .lineLimit(lineLimit)
            .minimumScaleFactor(0.85)
            .accessibilityHidden(true)
    }
}

/// The title (« Repos » during a rest, the session's otherwise), followed by « 2 / 18 » on the same line.
struct SessionTitleLine: View {
    let state: SessionActivityModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(state.restInterval == nil ? state.title : SessionActivityText.restTitle)
                .font(.headline)
                .foregroundStyle(SessionActivityStyle.text)
                .lineLimit(1)
            if state.showsProgress {
                Text(SessionActivityText.progressText(done: state.doneSets, planned: state.plannedSets))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(SessionActivityStyle.muted)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText(value: Double(state.doneSets)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.spokenLabel)
    }
}

/// The Lock Screen, at most 160 pt tall, laid out like the expanded Dynamic Island: ring, title and « 2 / 18 », remaining time;
/// the next set across the full width; then the buttons during a rest, or the sets bar outside rest. Outside rest, the
/// next set shares its line with « Valider » (44 pt): 16 + 44 + 8 + 44 + 8 + 4 + 16, the rest height still fits.
struct SessionLockScreenView: View {
    let state: SessionActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let setID = state.validateSetID {
                SessionValidateRow(setID: setID, nextSet: state.nextSet, lineLimit: 2, height: 44)
            } else if let nextSet = state.nextSet {
                SessionNextSetText(nextSet: nextSet, lineLimit: 1)
            }
            if state.restInterval != nil {
                SessionRestButtons()
            } else if state.showsProgress {
                SessionProgressBar(state: state)
            }
        }
        .padding(16)
        // The Live Activity's Lock Screen caps at 160 pt of height: beyond that, the rest buttons would be clipped.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sessionActivityDark()
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            SessionLeadingGlyph(state: state, iconFont: .title2)
                .frame(width: 44, height: 44)
            SessionTitleLine(state: state)
                .frame(maxWidth: .infinity, alignment: .leading)
            // A system timer does not shrink: it gets cut off (« 1:… »). Its size is capped so that « 1:15:12 » fits
            // in the 124 pt reserved, right-aligned.
            SessionClockText(state: state)
                .font(PulseFont.value(.title))
                .foregroundStyle(SessionActivityStyle.accent)
                .multilineTextAlignment(.trailing)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .frame(width: 124, alignment: .trailing)
        }
    }
}

/// Leading side of the expanded Dynamic Island: the rest ring, the sets ring outside rest, or the dumbbell with no planned set.
struct SessionIslandLeading: View {
    let state: SessionActivityModel

    var body: some View {
        SessionLeadingGlyph(state: state, iconFont: .title3)
            .frame(width: 36, height: 36)
            .padding(.leading, 4)
            .sessionActivityDark()
    }
}

/// Trailing side of the expanded Dynamic Island: the remaining time, or the elapsed time. A system timer does not shrink, it
/// gets cut off (« 1:… »): the region has priority over the title, a fixed width and a capped size where « 1:15:12 » fits.
struct SessionIslandTrailing: View {
    let state: SessionActivityModel

    var body: some View {
        SessionClockText(state: state)
            .font(PulseFont.value(.title2))
            .foregroundStyle(SessionActivityStyle.accent)
            .multilineTextAlignment(.trailing)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(width: 100, alignment: .trailing)
            .padding(.trailing, 4)
            .sessionActivityDark()
    }
}

/// Center of the expanded Dynamic Island, between the ring and the time: the title and « 2 / 18 ».
struct SessionIslandCenter: View {
    let state: SessionActivityModel

    var body: some View {
        SessionTitleLine(state: state)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .sessionActivityDark()
    }
}

/// Bottom of the expanded Dynamic Island, which caps at 160 pt of height: the next set on one line, then the rest buttons;
/// outside rest, the next set and « Valider » (36 pt, like the rest buttons) on a single line.
struct SessionIslandBottom: View {
    let state: SessionActivityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let setID = state.validateSetID {
                SessionValidateRow(setID: setID, nextSet: state.nextSet, lineLimit: 1, height: 36)
            } else if let nextSet = state.nextSet {
                SessionNextSetText(nextSet: nextSet, lineLimit: 1)
            }
            if state.restInterval != nil {
                SessionRestButtons(height: 36)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sessionActivityDark()
    }
}

/// Leading side of the compact Dynamic Island: the sets ring and « 4/15 », or the dumbbell with no planned set.
struct SessionCompactLeading: View {
    let state: SessionActivityModel

    var body: some View {
        Group {
            if state.showsProgress {
                HStack(spacing: 4) {
                    SessionSetsRing(state: state, showsIcon: false)
                        .frame(width: 16, height: 16)
                    Text("\(state.doneSets)/\(state.plannedSets)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(SessionActivityStyle.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText(value: Double(state.doneSets)))
                }
                .frame(maxWidth: 56, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(SessionActivityText.progressSpoken(done: state.doneSets, planned: state.plannedSets))
            } else {
                Image(systemName: "dumbbell.fill")
                    .foregroundStyle(SessionActivityStyle.accent)
                    .accessibilityHidden(true)
            }
        }
        .sessionActivityDark()
    }
}

/// Trailing side of the compact Dynamic Island: the remaining rest time, or the elapsed time.
struct SessionCompactTime: View {
    let state: SessionActivityModel

    var body: some View {
        SessionClockText(state: state)
            .font(.caption.weight(.bold))
            .foregroundStyle(SessionActivityStyle.accent)
            .multilineTextAlignment(.trailing)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(maxWidth: 52, alignment: .trailing)
            .sessionActivityDark()
    }
}

/// The minimal Dynamic Island: the rest ring, the sets ring outside rest, or the icon with no planned set.
struct SessionMinimalView: View {
    let state: SessionActivityModel

    var body: some View {
        if let interval = state.restInterval {
            SessionRestRing(interval: interval)
                .padding(2)
                .accessibilityLabel(state.spokenLabel)
                .sessionActivityDark()
        } else if state.showsProgress {
            SessionSetsRing(state: state)
                .padding(2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(state.spokenLabel)
                .sessionActivityDark()
        } else {
            Image(systemName: "dumbbell.fill")
                .foregroundStyle(SessionActivityStyle.accent)
                .accessibilityLabel(state.spokenLabel)
                .sessionActivityDark()
        }
    }
}
