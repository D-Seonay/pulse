import Foundation
import PulseDomain
import PulseServices

extension OnboardingModel {
    /// Reads 60 days of Apple Health, computes the first score and the baseline; with no read or not enough data,
    /// the calibration goes through the check-in. Before 4:00 the day has not started: no score is computed, the check-in is asked.
    public func runCalibration() async {
        errorMessage = nil
        await calibrate()
    }

    /// Resuming onboarding at `.calibration`: `start()` only restores the step, the screen must restart the calibration.
    /// No effect outside the step, or if a calibration is already done or running (`calibrate()` leaves `.idle` without waiting).
    public func resumeCalibrationIfNeeded() async {
        guard step == .calibration, calibration == .idle else { return }
        await calibrate()
    }

    /// Like `runCalibration()`, without clearing the error message left by the previous step.
    /// A read that is no longer the last one started, or that `goBack()` canceled, changes nothing.
    func calibrate() async {
        calibrationGeneration += 1
        let generation = calibrationGeneration
        let now = environment.now()
        guard !healthSkipped else {
            calibration = .needsCheckIn(missing: Factor.allCases, baseline: baseline(of: [], at: now))
            return
        }
        calibration = .reading(progress: 0)
        let snapshot = await environment.nightHistory.refresh(now: now) { [weak self] progress in
            Task { @MainActor in self?.updateReading(progress, generation: generation) }
        }
        guard generation == calibrationGeneration else { return }
        let baseline = baseline(of: snapshot.nights, at: now)
        var phase = CalibrationPhase.needsCheckIn(missing: Factor.allCases, baseline: baseline)
        var failure: String?
        let plannedDay = await plannedDay(at: now)
        do {
            switch try await environment.scores.update(nights: snapshot.nights, plannedDay: plannedDay,
                                                       sleepGoalMinutes: SleepGoal.minutes(of: profile), now: now) {
            case .scored(let recovery):
                phase = .scored(recovery, baseline)
            case .needsCheckIn(let missing):
                phase = .needsCheckIn(missing: missing, baseline: baseline)
            case .beforeDayStart:
                break
            }
        } catch {
            failure = String(localized: "Pulse n'a pas pu calculer ton score pour le moment.", bundle: .module)
        }
        guard generation == calibrationGeneration else { return }
        if let failure {
            errorMessage = failure
        }
        todayPlan = plannedDay
        calibration = phase
    }

    /// Saves the completed check-in and shows the estimated score it produces. A second tap during the save is ignored.
    public func submitCheckIn() async {
        guard !isSubmittingCheckIn, let answers = checkIn.answers, case .needsCheckIn(_, let baseline) = calibration else { return }
        isSubmittingCheckIn = true
        defer { isSubmittingCheckIn = false }
        errorMessage = nil
        let generation = calibrationGeneration
        do {
            let now = environment.now()
            let plannedDay = await plannedDay(at: now)
            let recovery = try await environment.scores.saveCheckIn(answers, plannedDay: plannedDay, now: now)
            guard generation == calibrationGeneration else { return }
            todayPlan = plannedDay
            calibration = .scored(recovery, baseline)
        } catch {
            guard generation == calibrationGeneration else { return }
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer ton check-in.", bundle: .module)
        }
    }

    /// What the adopted program plans today, so that the first score already carries the adjustments of its session.
    /// `nil` when the program is unreadable: the score then keeps the adjustments already saved (spec M4 §20).
    private func plannedDay(at now: Date) async -> PlannedDay? {
        var program: Program?
        if let id = profile.activeProgramID {
            do {
                program = try await environment.programs.program(id: id)
            } catch {
                return nil
            }
        }
        return TodayPlanner.plan(program: program, on: now, calendar: environment.calendar)
    }

    private func baseline(of nights: [NightSample], at now: Date) -> BaselineSummary {
        BaselineSummary.make(nights: nights, day: now, calendar: environment.calendar)
    }

    /// Progress is taken into account only during the read it comes from: a late update must not overwrite anything.
    private func updateReading(_ progress: Double, generation: Int) {
        guard generation == calibrationGeneration, case .reading = calibration else { return }
        calibration = .reading(progress: progress)
    }
}
