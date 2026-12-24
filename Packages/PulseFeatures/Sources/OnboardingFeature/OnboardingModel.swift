import CheckInFeature
import Foundation
import Observation
import PulseDomain
import PulseServices

/// What the calibration screen shows: nothing yet, the read in progress, the score of the day or the check-in to do.
public enum CalibrationPhase: Equatable {
    case idle
    case reading(progress: Double)
    case scored(DailyRecovery, BaselineSummary)
    case needsCheckIn(missing: [Factor], baseline: BaselineSummary)
}

/// The first-launch flow, resumable: each transition saves the profile draft and the step reached.
@MainActor
@Observable
public final class OnboardingModel {
    public internal(set) var step: OnboardingStep = .welcome
    /// True when the last move went back a step: the next screen then slides in from the leading edge.
    public private(set) var movedBack = false
    /// The profile draft, saved at each step; it becomes the final profile at `finish()`.
    public var profile: UserProfile
    public private(set) var recommendedTemplateID: String?
    public var selectedTemplateID: String?
    /// « Je construis le mien »: no program is adopted.
    public var choseCustomProgram = false
    public var notifyWhenScoreReady = true
    /// True when iOS refused notifications at `finish()`: the screen says so instead of passing the refusal over in silence, and the
    /// next tap finishes without asking again.
    public internal(set) var notificationsDeclined = false
    public internal(set) var calibration: CalibrationPhase = .idle
    /// What the adopted program plans today, known once the score is computed; `nil` before, and after a return.
    public internal(set) var todayPlan: PlannedDay?
    public let checkIn = CheckInForm()
    public private(set) var isFinished = false
    public internal(set) var errorMessage: String?
    /// False until `start()` has restored the draft and the step: before, no action must write the profile.
    public private(set) var hasStarted = false

    @ObservationIgnored let environment: OnboardingEnvironment
    /// Copies templates into programs; kept because the proposal is recomputed at every gesture on the slider.
    @ObservationIgnored let adopter: ProgramAdopter
    /// Apple Health skipped: the calibration goes straight through the check-in.
    @ObservationIgnored var healthSkipped = false
    /// Number of the current calibration: a stale read (going back, new read) writes nothing anymore.
    @ObservationIgnored var calibrationGeneration = 0
    /// True while the check-in is being saved: observed, the check-in button stays inactive.
    var isSubmittingCheckIn = false
    /// Values from Apple Health placed in the draft and not yet validated at the profile step: the form shows them,
    /// but they are neither saved nor synced before `continueFromProfile()`.
    @ObservationIgnored var unvalidatedHints: HealthProfileHints?

    public init(environment: OnboardingEnvironment) {
        self.environment = environment
        adopter = ProgramAdopter(library: environment.library)
        // A new draft takes the weight unit of the region and its equipment (issue #195); `start()` replaces it with the
        // draft already saved, which keeps its own.
        var draft = UserProfile(createdAt: environment.now())
        WeightUnitDefaults.applyRegionDefaults(to: &draft, measurementSystem: environment.measurementSystem)
        profile = draft
    }

    // MARK: - Resume

    public func start() async {
        defer { hasStarted = true }
        let stored = try? await environment.profiles.load()
        if let stored, stored.onboardingCompletedAt != nil {
            // The retained profile replaces the new draft: the root reads its weight unit, not that of the region.
            profile = stored
            isFinished = true
            return
        }
        if let stored {
            profile = stored
        }
        step = environment.stepStore.load() ?? .welcome
        environment.analytics.track(.onboardingScreen(step.analyticsName))
        if step == .profile, let hints = try? await environment.health.profileHints() {
            // The Apple Health proposals were not saved: they are read again on resume.
            prefill(from: hints)
        }
        if step.rawValue >= OnboardingStep.program.rawValue {
            await restoreProgramSelection()
        }
    }

    /// True if a completed profile appeared from iCloud: the draft and its program are then discarded, and `profile`
    /// becomes the restored profile (its weight unit is the one the app applies, not that of the draft).
    public func checkForRestoredProfile() async -> Bool {
        guard let restored = try? await environment.profiles.load(),
              restored.onboardingCompletedAt != nil, restored.id != profile.id else { return false }
        if let programID = profile.activeProgramID, programID != restored.activeProgramID {
            try? await environment.programs.delete(id: programID)
        }
        try? await environment.profiles.delete(id: profile.id)
        environment.stepStore.clear()
        profile = restored
        isFinished = true
        environment.analytics.track(.onboardingRestored)
        return true
    }

