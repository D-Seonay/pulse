import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Ce que la bannière du check-in propose quand l'accès à Apple Santé n'a jamais été demandé sur cet appareil.
public struct CheckInHealthOffer {
    /// « Connecter Apple Santé » ; `nil` : la bannière le dit sans offrir l'action (l'onboarding, dont l'étape Apple Santé
    /// vient d'être passée).
    public var connect: (() -> Void)?
    /// Vrai pendant la demande : le bouton reste inactif.
    public var isConnecting: Bool
    /// L'échec de la demande, affiché au-dessus du bouton.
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
    /// « Vérifier l'accès » de la bannière « Pas de données de nuit » : l'app y ouvre son diagnostic Apple Santé (celui des
    /// Paramètres). Passé par l'environnement, sans traverser les écrans qui posent le check-in ; `nil` (aperçus, onboarding) :
    /// la bannière n'offre pas le lien.
    public var checkInHealthCheck: (() -> Void)? {
        get { self[CheckInHealthCheckKey.self] }
        set { self[CheckInHealthCheckKey.self] = newValue }
    }
}

/// Le check-in sans montre : trois questions, l'estimation en direct, puis la validation.
@MainActor
public struct CheckInView: View {
    private let form: CheckInForm
    private let scrollable: Bool
    private let errorMessage: String?
    private let isSubmitting: Bool
    private let healthOffer: CheckInHealthOffer?
    private let missing: [Factor]
    private let onSubmit: (CheckInAnswers) -> Void
    /// « Je n'ai pas de montre » (ou « Continuer sans Apple Santé ») touché sur la bannière, ou l'interrupteur de Réglages →
    /// Apple Santé.
    @AppStorage(CheckInPreferences.noWatchKey) private var noWatch = false
    @Environment(\.checkInHealthCheck) private var healthCheck

    /// `scrollable: false` : le check-in s'intègre à une page qui défile déjà (l'accueil), sans défilement, marge ni fond propres ;
    /// la page pose son titre de section au-dessus.
    /// `errorMessage` : l'échec de l'enregistrement, affiché juste au-dessus du bouton. `isSubmitting` : le bouton reste inactif
    /// pendant l'enregistrement. `healthOffer` : l'accès à Apple Santé n'a jamais été demandé, la bannière le dit (et offre de
    /// le connecter) au lieu de parler de montre ; `nil` : la bannière « Pas de données de nuit », avec « Vérifier l'accès »
    /// quand l'app le fournit (`checkInHealthCheck`). La bannière offre « Je n'ai pas de montre » (« Continuer sans Apple
    /// Santé » quand il n'est pas connecté), qui la masque pour de bon. `missing` : les facteurs que la nuit n'a pas fournis,
    /// pour que la bannière dise ce qui a été reçu et ce qui manque.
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
                // Sous les yeux, juste au-dessus du bouton qui vient d'échouer.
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

    /// « Je n'ai pas de montre », ou « Continuer sans Apple Santé » quand il n'est pas connecté : discret, sous la bannière. La
    /// bannière disparaît et ne revient plus, le check-in reste ; le focus perdu, VoiceOver dit où la remettre.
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

    /// « Connecter Apple Santé » : secondaire, le check-in garde son bouton principal. L'échec de la demande s'affiche juste
    /// au-dessus.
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

/// Les trois questions du check-in, chacune sur une échelle d'une ligne, puis l'estimation en direct. Sans bannière ni bouton :
/// le check-in du matin les pose autour (`CheckInView`), l'onboarding garde son propre bouton en bas d'écran.
@MainActor
public struct CheckInQuestions: View {
    private let form: CheckInForm
    /// La taille de l'estimation suit Dynamic Type : un grand chiffre reste lisible au réglage du texte choisi.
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
        // L'estimation change sous le focus à chaque réponse : on la dit dès qu'elle est disponible, puis quand elle change.
        .pulseAnnounce(CheckInText.announcement(score: form.estimatedScore, category: category))
    }

    /// La question et, à droite, le mot de la réponse choisie ; l'échelle ; les mots de ses deux bouts. VoiceOver lit le mot
    /// de chaque case : les repères visibles (réponse choisie, bouts de l'échelle) lui sont masqués.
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
                // L'en-tête de toutes les dalles opales : l'étiquette d'instrument de la carte de récupération.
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
