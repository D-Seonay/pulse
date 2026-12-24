#if DEBUG
import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI
import TrainFeature

/// The preview fakes: a real in-memory session (bench press, dips and pec deck in a superset, plank) on a bench press
/// history, so that the proposed values, « Dernière fois » and the rest are those of the app.
@MainActor
enum LivePreviewSupport {
    enum Scenario {
        /// Nothing validated.
        case fresh
        /// Two sets validated: the rest is running.
        case resting
        /// The keypad on the load of the second set.
        case keypad
        /// Two sets validated, the rest timer full screen.
        case restFullScreen
        /// A session from yesterday entered after the fact, first set checked: the date and the entered duration, no rest.
        case past
    }

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    private static let bench = ExerciseReference.content(id: "bench-press-barbell")

    static let launch = SessionLaunch(
        title: "Pectoraux et triceps",
        day: RoutineDay(order: 0, name: "Pectoraux et triceps", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: bench, sets: 3, repsMin: 8, repsMax: 12, targetRPE: 7.5, restSeconds: 165),
            RoutineExercise(order: 1, exercise: .content(id: "dips"), sets: 2, repsMin: 8, repsMax: 12, targetRPE: 8,
                            restSeconds: 90, supersetGroup: 1),
            RoutineExercise(order: 2, exercise: .content(id: "pec-deck-machine"), sets: 2, repsMin: 10, repsMax: 15,
                            targetRPE: 8, restSeconds: 60, supersetGroup: 1),
            RoutineExercise(order: 3, exercise: .content(id: "plank"), sets: 2, repsMin: 30, repsMax: 45, targetRPE: 8,
                            restSeconds: 60)
        ]),
        policy: ProgressionPolicy(allowsIncrease: true))

    /// The model of a started session. The clock is the wall clock: the preview's rest must really run.
    static func model(_ scenario: Scenario) async -> LiveSessionModel? {
        let environment = await environment()
        var started = launch
        if scenario == .past {
            let start = Date(timeIntervalSinceNow: -26 * 3_600)
            started.past = DateInterval(start: start, duration: 65 * 60)
        }
        guard let session = try? await environment.service.start(started) else { return nil }
        let model = LiveSessionModel(session: session, environment: environment)
        await apply(scenario, to: model)
        return model
    }

    /// A service on in-memory repositories, with the bench press history.
    static func environment() async -> LiveSessionEnvironment {
        let clock: @Sendable () -> Date = { Date() }
        let library = ContentLibrary.bundled
        let workouts = InMemoryWorkoutRepository()
        let profiles = InMemoryProfileRepository()
        let userExercises = InMemoryUserExerciseRepository()
        let personalRecords = InMemoryPersonalRecordRepository()
        let settings = InMemoryExerciseSettingsRepository()
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises,
                                     library: library, now: clock)
        let service = ActiveSessionService(
            store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: settings,
            userExercises: userExercises, records: records, library: library, restNotifier: StubRestTimerNotifier(),
            activity: StubSessionActivityController(), calendar: calendar, now: clock)
        let importer = HevyImporter(workouts: workouts, userExercises: userExercises, records: records,
                                    mappings: InMemoryHevyMappingStore(), library: library, calendar: calendar, now: clock)
        let train = TrainEnvironment(
            profiles: profiles, programs: InMemoryProgramRepository(), recovery: InMemoryRecoveryRepository(calendar: calendar),
            workouts: workouts, userExercises: userExercises, exerciseSettings: settings, personalRecords: personalRecords,
            records: records, importer: importer, library: library, activeSession: service, calendar: calendar,
            now: clock)
        await seedBenchHistory(into: workouts)
        return LiveSessionEnvironment(service: service, train: train, notifications: StubNotificationAuthorizer(granted: true),
                                      calendar: calendar, now: clock)
    }

    private static func apply(_ scenario: Scenario, to model: LiveSessionModel) async {
        switch scenario {
        case .fresh:
            break
        case .past:
            await model.tap(set: model.session.exercises[0].sets[0].id)
        case .resting:
            for set in model.session.exercises[0].sets.prefix(2) { await model.tap(set: set.id) }
        case .restFullScreen:
            for set in model.session.exercises[0].sets.prefix(2) { await model.tap(set: set.id) }
            model.openRestFullScreen()
        case .keypad:
            await model.tap(set: model.session.exercises[0].sets[0].id)
            let exercise = model.session.exercises[0]
            model.focus(KeypadField(exercise: exercise.id, set: exercise.sets[1].id, kind: .weight))
        }
    }

    /// Last week's bench press: 60 × 12, 70 × 5, 70 × 5.
    private static func seedBenchHistory(into workouts: InMemoryWorkoutRepository) async {
        let day = Date(timeIntervalSinceNow: -7 * 86_400)
        let sets = [(60.0, 12), (70.0, 5), (70.0, 5)].enumerated().map { index, entry in
            WorkoutSet(order: index, exercise: bench, exerciseName: "Développé couché", setType: .working,
                       actualWeightKg: entry.0, actualReps: entry.1)
        }
        try? await workouts.save(WorkoutSession(startedAt: day, kind: .strength, source: .pulse, status: .completed,
                                                title: "Push", sets: sets, createdAt: day, updatedAt: day))
    }
}

