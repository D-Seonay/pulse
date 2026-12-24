import Charts
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The Weight screen (spec M7 §14), pushed from the Profile page: the trend and the 90-day curve, the latest body fat,
/// « Ajouter une pesée » and the year's measurements with their source. A manual entry is edited by tapping and deleted by
/// swiping, after confirmation (issue #330); an Apple Health measurement has neither.
struct WeightScreen: View {
    @State private var model: WeightModel
    /// The weigh-ins as the Profile page has just reloaded them: when they change (an Apple Health weigh-in read on returning to
    /// the foreground), the screen reloads too.
    private let profileBody: BodyOverview?
    @Environment(\.scenePhase) private var scenePhase
    /// The weigh-in whose deletion awaits confirmation: it is not undone.
    @State private var deleting: BodyMeasurement?

    /// `onChanged` fires after each write: the Profile page reloads.
    init(environment: ProfileEnvironment, profileBody: BodyOverview? = nil, onChanged: @escaping @MainActor () async -> Void) {
        _model = State(initialValue: WeightModel(environment: environment, onChanged: onChanged))
        self.profileBody = profileBody
    }

    var body: some View {
        @Bindable var model = model
        List {
            if let message = model.errorMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(PulsePalette.surface)
            }
            if let overview = model.overview {
                if overview.measurements.isEmpty {
                    emptyState
                    goalSection(overview)
                } else {
                    trendSection(overview)
                    addButton
                    goalSection(overview)
                    measurementsSection(overview)
                }
            } else if !model.hasLoaded {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .accessibilityLabel(String(localized: "Chargement des pesées", bundle: .module))
                    .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .refreshable { await model.load() }
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(String(localized: "Poids", bundle: .module))
        .pulseInlineTitle()
        .sheet(item: $model.editor, onDismiss: model.editorDismissed) { _ in
            NavigationStack {
                WeighInSheet(model: model)
            }
        }
        .confirmationDialog(String(localized: "Supprimer cette pesée ?", bundle: .module), isPresented: isConfirmingDeletion,
                            titleVisibility: .visible, presenting: deleting) { measurement in
            Button(String(localized: "Supprimer", bundle: .module), role: .destructive) {
                Task { await model.delete(measurement) }
            }
        } message: { _ in
            Text(String(localized: "Elle est retirée de Pulse. Ça ne se défait pas.", bundle: .module))
        }
        .task { await model.load() }
        // The screen left open: on returning to the foreground it reloads the weigh-ins (#208), then once more when the day run has
        // finished reading Apple Health and the Profile page has reloaded.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, model.hasLoaded { Task { await model.load() } }
        }
        .onChange(of: profileBody) {
            if model.hasLoaded { Task { await model.load() } }
        }
    }

    private var calendar: Calendar { model.environment.calendar }

    private var isConfirmingDeletion: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    // MARK: Trend

