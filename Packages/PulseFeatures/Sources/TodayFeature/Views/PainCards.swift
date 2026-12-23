import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The morning question about an ongoing pain (#245): « Ton épaule, ça va mieux ? », three answers, and the advice to
/// see someone when the area is unusable or the pain has lasted two weeks.
struct PainFollowUpCard: View {
    let episode: PainEpisode
    let advisesConsulting: Bool
    var errorMessage: String?
    var isAnswering = false
    let onAnswer: (PainFollowUpAnswer) -> Void

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(String(localized: "Suivi de ta douleur", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                Text(episode.area.followUpQuestion)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if advisesConsulting {
                    ConsultAdvice()
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                answers
            }
        }
        .accessibilityIdentifier(TodayIdentifiers.painFollowUp)
        .pulseAnnounceError(errorMessage)
    }

    /// The three answers side by side, stacked when they do not fit on one line.
    private var answers: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons(lineLimit: 1) }
            // Stacked, the answers wrap rather than get cut (« Pareil ou pire » at large sizes).
            VStack(spacing: 8) { buttons(lineLimit: nil) }
        }
        .disabled(isAnswering)
    }

    @ViewBuilder
    private func buttons(lineLimit: Int?) -> some View {
        ForEach(PainFollowUpAnswer.allCases, id: \.self) { answer in
            Button(answer.label(for: episode.area)) { onAnswer(answer) }
                .buttonStyle(SecondaryButtonStyle())
                .lineLimit(lineLimit)
                .accessibilityIdentifier(TodayIdentifiers.painAnswer(answer))
        }
    }
}

/// Under today's session: « J'ai une douleur », discreet; with ongoing pains, the list (area, intensity, duration), the
/// advice to see someone if needed, and what the session does about it.
struct PainCard: View {
    let model: TodayModel

    var body: some View {
        let active = model.activePains
        if active.isEmpty {
            reportButton(String(localized: "J'ai une douleur", bundle: .module))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ObsidianCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(String(localized: "Douleurs en cours", bundle: .module))
                        .pulseEyebrow(PulsePalette.text2)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(active) { episode in
                        row(episode)
                    }
                    if active.contains(where: model.advisesConsulting) {
                        ConsultAdvice()
                    }
                    Text(String(localized: "Ta séance du jour laisse ces zones au repos. Pulse te demande tous les 3 jours si ça va mieux.",
                                bundle: .module))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    reportButton(String(localized: "Signaler une autre douleur", bundle: .module))
                }
            }
            .accessibilityIdentifier(TodayIdentifiers.painCard)
        }
    }

    /// « Épaules · Douleur », then « Depuis 4 jours ».
    private func row(_ episode: PainEpisode) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(localized: "\(episode.area.painName) · \(episode.intensity.label)", bundle: .module))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            Spacer(minLength: 8)
            Text(model.painDuration(episode))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        .accessibilityElement(children: .combine)
    }

    private func reportButton(_ title: String) -> some View {
        Button(action: model.openPainReport) {
            Label(title, systemImage: "bandage")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "Choisis la zone et l'intensité : la séance du jour s'adapte", bundle: .module))
        .accessibilityIdentifier(TodayIdentifiers.painReport)
    }
}

/// The advice to see someone, sober: an icon in the signal color and a sentence. Pulse makes no diagnosis.
struct ConsultAdvice: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "stethoscope")
                .foregroundStyle(PulsePalette.signal)
                .accessibilityHidden(true)
            Text(PainText.consultAdvice)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
