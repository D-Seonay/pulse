import PhotosFeature
import PulseDesignSystem
import PulseDomain
import RunFeature
import SwiftUI

/// The detail of a run or a ride read from Apple Health (spec M6 §7): measures, editable RPE and note. A Pulse run
/// adds the « Tracé » section: the route map, the times per kilometer and the GPX export. As long as a correction is
/// not saved, the back button gives way to « Annuler », which asks for confirmation before discarding.
struct ActivityDetailView: View {
    @State private var model: ActivityDetailModel
    @State private var confirmsDiscard = false
    @State private var confirmsDelete = false
    @State private var deleteFailed = false
    @Environment(\.dismiss) private var dismiss
    private static let rpeValues: [Double] = stride(from: 1.0, through: 10.0, by: 0.5).map { $0 }

    init(model: ActivityDetailModel) {
        _model = State(initialValue: model)
    }

    /// The route map, the pace of each effort of a guided interval session, then the times per kilometer; each one only appears
    /// if there is something to show.
    private func routeSection(_ track: RunTrack) -> some View {
        Section {
            if !track.points.isEmpty {
                RunRouteMap(points: track.points, distanceMeters: model.session?.distanceMeters)
                    .frame(height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous))
                    .listRowInsets(EdgeInsets())
            }
            if !track.intervalEfforts.isEmpty {
                RunIntervalEffortsList(efforts: track.intervalEfforts)
            }
            if !track.splits.isEmpty {
                RunSplitsList(splits: track.splits)
            }
            if let url = model.gpxFileURL {
                ShareLink(item: url) {
                    Label(String(localized: "Exporter en GPX", bundle: .module), systemImage: "square.and.arrow.up")
                        .foregroundStyle(PulsePalette.text)
                }
                .frame(minHeight: 44)
                .accessibilityHint(String(localized: "Ouvre la feuille de partage avec le fichier du parcours.", bundle: .module))
            }
        } header: {
            Text(String(localized: "Tracé", bundle: .module))
        } footer: {
            if model.gpxFileURL != nil {
                Text(String(localized: "Le fichier GPX contient la position de chaque point du parcours. Tu choisis où il va.",
                            bundle: .module))
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    var body: some View {
        @Bindable var model = model
        List {
            if let message = model.errorMessage {
                Section {
                    Text(message).font(.footnote).foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if model.session != nil {
                Section {
                    ActivityMetricsHeader(dateText: model.dateText, metrics: model.metrics)
                }
                .listRowBackground(PulsePalette.surface)
                if let track = model.routeTrack {
                    routeSection(track)
                }
                Section {
                    Picker(String(localized: "Effort ressenti, de 1 à 10", bundle: .module), selection: $model.rpe) {
                        Text(String(localized: "—", bundle: .module))
                            .accessibilityLabel(String(localized: "Non renseigné", bundle: .module))
                            .tag(Double?.none)
                        ForEach(Self.rpeValues, id: \.self) { rpe in
                            Text(PulseFormat.decimal(rpe, maxFractionDigits: 1)).tag(Double?.some(rpe))
                        }
                    }
                    TextField(String(localized: "Note", bundle: .module), text: $model.note, axis: .vertical)
                        .lineLimit(2...6)
                } header: {
                    Text(String(localized: "Ressenti", bundle: .module))
                } footer: {
                    Text(String(localized: "L'effort ressenti remplace l'effort estimé dans ta charge d'entraînement.", bundle: .module))
                }
                .listRowBackground(PulsePalette.surface)
                if let photos = model.photos {
                    Section {
                        SessionPhotosSection(model: photos)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
                if model.isDeletable {
                    Section {
                        Button(String(localized: "Supprimer l'activité", bundle: .module), role: .destructive) {
                            confirmsDelete = true
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier(PlanningIdentifiers.activityDelete)
                    } footer: {
                        if deleteFailed {
                            Text(String(localized: "Pulse n'a pas pu supprimer cette activité.", bundle: .module))
                                .foregroundStyle(PulsePalette.bad)
                        }
                    }
                    .listRowBackground(PulsePalette.surface)
                }
                Section {
                    EmptyView()
                } footer: {
                    Text(model.originText)
                }
            } else if model.hasLoaded, model.errorMessage == nil {
                Text(String(localized: "Cet entraînement est introuvable. Il a peut-être été supprimé d'Apple Santé.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(model.title)
        .pulseInlineTitle()
        .pulseAnnounceError(model.errorMessage)
        // The back button, and its gesture, would discard the RPE and the note without saying anything.
        .navigationBarBackButtonHidden(model.hasChanges)
        .toolbar {
            if model.hasChanges {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler", bundle: .module)) { confirmsDiscard = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer", bundle: .module)) { Task { await model.save() } }
                }
            }
        }
        .confirmationDialog(String(localized: "Abandonner les modifications ?", bundle: .module), isPresented: $confirmsDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { dismiss() }
            Button(String(localized: "Continuer à modifier", bundle: .module), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "Supprimer cette activité ?", bundle: .module), isPresented: $confirmsDelete,
                            titleVisibility: .visible) {
            Button(String(localized: "Supprimer", bundle: .module), role: .destructive) { Task { await delete() } }
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "Elle ne comptera plus dans ta charge d'entraînement.", bundle: .module))
        }
        .task { await model.load() }
        // A sheet (share, photos) does not make the detail disappear: only going back, or a pushed screen, removes the file.
        .onDisappear { model.discardGPXFile() }
    }
}

extension ActivityDetailView {
    /// A failure stays on the screen, which says so; a success goes back.
    private func delete() async {
        do {
            deleteFailed = false
            try await model.delete()
            dismiss()
        } catch {
            deleteFailed = true
        }
    }
}

/// The top of the detail: the date, the first measure (the distance, else the duration) in large type, then the other measures
/// as small tiles, three to a row (two, then one, at accessibility sizes).
private struct ActivityMetricsHeader: View {
    let dateText: String
    let metrics: [ActivityMetric]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(dateText)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
            if let hero = metrics.first {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hero.label)
                        .pulseEyebrow()
                    Text(hero.value)
                        .font(PulseFont.value(.largeTitle))
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(hero.label)
                .accessibilityValue(hero.spokenValue)
            }
            let others = Array(metrics.dropFirst())
            if !others.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: columns),
                          alignment: .leading, spacing: 8) {
                    ForEach(others, id: \.label) { metric in
                        tile(metric)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var columns: Int {
        typeSize.isAccessibilitySize ? (typeSize >= .accessibility3 ? 1 : 2) : 3
    }

    private func tile(_ metric: ActivityMetric) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(metric.label)
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
                .lineLimit(2)
            Text(metric.value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(PulsePalette.surface2, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(metric.label)
        .accessibilityValue(metric.spokenValue)
    }
}