/// Prepares the preview session then shows the screen on it.
private struct LivePreviewHost: View {
    let scenario: LivePreviewSupport.Scenario
    @State private var model: LiveSessionModel?

    var body: some View {
        Group {
            if let model {
                LiveSessionView(model: model, onFinish: {}, onAbandon: {})
            } else {
                ProgressView()
            }
        }
        .task { model = await LivePreviewSupport.model(scenario) }
        .preferredColorScheme(.dark)
    }
}

#Preview("Séance neuve") {
    LivePreviewHost(scenario: .fresh)
}

#Preview("Repos en cours") {
    LivePreviewHost(scenario: .resting)
}

#Preview("Clavier sur la charge") {
    LivePreviewHost(scenario: .keypad)
}

#Preview("Séance passée") {
    LivePreviewHost(scenario: .past)
}

#Preview("Repos en plein écran") {
    LivePreviewHost(scenario: .restFullScreen)
}

#if os(iOS)
#Preview("Repos en plein écran, paysage", traits: .landscapeLeft) {
    LivePreviewHost(scenario: .restFullScreen)
}
#endif

#Preview("Repos en plein écran, accessibilité XL") {
    LivePreviewHost(scenario: .restFullScreen)
        .dynamicTypeSize(.accessibility3)
}

/// Prepares a fresh session then shows a sheet or a panel of the screen on it.
private struct LiveSheetPreviewHost<Content: View>: View {
    @ViewBuilder let content: (LiveSessionModel) -> Content
    @State private var model: LiveSessionModel?

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                ProgressView()
            }
        }
        .task { model = await LivePreviewSupport.model(.fresh) }
        .preferredColorScheme(.dark)
    }
}

#Preview("Accessibilité XL") {
    LivePreviewHost(scenario: .keypad)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Repos en cours, accessibilité XL") {
    LivePreviewHost(scenario: .resting)
        .dynamicTypeSize(.accessibility3)
}

#Preview("RPE, accessibilité XL") {
    // As in the screen: the pills stop at `accessibility1`.
    VStack {
        Spacer()
        RPEPicker(title: RPEPicker.title(exercise: "Développé couché", setIndex: 1),
                  spokenTitle: RPEPicker.spokenTitle(exercise: "Développé couché", setIndex: 1),
                  selection: 7.5, onSelect: { _ in }, onClose: {})
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
    .background(PulsePalette.liveBackground)
    .dynamicTypeSize(.accessibility3)
    .preferredColorScheme(.dark)
}

#Preview("Disques, accessibilité XL") {
    LiveSheetPreviewHost { model in
        PlateCalculatorSheet(model: model, exerciseID: model.session.exercises[0].id)
    }
    .dynamicTypeSize(.accessibility3)
}

#Preview("Remplacer, accessibilité XL") {
    LiveSheetPreviewHost { model in
        ReplaceExerciseSheet(model: model, exercise: model.session.exercises[0])
    }
    .dynamicTypeSize(.accessibility3)
}
#endif
