import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La fiche d'un jour du carnet : la récupération du matin, les séances avec leurs notes, et le journal du soir, modifiable.
struct CarnetDayView: View {
    let model: CarnetModel
    let editor: JournalEditorModel
    let day: Date

    var body: some View {
        let shown = model.day(day) ?? CarnetDay(day: day)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if shown.recovery != nil || shown.checkIn != nil {
                    section(String(localized: "Récupération", bundle: .module)) { recovery(shown) }
                }
                if !shown.sessions.isEmpty {
                    section(String(localized: "Séances", bundle: .module)) { sessions(shown.sessions) }
                }
                section(String(localized: "Ce soir-là", bundle: .module)) {
                    JournalEditorView(model: editor)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(JournalText.dayTitle(day, calendar: model.calendar))
        .pulseInlineTitle()
        .task { await editor.load() }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(title)
            ObsidianCard {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func recovery(_ shown: CarnetDay) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let recovery = shown.recovery {
                HStack(spacing: 8) {
                    Text(JournalText.score(recovery))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                    CategoryBadge(category: recovery.category)
                }
                if let biometry = JournalText.biometry(recovery) {
                    Text(biometry)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
            if let checkIn = shown.checkIn {
                Text(JournalText.checkIn(checkIn))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func sessions(_ sessions: [WorkoutSession]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(sessions.indices, id: \.self) { index in
                if index > 0 { Divider().overlay(PulsePalette.line) }
                let session = sessions[index]
                VStack(alignment: .leading, spacing: 6) {
                    Text(JournalText.session(session))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note = session.note, !note.isEmpty {
                        Text(note)
                            .font(.footnote.italic())
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(session.exerciseNotes.indices, id: \.self) { noteIndex in
                        let note = session.exerciseNotes[noteIndex]
                        if !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(String(localized: "\(model.exerciseName(note.exercise)) : \(note.text)", bundle: .module))
                                .font(.footnote)
                                .foregroundStyle(PulsePalette.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}
