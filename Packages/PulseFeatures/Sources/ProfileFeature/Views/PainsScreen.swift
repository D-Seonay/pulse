import CheckInFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// L'historique des douleurs en cours d'année (#245) : celles en cours (zone, intensité, durée, conseil de consulter), puis les
/// passées (durée, jour de la guérison). Toucher une douleur ouvre sa correction, qui permet aussi de la supprimer.
struct PainsScreen: View {
    @State private var model: PainsModel

    init(service: PainService, calendar: Calendar, now: @escaping @Sendable () -> Date) {
        _model = State(initialValue: PainsModel(service: service, calendar: calendar, now: now))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(String(localized: "J'ai une douleur", bundle: .module), systemImage: "bandage", action: model.openReport)
                    .buttonStyle(SecondaryButtonStyle())
                if model.hasLoaded, model.episodes.isEmpty {
                    ProfileEmptyNote(heading: String(localized: "Aucune douleur signalée", bundle: .module),
                                     reason: String(localized: """
                                         Une gêne qui apparaît ? Signale-la : Pulse laisse la zone au repos dans tes séances et \
                                         suit son retour.
                                         """, bundle: .module))
                }
                if !model.active.isEmpty {
                    section(String(localized: "En cours", bundle: .module), episodes: model.active)
                }
                if !model.past.isEmpty {
                    section(String(localized: "Passées", bundle: .module), episodes: model.past)
                }
                Text(PainText.consultAdvice)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground()
        .navigationTitle(String(localized: "Douleurs", bundle: .module))
        .pulseInlineTitle()
        .task { await model.load() }
        .refreshable { await model.load() }
        .pulseAnnounceError(model.errorMessage)
        .sheet(isPresented: isShowingForm) {
            if let form = model.form {
                NavigationStack {
                    PainEpisodeSheet(form: form, calendar: model.calendar, now: model.now(), onCancel: { model.form = nil },
                                     onSave: { Task { await model.save() } },
                                     onDelete: form.isEditing ? { Task { await model.delete() } } : nil)
                }
            }
        }
    }

    private var isShowingForm: Binding<Bool> {
        Binding(get: { model.form != nil }, set: { if !$0 { model.form = nil } })
    }

    private func section(_ title: String, episodes: [PainEpisode]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(title)
            ForEach(episodes) { episode in
                Button { model.openEdit(episode) } label: { row(episode) }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityHint(String(localized: "Corriger ou supprimer", bundle: .module))
            }
        }
    }

    /// « Épaules · Douleur », la durée, et le conseil de consulter quand il y a lieu.
    private func row(_ episode: PainEpisode) -> some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(localized: "\(episode.area.painName) · \(episode.intensity.label)", bundle: .module))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(PulsePalette.muted)
                        .accessibilityHidden(true)
                }
                Text(model.duration(episode))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                if model.advisesConsulting(episode) {
                    Label(String(localized: "Pense à consulter", bundle: .module), systemImage: "stethoscope")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(PulsePalette.signal)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