    // MARK: - Steps

    public func begin() async {
        guard hasStarted else { return }
        errorMessage = nil
        environment.analytics.track(.onboardingStarted)
        await advance(to: .health)
    }

    public func allowHealth() async {
        errorMessage = nil
        healthSkipped = false
        var hints: HealthProfileHints?
        do {
            try await environment.health.requestAuthorization()
            // The request is made: iOS now lists Pulse in Settings › Health, whatever the person answered.
            environment.once.record(.healthAccessRequest)
            environment.analytics.track(.healthPermission(.requested, source: .onboarding))
            hints = try? await environment.health.profileHints()
        } catch {
            environment.analytics.track(.healthPermission(.failed, source: .onboarding))
            errorMessage = String(localized: "Pulse n'a pas pu accéder à Apple Santé. Tu peux continuer sans.", bundle: .module)
        }
        // The draft is saved before receiving the proposals: they stay in memory until validation.
        guard await advance(to: .profile) else { return }
        if let hints {
            prefill(from: hints)
        }
    }

    public func skipHealth() async {
        errorMessage = nil
        healthSkipped = true
        environment.analytics.track(.healthPermission(.skipped, source: .onboarding))
        await advance(to: .profile)
    }

    /// Chooses the optional strength training age, dated now: the projected trend counts from it, and the
    /// strength level (so the proposed increments) is derived from it. Without it, the profile level stays what it was.
    public func setTrainingAge(_ age: TrainingAge?) {
        profile.setTrainingAge(age, at: environment.now())
    }

    /// No effect while the height or the weight is out of bounds (`canContinueFromProfile`): the field says which.
    public func continueFromProfile() async {
        errorMessage = nil
        guard canContinueFromProfile else { return }
        let increments = profile.strengthLevel.defaultIncrementsKg(in: profile.weightUnit)
        profile.upperIncrementKg = increments.upper
        profile.lowerIncrementKg = increments.lower
        // Validating the step counts as agreement for the values proposed by Apple Health: they go with the draft.
        unvalidatedHints = nil
        await advance(to: .goals)
    }

    public func continueFromGoals() async {
        errorMessage = nil
        await advance(to: .constraints)
    }

    /// Rests, equipment and pains validated: the recommendation is computed, the recommended template is chosen in advance.
    public func continueFromConstraints() async {
        errorMessage = nil
        recommendedTemplateID = recommendation()
        selectedTemplateID = recommendedTemplateID
        choseCustomProgram = false
        await advance(to: .program)
    }

    /// Adopts the chosen template (or none) in place of the program adopted earlier in this flow, then starts the calibration.
    /// If the draft does not save, nothing changes: we stay on the step, the previous program is kept.
    public func adoptProgram() async {
        errorMessage = nil
        let previous = profile.activeProgramID
        let adopted: UUID?
        do {
            adopted = try await adoptSelectedTemplate()
        } catch {
            errorMessage = Self.saveFailureMessage
            return
        }
        profile.activeProgramID = adopted
        // The step changes before the end of the save that follows: the read is already « en cours » so the view does not restart it.
        calibration = .reading(progress: 0)
        guard await advance(to: .calibration) else {
            calibration = .idle
            profile.activeProgramID = previous
            if let adopted {
                try? await environment.programs.delete(id: adopted)
            }
            return
        }
        if let previous, previous != adopted {
            do {
                try await environment.programs.delete(id: previous)
            } catch {
                errorMessage = Self.saveFailureMessage
            }
        }
        await calibrate()
    }

    /// Ends the flow. Notification requested but refused by iOS: the switch turns off and the screen stays, to say
    /// it can be enabled later in Settings; the next tap finishes without asking for it.
    public func finish() async {
        errorMessage = nil
        if notifyWhenScoreReady {
            guard await environment.notifications.requestAuthorization() else {
                notifyWhenScoreReady = false
                notificationsDeclined = true
                return
            }
        }
        profile.morningScoreNotification = notifyWhenScoreReady
        profile.onboardingCompletedAt = environment.now()
        guard await saveDraft() else {
            profile.onboardingCompletedAt = nil
            return
        }
        environment.stepStore.clear()
        isFinished = true
        environment.analytics.track(.onboardingCompleted(customProgram: profile.activeProgramID == nil,
                                                         morningNotification: notifyWhenScoreReady))
    }

