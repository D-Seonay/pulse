#if DEBUG
import Foundation
import PulseContent
import PulseDomain
import PulseServices
import SwiftUI

/// The preview fakes: an in-memory « Séance » tab, on a fixed clock (November 2026).
@MainActor
enum TrainPreviewSupport {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    static func date(day: Int, hour: Int) -> Date {
        let components = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 11, day: day, hour: hour)
        return components.date ?? Date(timeIntervalSinceReferenceDate: 0)
    }

    /// A model ready to refresh: profile and program `templateID` already saved (`nil`: no program),
    /// and a score for today of category `category` if there is one.
    static func model(now: Date, templateID: String? = "ppl-3", category: RecoveryCategory? = nil,
                      sessionRunning: Bool = false) async -> TrainModel {
        let library = ContentLibrary.bundled
        let profiles = InMemoryProfileRepository()
        let programs = InMemoryProgramRepository()
        let recovery = InMemoryRecoveryRepository(calendar: calendar)
        var profile = UserProfile(firstName: "Mathéo", onboardingCompletedAt: now, createdAt: now, updatedAt: now)
        if let template = templateID.flatMap({ library.programTemplate(id: $0) }) {
            let program = ProgramAdopter(library: library).adopt(
                template, equipment: .fullGym, painAreas: [], restWeekdays: [], now: now)
            try? await programs.save(program)
            profile.activeProgramID = program.id
        }
        try? await profiles.save(profile)
        if let category {
            try? await recovery.save(DailyRecovery(day: calendar.startOfDay(for: now), score: 60, category: category,
                                                   isEstimated: false, calibration: .ready, createdAt: now, updatedAt: now))
        }
        let preview = environment(profiles: profiles, programs: programs, recovery: recovery, now: now)
        let model = TrainModel(environment: preview)
        if sessionRunning {
            _ = try? await preview.activeSession.start(model.freeLaunch())
        }
        return model
    }

    static func environment(profiles: any ProfileRepository, programs: any ProgramRepository,
                            recovery: any RecoveryRepository, now: Date) -> TrainEnvironment {
        let library = ContentLibrary.bundled
        let workouts = InMemoryWorkoutRepository()
        let userExercises = InMemoryUserExerciseRepository()
        let personalRecords = InMemoryPersonalRecordRepository()
        let clock: @Sendable () -> Date = { now }
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises,
                                     library: library, now: clock)
        let importer = HevyImporter(workouts: workouts, userExercises: userExercises, records: records,
                                    mappings: InMemoryHevyMappingStore(), library: library, calendar: calendar, now: clock)
        let exerciseSettings = InMemoryExerciseSettingsRepository()
        let activeSession = ActiveSessionService(
            store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: exerciseSettings,
            userExercises: userExercises, records: records, library: library, restNotifier: StubRestTimerNotifier(),
            activity: StubSessionActivityController(), calendar: calendar, now: clock)
        return TrainEnvironment(
            profiles: profiles, programs: programs, recovery: recovery, workouts: workouts, userExercises: userExercises,
            exerciseSettings: exerciseSettings, personalRecords: personalRecords, records: records,
            importer: importer, library: library, activeSession: activeSession, calendar: calendar, now: clock)
    }
}

/// Prepares the preview model then shows the tab, which refreshes when it appears.
struct TrainPreviewHost: View {
    let now: Date
    var templateID: String? = "ppl-3"
    var category: RecoveryCategory?
    var sessionRunning = false
    @State private var model: TrainModel?

    var body: some View {
        Group {
            if let model {
                TrainView(model: model, onOpenToday: {}, onStartSession: { _ in }, onResumeSession: {},
                          onEnterPastSession: { _ in })
            } else {
                ProgressView()
            }
        }
        .task {
            model = await TrainPreviewSupport.model(now: now, templateID: templateID, category: category,
                                                    sessionRunning: sessionRunning)
        }
        .preferredColorScheme(.light)
    }
}

#Preview("Monday Push, adjusted") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9), category: .moderateFatigue)
}

#Preview("Monday Push, no score") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9))
}

#Preview("Rest day") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 3, hour: 9))
}

#Preview("Running and strength") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9), templateID: "runner-strength")
}

#Preview("Session in progress") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9), sessionRunning: true)
}

#Preview("No program") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9), templateID: nil)
}

#Preview("Monday Push, adjusted, accessibility XL") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9), category: .moderateFatigue)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Session in progress, accessibility XL") {
    TrainPreviewHost(now: TrainPreviewSupport.date(day: 2, hour: 9), sessionRunning: true)
        .dynamicTypeSize(.accessibility3)
}
#endif
