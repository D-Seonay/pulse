import PulseDesignSystem
import PulseDomain
import SwiftUI

/// What the check-in banner offers when Apple Health access has never been requested on this device.
public struct CheckInHealthOffer {
    /// « Connecter Apple Santé »; `nil`: the banner says it without offering the action (onboarding, whose Apple Health step was just
    /// skipped).
    public var connect: (() -> Void)?
    /// True during the request: the button stays inactive.
    public var isConnecting: Bool
    /// The request failure, shown above the button.
    public var errorMessage: String?

    public init(connect: (() -> Void)? = nil, isConnecting: Bool = false, errorMessage: String? = nil) {
        self.connect = connect
        self.isConnecting = isConnecting
        self.errorMessage = errorMessage
    }
}

private struct CheckInHealthCheckKey: EnvironmentKey {
    static var defaultValue: (() -> Void)? { nil }
}

extension EnvironmentValues {
    /// « Vérifier l'accès » of the « Pas de données de nuit » banner: the app opens its Apple Health diagnostic (the one in Settings).
    /// Passed through the environment, without crossing the screens that host the check-in; `nil` (previews, onboarding): the banner
    /// does not offer the link.
    public var checkInHealthCheck: (() -> Void)? {
        get { self[CheckInHealthCheckKey.self] }
        set { self[CheckInHealthCheckKey.self] = newValue }
    }
}

/// The check-in without a watch: three questions, the live estimate, then the confirmation.
@MainActor
public struct CheckInView: View {
    private let form: CheckInForm
    private let scrollable: Bool
    private let errorMessage: String?
    private let isSubmitting: Bool
    private let healthOffer: CheckInHealthOffer?
    private let missing: [Factor]
    private let onSubmit: (CheckInAnswers) -> Void
    /// « Je n'ai pas de montre » (or « Continuer sans Apple Santé ») tapped on the banner, or the switch in Settings → Apple Health.
    @AppStorage(CheckInPreferences.noWatchKey) private var noWatch = false
    @Environment(\.checkInHealthCheck) private var healthCheck

    /// `scrollable: false`: the check-in fits in a page that already scrolls (Today), with no scrolling, margin or background of its own;
    /// the page puts its section title above.
    /// `errorMessage`: the save failure, shown just above the button. `isSubmitting`: the button stays inactive while saving.
    /// `healthOffer`: Apple Health access was never requested, the banner says so (and offers to connect it) instead of talking about
    /// a watch; `nil`: the « Pas de données de nuit » banner, with « Vérifier l'accès » when the app provides it (`checkInHealthCheck`).
    /// The banner offers « Je n'ai pas de montre » (« Continuer sans Apple Santé » when it is not connected), which hides it for good.
    /// `missing`: the factors the night did not provide, so the banner says what was received and what is missing.
    public init(form: CheckInForm, scrollable: Bool = true, errorMessage: String? = nil, isSubmitting: Bool = false,
                healthOffer: CheckInHealthOffer? = nil, missing: [Factor] = Factor.allCases,
                onSubmit: @escaping (CheckInAnswers) -> Void) {
        self.form = form
        self.scrollable = scrollable
        self.errorMessage = errorMessage
        self.isSubmitting = isSubmitting
        self.healthOffer = healthOffer
        self.missing = missing
        self.onSubmit = onSubmit
    }

    @ViewBuilder
    public var body: some View {
        if scrollable {
            ScrollView {
                content.padding(PulseMetrics.spacing)
            }
            .background(PulsePalette.background)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            if CheckInText.showsBanner(noWatch: noWatch) {
                banner
                    .transition(.opacity)
            }
            CheckInQuestions(form: form)
            if let errorMessage {
                // Right in view, just above the button that just failed.
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            submitButton
            Text(CheckInText.increaseNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .pulseAnimation(.snappy, value: noWatch)
    }

    private var banner: some View {
        let healthRequested = healthOffer == nil
        let text = CheckInText.banner(healthRequested: healthRequested, missing: missing)
        return ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                HStack(spacing: PulseSpacing.md) {
                    Image(systemName: CheckInText.bannerSymbol(healthRequested: healthRequested, missing: missing))
                        .font(.title2)
                        .foregroundStyle(PulsePalette.warn)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                        Text(text.title)
                            .font(.subheadline.weight(.bold))
                        Text(text.message)
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                    }
                }
                if let healthOffer, let connect = healthOffer.connect {
                    connectButton(healthOffer, action: connect)
                }
                if let healthCheck, CheckInText.offersAccessCheck(healthRequested: healthRequested, missing: missing) {
                    Button(String(localized: "Vérifier l'accès", bundle: .module), action: healthCheck)
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityHint(String(localized: "Ouvre le diagnostic Apple Santé", bundle: .module))
                }
                noWatchButton(healthRequested: healthRequested)
            }
        }
    }

    /// « Je n'ai pas de montre », or « Continuer sans Apple Santé » when it is not connected: discreet, under the banner. The banner
    /// disappears and does not come back, the check-in stays; with focus lost, VoiceOver says where to bring it back.
    private func noWatchButton(healthRequested: Bool) -> some View {
        Button {
            noWatch = true
            PulseAnnouncement.post(String(localized: "Bannière masquée. Tu peux la remettre dans Réglages, Apple Santé.",
                                          bundle: .module))
        } label: {
            Text(CheckInText.dismissLabel(healthRequested: healthRequested))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .underline()
                .frame(maxWidth: .infinity, minHeight: PulseMetrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "Masque cette bannière chaque matin", bundle: .module))
    }