    public func goBack() {
        errorMessage = nil
        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        if step == .calibration {
            calibration = .idle
            todayPlan = nil
            calibrationGeneration += 1
        }
        movedBack = true
        step = previous
        environment.stepStore.save(previous)
        environment.analytics.track(.onboardingScreen(previous.analyticsName))
    }

    // MARK: - Internal

    /// Saves the draft then the step. If the draft does not save, we stay on the current step.
    @discardableResult
    func advance(to next: OnboardingStep) async -> Bool {
        guard await saveDraft() else { return false }
        movedBack = false
        step = next
        environment.stepStore.save(next)
        environment.analytics.track(.onboardingScreen(next.analyticsName))
        environment.analytics.track(.onboardingStep(next.analyticsName))
        return true
    }

    /// The draft is the whole profile, alone during onboarding until `finish()`: it is still written by its `id` with `save`, not
    /// with `update`, which would apply to the profile of `load()`, that is a completed profile restored from iCloud in the meantime.
    func saveDraft() async -> Bool {
        profile.updatedAt = environment.now()
        do {
            try await environment.profiles.save(withoutUnvalidatedHints(profile))
            return true
        } catch {
            errorMessage = Self.saveFailureMessage
            return false
        }
    }

    static var saveFailureMessage: String {
        String(localized: "Pulse n'a pas pu enregistrer ta progression.", bundle: .module)
    }

    func recommendation() -> String? {
        TemplateRecommender.recommendedID(
            focus: profile.focus, daysPerWeek: profile.trainingDaysPerWeek, templates: environment.library.programTemplates)
    }

    /// Resume at `.program` or after: the recommendation comes from the draft, the selection from the program already adopted
    /// (otherwise from the recommendation). « Je construis le mien » is kept only once the calibration is reached with no program.
    private func restoreProgramSelection() async {
        recommendedTemplateID = recommendation()
        var adoptedTemplateID: String?
        if let programID = profile.activeProgramID {
            adoptedTemplateID = try? await environment.programs.program(id: programID)?.templateID
        }
        selectedTemplateID = adoptedTemplateID ?? recommendedTemplateID
        choseCustomProgram = step == .calibration && profile.activeProgramID == nil
    }

    /// Fills only the fields still empty; the sex only if it is `.unspecified`. Remembers what was filled,
    /// so as not to save it before the profile step is validated.
    private func prefill(from hints: HealthProfileHints) {
        var applied = unvalidatedHints ?? HealthProfileHints()
        if profile.sex == .unspecified, let sex = hints.sex {
            profile.sex = sex
            applied.sex = sex
        }
        if profile.birthDate == nil, let birthDate = hints.birthDate {
            profile.birthDate = birthDate
            applied.birthDate = birthDate
        }
        if profile.heightCm == nil, let heightCm = hints.heightCm {
            profile.heightCm = heightCm
            applied.heightCm = heightCm
        }
        if profile.weightKg == nil, let weightKg = hints.weightKg {
            profile.weightKg = weightKg
            applied.weightKg = weightKg
        }
        unvalidatedHints = applied
    }

    /// The draft as it can be saved: a field that still carries the value proposed by Apple Health, not validated,
    /// goes back to empty. A value changed by hand is kept.
    private func withoutUnvalidatedHints(_ draft: UserProfile) -> UserProfile {
        guard let hints = unvalidatedHints else { return draft }
        var saved = draft
        if let sex = hints.sex, saved.sex == sex { saved.sex = .unspecified }
        if let birthDate = hints.birthDate, saved.birthDate == birthDate { saved.birthDate = nil }
        if let heightCm = hints.heightCm, saved.heightCm == heightCm { saved.heightCm = nil }
        if let weightKg = hints.weightKg, saved.weightKg == weightKg { saved.weightKg = nil }
        return saved
    }

    /// Saves the adopted program and returns its id; `nil` for « Je construis le mien » or a template not found.
    private func adoptSelectedTemplate() async throws -> UUID? {
        guard !choseCustomProgram,
              let template = environment.library.programTemplates.first(where: { $0.id == selectedTemplateID }) else { return nil }
        let program = plannedProgram(for: template)
        try await environment.programs.save(program)
        return program.id
    }
}
