import PhotosFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le détail d'une séance passée (spec M4 §12) : le résumé, la carte musculaire, la note, puis les exercices et leurs séries.
/// « Modifier » corrige la note, le RPE et les séries (spec M6 §8). « Enregistrer comme routine » ajoute la séance au programme
/// et rend la main avec la routine à ouvrir ; « Supprimer » demande confirmation. À présenter dans une pile de navigation.
public struct SessionDetailView: View {
    @State private var model: SessionDetailModel
    @State private var confirmsDeletion = false
    @State private var correction: CorrectionDraft?
    @State private var isWorking = false
    @State private var errorMessage: String?
    private let onRoutineSaved: (UUID, UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    /// `onRoutineSaved` reçoit le programme et la routine créés, pour ouvrir l'éditeur. Le modèle est gardé par l'écran :
    /// le premier reçu l'emporte, comme le veut `@State`.
    public init(model: SessionDetailModel, onRoutineSaved: @escaping (UUID, UUID) -> Void = { _, _ in }) {
        _model = State(initialValue: model)
        self.onRoutineSaved = onRoutineSaved
    }

    public var body: some View {
        Group {
            if model.isMissing {
                message(String(localized: "Cette séance est introuvable. Elle a peut-être été supprimée.", bundle: .module))
            } else if let session = model.session {
                list(session)
            } else if let failure = model.errorMessage {
                message(failure)
            } else {
                ProgressView()
                    .accessibilityLabel(String(localized: "Chargement de la séance", bundle: .module))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(PulsePalette.background)
        .navigationTitle(model.session?.title ?? String(localized: "Séance", bundle: .module))
        .pulseInlineTitle()
        .confirmationDialog(String(localized: "Supprimer cette séance ?", bundle: .module), isPresented: $confirmsDeletion,
                            titleVisibility: .visible) {
            Button(String(localized: "Supprimer", bundle: .module), role: .destructive) { Task { await delete() } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "Elle disparaît de ton historique et tes records sont recalculés.", bundle: .module))
        }
        .toolbar {
            if model.session != nil {
                ToolbarItem(placement: .primaryAction) {
                    ShareCardButton(content: model.shareContent, photos: model.photos?.shareCardPhotos ?? [])
                        .disabled(isWorking)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(String(localized: "Modifier", bundle: .module)) { correction = model.correction().map(CorrectionDraft.init) }
                        .disabled(isWorking)
                        .accessibilityIdentifier(TrainIdentifiers.sessionEdit)
                }
            }
        }
        .sheet(item: $correction) { draft in
            NavigationStack {
                SessionCorrectionView(correction: draft.correction, blocks: model.correctableBlocks, onSave: save)
            }
        }
        .pulseAnnounceError(errorMessage ?? model.errorMessage)
        .task { await model.load() }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text2)
            .padding(PulseMetrics.spacing)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(_ session: WorkoutSession) -> some View {
        List {
            if let failure = errorMessage {
                Section {
                    Text(failure)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
            summary(session)
            if !model.muscleLevels.isEmpty {
                muscles
            }
            if let note = session.note, !note.isEmpty {
                Section {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text)
                } header: {
                    Text(String(localized: "Note", bundle: .module))
                }
                .listRowBackground(PulsePalette.surface)
            }
            if let photos = model.photos {
                photosSection(photos)
            }
            ForEach(model.blocks) { block in
                SessionBlockSection(block: block)
            }
            actions
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Sections

    private func summary(_ session: WorkoutSession) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(model.dateText)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                    if session.source == .hevy {
                        Badge(text: String(localized: "Hevy", bundle: .module), color: PulsePalette.text2)
                    }
                    if session.status == .abandoned {
                        Badge(text: String(localized: "Abandonnée", bundle: .module), color: PulsePalette.warn)
                    }
                }
                Text(model.summaryText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                if let goals = model.goalsText {
                    Label(goals, systemImage: "target")
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
                if let heartRate = model.heartRateText {
                    Label(heartRate, systemImage: "heart.fill")
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .accessibilityLabel(model.heartRateSpokenText ?? heartRate)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.headerSpokenText)
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// La section Photos, après la note : sa propre carte, sans le fond d'une ligne de liste.
    private func photosSection(_ photos: SessionPhotosModel) -> some View {
        Section {
            SessionPhotosSection(model: photos)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    private var muscles: some View {
        Section {
            MuscleMapView(levels: model.muscleLevels,
                          label: model.musclesSpokenText, height: 220)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        } header: {
            Text(String(localized: "Muscles travaillés", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var actions: some View {
        Section {
            Button { Task { await saveAsRoutine() } } label: {
                Label(String(localized: "Enregistrer comme routine", bundle: .module), systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .disabled(!model.canSaveAsRoutine || isWorking)
            .accessibilityHint(String(localized: "Ajoute les exercices de cette séance à ton programme", bundle: .module))
            .accessibilityIdentifier(TrainIdentifiers.sessionSaveAsRoutine)
            Button(role: .destructive) { confirmsDeletion = true } label: {
                Label(String(localized: "Supprimer", bundle: .module), systemImage: "trash")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .disabled(isWorking)
            .accessibilityIdentifier(TrainIdentifiers.sessionDelete)
        }
        .listRowBackground(PulsePalette.surface)
    }

    // MARK: - Actions

    private func saveAsRoutine() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let saved = try await model.saveAsRoutine()
            errorMessage = nil
            onRoutineSaved(saved.programID, saved.dayID)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer cette routine.", bundle: .module)
        }
    }

    /// Un échec reste dans la feuille de correction, qui l'affiche et reste ouverte : rien ne s'écrit derrière elle.
    private func save(_ correction: SessionCorrection) async -> Bool {
        do {
            try await model.save(correction)
            errorMessage = nil
            return true
        } catch {
            return false
        }
    }

    private func delete() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await model.delete()
            dismiss()
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu supprimer cette séance.", bundle: .module)
        }
    }
}

/// La correction ouverte dans la feuille « Modifier ».
private struct CorrectionDraft: Identifiable {
    let id = UUID()
    let correction: SessionCorrection
}
