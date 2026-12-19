import PhotosFeature
import PulseDesignSystem
import PulseDomain
import RunFeature
import SwiftUI

/// Le détail d'une course ou d'un vélo lu d'Apple Santé (spec M6 §7) : mesures, RPE et note modifiables. Une course Pulse
/// ajoute la section « Tracé » : la carte du parcours, les temps par kilomètre et l'export GPX. Tant qu'une correction n'est
/// pas enregistrée, le retour cède la place à « Annuler », qui demande confirmation avant d'abandonner.
struct ActivityDetailView: View {
    @State private var model: ActivityDetailModel
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var dismiss
    private static let rpeValues: [Double] = stride(from: 1.0, through: 10.0, by: 0.5).map { $0 }

    init(model: ActivityDetailModel) {
        _model = State(initialValue: model)
    }

    /// La carte du tracé, l'allure de chaque effort d'un fractionné guidé, puis les temps par kilomètre ; chacun n'apparaît que
    /// s'il y a de quoi le montrer.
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
                Section {
                    EmptyView()
                } footer: {
                    Text(model.session?.source == .pulse
                        ? String(localized: "Cette course a été enregistrée avec Pulse.", bundle: .module)
                        : String(localized: "Cet entraînement vient d'Apple Santé. Pour le supprimer, supprime-le dans l'app Santé.",
                                 bundle: .module))
                }
            } else if model.hasLoaded {
                Text(String(localized: "Cet entraînement est introuvable. Il a peut-être été supprimé d'Apple Santé.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .listRowBackground(PulsePalette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(model.session?.title ?? String(localized: "Course", bundle: .module))
        .pulseInlineTitle()
        .pulseAnnounceError(model.errorMessage)
        // Le retour, et son geste, abandonneraient le RPE et la note sans rien dire.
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
        .task { await model.load() }
        // Une feuille (partage, photos) ne fait pas disparaître le détail : seul le retour, ou un écran poussé, retire le fichier.
        .onDisappear { model.discardGPXFile() }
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