    private func trendSection(_ overview: BodyOverview) -> some View {
        let trend = overview.trend
        let today = model.environment.now()
        return Section {
            VStack(alignment: .leading, spacing: 12) {
                if let current = trend.current {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ProfileText.weight(current))
                            .font(PulseFont.value(.largeTitle))
                            .foregroundStyle(PulsePalette.text)
                        Text(ProfileText.trendCaption(trend, calendar: calendar, today: today))
                            .font(.caption)
                            .foregroundStyle(PulsePalette.text2)
                        if let change = trend.change30Days {
                            Text(ProfileText.weightChange(change))
                                .font(.subheadline)
                                .foregroundStyle(PulsePalette.text)
                                .padding(.top, 4)
                        }
                        if let goal = ProfileText.goalLine(target: overview.targetWeightKg, current: current) {
                            Text(goal)
                                .font(.subheadline)
                                .foregroundStyle(PulsePalette.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([ProfileText.weightTrendSpoken(trend, calendar: calendar, today: today),
                                         ProfileText.goalLineSpoken(target: overview.targetWeightKg, current: current)]
                        .compactMap { $0 }.joined(separator: ", "))
                } else {
                    ProfileEmptyNote(heading: String(localized: "Pas encore de pesée", bundle: .module),
                                     reason: String(localized: "seule la masse grasse a été mesurée", bundle: .module))
                }
                if let fat = trend.latestBodyFat {
                    Text(String(localized: "Masse grasse \(ProfileText.bodyFat(fat, calendar: calendar, today: today))",
                                bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityLabel(ProfileText.bodyFatLineSpoken(trend, calendar: calendar, today: today) ?? "")
                }
                // With no weighed day, the note above is enough: no second note in place of the curve.
                if !trend.days.isEmpty {
                    WeightChart(trend: trend, targetWeightKg: overview.targetWeightKg, calendar: calendar, today: today)
                }
            }
            .padding(.vertical, 8)
        }
        .listRowBackground(PulsePalette.surface)
    }

    private var addButton: some View {
        Section {
            Button(String(localized: "Ajouter une pesée", bundle: .module), action: model.startNew)
                .buttonStyle(PrimaryButtonStyle())
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
    }

    // MARK: Goal

    /// The target weight, in the app's unit: it is written on submit or when the field loses focus, and an emptied field removes
    /// the goal. The curve shows it dashed.
    private func goalSection(_ overview: BodyOverview) -> some View {
        let units = PulseUnits.current
        return Section {
            SettingsTextField(title: String(localized: "Poids visé", bundle: .module),
                              spokenTitle: ProfileText.goalFieldLabel(units: units),
                              prompt: String(localized: "Aucun", bundle: .module),
                              stored: ProfileText.goalFieldText(overview.targetWeightKg, units: units),
                              unit: units.weightSymbol, isNumeric: true) { [model] text in
                await model.commitTarget(text)
            }
        } header: {
            Text(String(localized: "Objectif", bundle: .module))
        } footer: {
            Text(String(localized: "La courbe le montre en pointillés. Vide le champ pour retirer l'objectif.", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    // MARK: Measurements

    private func measurementsSection(_ overview: BodyOverview) -> some View {
        let today = model.environment.now()
        return Section {
            ForEach(overview.measurements) { measurement in
                let row = MeasurementRow(measurement: measurement, calendar: calendar, today: today)
                if measurement.source == .manual {
                    Button { model.edit(measurement) } label: { row }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                deleting = measurement
                            } label: {
                                Label(String(localized: "Supprimer", bundle: .module), systemImage: "trash")
                            }
                        }
                        .accessibilityHint(String(localized: "Touche pour modifier la pesée", bundle: .module))
                } else {
                    row
                }
            }
        } header: {
            Text(String(localized: "Mesures", bundle: .module))
        } footer: {
            if !overview.hasAppleHealthData {
                Text(Self.healthHint)
            }
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// With no measurement read, HealthKit does not say whether reading is denied: the screen points to Health (spec M7 §14).
    static var healthHint: String {
        String(localized: "Aucune pesée dans Apple Santé. Vérifie l'accès de Pulse dans Santé → Partage.", bundle: .module)
    }

    // MARK: Empty state

    private var emptyState: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                IconChip(systemName: "scalemass", size: 44)
                Text(String(localized: "Pas encore de pesée", bundle: .module))
                    .font(PulseFont.title(.title3, weight: .semibold))
                    .foregroundStyle(PulsePalette.text)
                Text(Self.healthHint)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                Button(String(localized: "Ajouter une pesée", bundle: .module), action: model.startNew)
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.vertical, 8)
        }
        .listRowBackground(PulsePalette.surface)
    }
}

/// A measurement: its value (« 78,4 kg », « 17,5 % de masse grasse »), its date and its source.
private struct MeasurementRow: View {
    let measurement: BodyMeasurement
    let calendar: Calendar
    let today: Date
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The value, the date and the source on one line; at accessibility sizes, one under the other.
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(ProfileText.measurement(measurement))
                    .font(PulseFont.value(.headline))
                    .foregroundStyle(PulsePalette.text)
                Text(ProfileText.shortDate(measurement.date, calendar: calendar, today: today))
                    .font(.caption)
                    .foregroundStyle(PulsePalette.text2)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
            Text(ProfileText.source(measurement.source))
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ProfileText.measurementSpoken(measurement, calendar: calendar, today: today))
    }
}

#if DEBUG
/// Prepares the preview environment (with two manual entries on top of the Apple Health weigh-ins) then pushes the screen.
private struct WeightPreviewHost: View {
    var withHistory = true
    @State private var environment: ProfileEnvironment?

    var body: some View {
        NavigationStack {
            if let environment {
                WeightScreen(environment: environment) {}
            } else {
                ProgressView()
            }
        }
        .task {
            let environment = await ProfilePreviewSupport.environment(withHistory: withHistory)
            if withHistory {
                try? await environment.body.addManual(weightKg: 77.9, date: ProfilePreviewSupport.day(-1, hour: 7))
                try? await environment.body.addManual(weightKg: 78.2, date: ProfilePreviewSupport.day(0, hour: 7))
            }
            self.environment = environment
        }
        .preferredColorScheme(.light)
    }
}

/// The weigh-in sheet opened on a new weigh-in.
private struct WeighInPreviewHost: View {
    @State private var model: WeightModel?

    var body: some View {
        NavigationStack {
            if let model {
                WeighInSheet(model: model)
            } else {
                ProgressView()
            }
        }
        .task {
            let model = WeightModel(environment: await ProfilePreviewSupport.environment(withHistory: false)) {}
            model.startNew()
            self.model = model
        }
        .preferredColorScheme(.light)
    }
}

#Preview("Poids") {
    WeightPreviewHost()
}

#Preview("Poids, très grand texte") {
    WeightPreviewHost()
        .dynamicTypeSize(.accessibility3)
}

#Preview("Nouvelle pesée, très grand texte") {
    WeighInPreviewHost()
        .dynamicTypeSize(.accessibility3)
}

#Preview("Poids, sans mesure") {
    WeightPreviewHost(withHistory: false)
}

#Preview("Nouvelle pesée") {
    WeighInPreviewHost()
}
#endif
