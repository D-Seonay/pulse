import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La feuille d'une douleur en cours d'année (#245), partagée par l'accueil et le Profil : la zone et l'intensité ; en
/// correction, le début, la guérison et la suppression. À présenter dans une `NavigationStack` : elle fournit « Annuler » et
/// « Enregistrer ». L'appelant enregistre, puis ferme la feuille ou y laisse le message d'échec (`form.errorMessage`).
@MainActor
public struct PainEpisodeSheet: View {
    private let form: PainEpisodeForm
    private let calendar: Calendar
    private let now: Date
    private let onCancel: () -> Void
    private let onSave: () -> Void
    private let onDelete: (() -> Void)?
    @State private var isConfirmingDelete = false

    /// `onDelete` : en correction seulement, la suppression de l'épisode, après confirmation.
    public init(form: PainEpisodeForm, calendar: Calendar, now: Date, onCancel: @escaping () -> Void,
                onSave: @escaping () -> Void, onDelete: (() -> Void)? = nil) {
        self.form = form
        self.calendar = calendar
        self.now = now
        self.onCancel = onCancel
        self.onSave = onSave
        self.onDelete = onDelete
    }

    public var body: some View {
        @Bindable var form = form
        Form {
            Section {
                ChoicePills(options: PainArea.allCases.map { (value: $0, label: $0.painName) }, selection: $form.area,
                            groupLabel: PainSheetText.area)
                    .padding(.vertical, 6)
            } header: {
                Text(PainSheetText.area)
            }
            .listRowBackground(PulsePalette.surface)
            Section {
                ChoicePills(options: PainIntensity.allCases.map { (value: $0, label: $0.label) }, selection: $form.intensity,
                            groupLabel: PainSheetText.intensity)
                    .padding(.vertical, 6)
            } header: {
                Text(PainSheetText.intensity)
            } footer: {
                Text(form.isEditing ? PainSheetText.editFooter : PainSheetText.reportFooter)
                    .foregroundStyle(PulsePalette.muted)
            }
            .listRowBackground(PulsePalette.surface)
            if form.isEditing {
                datesSection
            }
            if form.advisesConsulting {
                Section {
                    Label(PainText.consultAdvice, systemImage: "stethoscope")
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if let message = form.errorMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if onDelete != nil {
                Section {
                    Button(PainSheetText.delete, role: .destructive) { isConfirmingDelete = true }
                        .frame(minHeight: 44)
                }
                .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(form.isEditing ? PainSheetText.editTitle : PainSheetText.reportTitle)
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module), action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module), action: onSave)
                    .disabled(!form.canSave)
            }
        }
        .confirmationDialog(PainSheetText.deleteQuestion, isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button(PainSheetText.delete, role: .destructive) { onDelete?() }
        }
        .pulseAnimation(.snappy, value: form.advisesConsulting)
        .pulseAnnounceError(form.errorMessage)
        .presentationDetents([.medium, .large])
    }

    /// Le début et, une fois guérie, le jour de la guérison : jamais après maintenant, la guérison jamais avant le début.
    private var datesSection: some View {
        @Bindable var form = form
        return Section {
            DatePicker(PainSheetText.started, selection: $form.startedAt, in: ...now, displayedComponents: .date)
                .frame(minHeight: 44)
            Toggle(PainSheetText.healed, isOn: $form.isHealed)
                .tint(PulsePalette.text2)
                .frame(minHeight: 44)
            if form.isHealed {
                DatePicker(PainSheetText.healedOn, selection: $form.healedAt, in: min(form.startedAt, now)...now,
                           displayedComponents: .date)
                    .frame(minHeight: 44)
            }
        }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
        .listRowBackground(PulsePalette.surface)
    }
}

/// Les textes de la feuille d'une douleur.
enum PainSheetText {
    static var reportTitle: String { String(localized: "J'ai une douleur", bundle: .module) }
    static var editTitle: String { String(localized: "Modifier la douleur", bundle: .module) }
    static var area: String { String(localized: "Où ?", bundle: .module) }
    static var intensity: String { String(localized: "Comment ?", bundle: .module) }
    static var started: String { String(localized: "Début", bundle: .module) }
    static var healed: String { String(localized: "Guérie", bundle: .module) }
    static var healedOn: String { String(localized: "Guérie le", bundle: .module) }
    static var delete: String { String(localized: "Supprimer cette douleur", bundle: .module) }
    static var deleteQuestion: String {
        String(localized: "Supprimer cette douleur ? Elle disparaît de l'historique.", bundle: .module)
    }

    static var reportFooter: String {
        String(localized: """
            Tant qu'elle dure, Pulse remplace ou retire de tes séances les exercices qui sollicitent cette zone, sans toucher à \
            ton programme, et te demande tous les 3 jours si ça va mieux.
            """, bundle: .module)
    }

    static var editFooter: String {
        String(localized: "Corrige la zone, l'intensité ou les dates : les séances suivantes en tiennent compte.", bundle: .module)
    }
}
