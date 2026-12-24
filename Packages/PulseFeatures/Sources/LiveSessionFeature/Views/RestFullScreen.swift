import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The full-screen rest timer (issue #184), to read from afar, phone on the floor or on a bench: a very large
/// ring and the time left (`RestRing`, the same as the banner), the next set, and big buttons −30 s, +30 s and
/// Skip, which go through the same gestures as the banner. Pure black, like the session (spec M4 §14.2).
///
/// It closes with ✕, by swiping down, by the VoiceOver escape gesture, and by itself at the end of the rest, after the
/// vibration (`LiveSessionModel.didReachRestEnd`). From its appearance to its disappearance, the screen stays on and landscape is
/// allowed (`RestScreenControl`). It posts no start or end announcement: the session screen, left underneath, posts them once.
struct RestFullScreen: View {
    let model: LiveSessionModel
    @State private var dragOffset: CGFloat = 0
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    /// The downward swipe that closes the screen, in points.
    static let dismissDistance: CGFloat = 120

    var body: some View {
        ZStack(alignment: .topLeading) {
            PulsePalette.liveBackground.ignoresSafeArea()
            if let rest = model.session.rest {
                TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
                    let isOver = context.date >= rest.endsAt
                    content(rest: rest, now: context.date)
                        // The banner, covered, may no longer redraw: the full screen also drives the countdown and the
                        // end of the rest. The model vibrates only once per second and per rest.
                        .onChange(of: isOver, initial: true) { _, over in
                            if over { model.didReachRestEnd() }
                        }
                        .onChange(of: RestBanner.secondsLeft(of: rest, at: context.date)) { _, seconds in
                            model.restCountdown(secondsLeft: seconds)
                        }
                }
            }
            grabber
            closeButton
        }
        .offset(y: dragOffset)
        .gesture(dismissDrag)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(LiveSessionIdentifiers.restFullScreen)
        .accessibilityAction(.escape) { close() }
        // Sleep prevention and orientation follow the displayed full screen, not the model's request.
        .onAppear {
            model.restFullScreenDidAppear()
            // The request dropped during the opening animation (end of the rest): we leave right away.
            if !model.isRestFullScreen { dismiss() }
        }
        // A close requested by the model that SwiftUI would have lost during an animation: the view closes itself.
        .onChange(of: model.isRestFullScreen) { _, requested in
            if !requested { dismiss() }
        }
        .onDisappear { model.restFullScreenDidDisappear() }
        .preferredColorScheme(.dark)
    }

    // MARK: Layout

    /// In portrait, the ring, the next set then the buttons in a column; phone horizontal (wider than tall),
    /// the ring on the left and the rest on the right. The whole is centered on the height; at large text sizes, the page
    /// scrolls rather than clipping.
    private func content(rest: LiveRest, now: Date) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            ScrollView {
                Group {
                    if size.width > size.height {
                        HStack(spacing: 32) {
                            ring(rest: rest, now: now, diameter: max(120, min(size.height - 32, size.width * 0.45)))
                            VStack(spacing: PulseSpacing.xl) {
                                nextSet
                                buttons
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .padding(.vertical, PulseSpacing.lg)
                    } else {
                        VStack(spacing: 32) {
                            ring(rest: rest, now: now, diameter: portraitDiameter(in: size))
                            nextSet
                            buttons
                        }
                        .padding(.top, 64)
                        .padding(.bottom, PulseSpacing.lg)
                    }
                }
                .padding(.horizontal, PulseSpacing.xl)
                .frame(minHeight: size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// The largest ring that leaves room for the next set and the buttons, smaller when the buttons stack.
    private func portraitDiameter(in size: CGSize) -> CGFloat {
        let share: CGFloat = typeSize.isAccessibilitySize ? 0.36 : 0.5
        return max(160, min(size.width - 48, size.height * share))
    }

    private func ring(rest: LiveRest, now: Date, diameter: CGFloat) -> some View {
        RestRing(rest: rest, now: now, diameter: diameter, lineWidth: max(8, diameter * 0.035),
                 font: PulseFont.value(size: diameter * 0.28, weight: .semibold))
    }

    /// « SÉRIE SUIVANTE », « Développé couché, série 3 », then « 70 kg × 5 » large, on one line: what you read from afar to
    /// load the bar. VoiceOver says it all in words.
    @ViewBuilder
    private var nextSet: some View {
        if let title = RestBanner.nextSetTitle(in: model.session) {
            VStack(spacing: PulseSpacing.sm) {
                Text(String(localized: "Série suivante", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let planned = RestBanner.nextSetPlannedText(in: model.session) {
                    Text(planned)
                        .font(PulseFont.value(.largeTitle, weight: .bold))
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(RestBanner.nextSetSpokenLabel(in: model.session) ?? title)
        }
    }

    // MARK: Buttons

    /// Side by side if they fit, in a column otherwise, and always in a column at accessibility sizes.
    @ViewBuilder
    private var buttons: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: PulseSpacing.md) { buttonRow }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PulseSpacing.md) { buttonRow }
                VStack(spacing: PulseSpacing.md) { buttonRow }
            }
        }
    }

    @ViewBuilder
    private var buttonRow: some View {
        button(RestBanner.minus30Title, spoken: RestBanner.minus30Spoken,
               identifier: LiveSessionIdentifiers.restFullScreenMinus30) { await RestBanner.restMinus30(on: model) }
        button(RestBanner.plus30Title, spoken: RestBanner.plus30Spoken,
               identifier: LiveSessionIdentifiers.restFullScreenPlus30) { await model.restPlus30() }
        button(RestBanner.skipTitle, spoken: RestBanner.skipSpoken, identifier: LiveSessionIdentifiers.restFullScreenSkip,
               isProminent: true) { await RestBanner.skipRest(on: model) }
    }

    private func button(_ title: String, spoken: String, identifier: String, isProminent: Bool = false,
                        action: @escaping () async -> Void) -> some View {
        let palette = PulsePalette.accent(for: theme)
        return Button {
            Task { await action() }
        } label: {
            Text(title)
                .font(.title2.weight(.bold))
                .foregroundStyle(isProminent ? Color(palette.accentInk) : PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, PulseSpacing.lg)
                .frame(maxWidth: .infinity, minHeight: PulseMetrics.heroControl)
                .background(isProminent ? AnyShapeStyle(Color(palette.accent)) : AnyShapeStyle(PulsePalette.surface2),
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.95))
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Close

    private var closeButton: some View {
        Button {
            close()
        } label: {
            Image(systemName: "xmark")
                .font(.title3.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
                .frame(width: 48, height: 48)
                .background(PulsePalette.surface2, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.9))
        .padding(PulseSpacing.lg)
        .accessibilityLabel(Self.closeLabel)
        .accessibilityIdentifier(LiveSessionIdentifiers.restFullScreenClose)
    }

    /// The handle at the top, which says you can swipe down to go back to the session.
    private var grabber: some View {
        Capsule()
            .fill(PulsePalette.text2.opacity(0.5))
            .frame(width: 40, height: 5)
            .padding(.top, PulseSpacing.sm)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    /// The full screen follows the finger downward; beyond `dismissDistance` (or flung), it closes, otherwise it comes back.
    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                dragOffset = max(0, value.translation.height)
            }
            .onEnded { value in
                let isDownward = value.translation.height > abs(value.translation.width)
                if isDownward, max(value.translation.height, value.predictedEndTranslation.height) > Self.dismissDistance {
                    close()
                } else {
                    PulseMotion.perform(.spring(response: 0.3, dampingFraction: 0.8), reduceMotion: reduceMotion) {
                        dragOffset = 0
                    }
                }
            }
    }

    /// ✕, swipe and escape always close: the request drops, and `dismiss()` closes the view even if the model
    /// no longer requested it.
    private func close() {
        model.closeRestFullScreen()
        dismiss()
    }

    /// « Revenir à la séance ».
    nonisolated static var closeLabel: String {
        String(localized: "Revenir à la séance", bundle: .module)
    }
}

extension View {
    /// The full-screen rest timer on iPhone; the Mac sheet, where the tests run, has no full screen.
    func restFullScreenCover(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }
}