    /// « Connecter Apple Santé »: secondary, the check-in keeps its primary button. The request failure shows just above.
    @ViewBuilder
    private func connectButton(_ offer: CheckInHealthOffer, action: @escaping () -> Void) -> some View {
        if let message = offer.errorMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(PulsePalette.bad)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button(String(localized: "Connecter Apple Santé", bundle: .module), action: action)
            .buttonStyle(SecondaryButtonStyle())
            .disabled(offer.isConnecting)
            .accessibilityHint(String(localized: "Ouvre la demande d'accès d'Apple Santé", bundle: .module))
    }

    private var submitButton: some View {
        Button(String(localized: "Utiliser ce score aujourd'hui", bundle: .module)) {
            if let answers = form.answers { onSubmit(answers) }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(form.answers == nil || isSubmitting)
    }
}

/// The three check-in questions, each on a one-line scale, then the live estimate. No banner or button: the morning check-in places
/// them around (`CheckInView`), onboarding keeps its own button at the bottom of the screen.
@MainActor
public struct CheckInQuestions: View {
    private let form: CheckInForm
    /// The estimate size follows Dynamic Type: a large number stays readable at the chosen text setting.
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 64

    public init(form: CheckInForm) {
        self.form = form
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(CheckInQuestion.allCases, id: \.self) { question in
                questionBlock(question)
            }
            estimationCard
        }
        // The estimate changes under focus on every answer: announce it as soon as it is available, then when it changes.
        .pulseAnnounce(CheckInText.announcement(score: form.estimatedScore, category: category))
    }

    /// The question and, on the right, the word of the chosen answer; the scale; the words at its two ends. VoiceOver reads the word of
    /// each box: the visible cues (chosen answer, scale ends) are hidden from it.
    private func questionBlock(_ question: CheckInQuestion) -> some View {
        let ends = question.scaleEnds
        return VStack(alignment: .leading, spacing: PulseSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.sm) {
                Text(question.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let chosen = question.label(for: form.selection[question]) {
                    Text(chosen)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                        .accessibilityHidden(true)
                }
            }
            ScalePills(
                options: question.scale.map { ScalePills.Option(value: $0.value, label: $0.number, spokenLabel: $0.label) },
                selection: binding(for: question),
                groupLabel: question.title
            )
            HStack {
                Text(ends.worst)
                Spacer(minLength: PulseSpacing.sm)
                Text(ends.best)
            }
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
            .padding(.horizontal, PulseSpacing.xs)
            .accessibilityHidden(true)
        }
    }

    private func binding(for question: CheckInQuestion) -> Binding<Int?> {
        Binding(
            get: { form.selection[question] },
            set: { form.selection[question] = $0 }
        )
    }

    private var estimationCard: some View {
        OpalCard {
            VStack(spacing: PulseSpacing.xs) {
                // The header of all opal tiles: the instrument label of the recovery card.
                Text(String(localized: "Estimation", bundle: .module))
                    .pulseEyebrow(PulsePalette.opalMuted)
                    .opalClearing()
                Text(scoreText)
                    .font(PulseFont.score(size: scoreSize))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .pulseNumericTransition(value: form.estimatedScore ?? 0)
                categoryLine
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(CheckInText.estimation(score: form.estimatedScore, category: category))
        }
    }

    @ViewBuilder
    private var categoryLine: some View {
        if let category {
            CategoryBadge(category: category, onOpal: true)
        } else {
            Text(String(localized: "Réponds aux trois questions", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.opalMuted)
                .opalClearing()
        }
    }

    private var category: RecoveryCategory? {
        form.estimatedScore.map { RecoveryCategory(score: $0) }
    }

    private var scoreText: String {
        form.estimatedScore.map { String(Int($0.rounded())) } ?? PulseFormat.dash
    }
}

#Preview("Vide") {
    CheckInView(form: CheckInForm(), onSubmit: { _ in })
}

#Preview("Pas de données de nuit, vérifier l'accès") {
    CheckInView(form: CheckInForm(), onSubmit: { _ in })
        .environment(\.checkInHealthCheck, {})
}

#Preview("Apple Santé jamais demandé") {
    CheckInView(form: CheckInForm(), healthOffer: CheckInHealthOffer(connect: {}), onSubmit: { _ in })
}

#Preview("Vide, accessibilité 3") {
    CheckInView(form: CheckInForm(), onSubmit: { _ in })
        .dynamicTypeSize(.accessibility3)
}

#Preview("Rempli, accessibilité 3") {
    let form = CheckInForm()
    form.selection = [.sleep: 3, .pain: 3, .motivation: 3]
    return CheckInView(form: form, onSubmit: { _ in })
        .dynamicTypeSize(.accessibility3)
}

#Preview("Rempli") {
    let form = CheckInForm()
    form.selection = [.sleep: 3, .pain: 3, .motivation: 3]
    return CheckInView(form: form, onSubmit: { _ in })
}

#Preview("Rempli, échec de l'enregistrement") {
    let form = CheckInForm()
    form.selection = [.sleep: 3, .pain: 3, .motivation: 3]
    return CheckInView(form: form, errorMessage: "Pulse n'a pas pu enregistrer ton check-in.", onSubmit: { _ in })
}

#Preview("Variabilité seule, pas de nuit") {
    CheckInView(form: CheckInForm(), missing: [.restingHeartRate, .sleep], onSubmit: { _ in })
}
