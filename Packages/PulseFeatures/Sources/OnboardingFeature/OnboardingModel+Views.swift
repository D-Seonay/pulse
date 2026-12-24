import Foundation
import PulseDomain
import PulseServices

extension OnboardingModel {
    /// The templates of the library, the recommended one first, the others in library order.
    public var templates: [ProgramTemplate] {
        let all = environment.library.programTemplates
        guard let recommended = all.first(where: { $0.id == recommendedTemplateID }) else { return all }
        return [recommended] + all.filter { $0.id != recommended.id }
    }

    /// The units of the flow: weight in the unit of the draft, height and distances from the region. During
    /// onboarding, the app unit (`PulseUnits.current`) is not yet that of the draft: it becomes so once the profile is
    /// done, when the root rereads it.
    public var units: PulseUnits {
        PulseUnits(weightUnit: profile.weightUnit, measurementSystem: environment.measurementSystem)
    }

    /// The date proposed when the birth date is entered by hand: thirty years before today.
    public var suggestedBirthDate: Date {
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: environment.now())
        return calendar.date(byAdding: .year, value: -30, to: today) ?? today
    }

    /// The days of the week with no mandatory rest: at most as many sessions per week.
    public var freeWeekdayCount: Int {
        Weekday.allCases.count - Set(profile.restWeekdays).count
    }

    /// True when the sessions per week exceed the days left free by the mandatory rests: the screen flags it.
    public var sessionsExceedFreeDays: Bool {
        profile.trainingDaysPerWeek > freeWeekdayCount
    }

    /// True when the height is empty or within the Settings bounds (`HeightLimits`, 100 to 250 cm): « 1780 » does not pass.
    public var isHeightValid: Bool {
        profile.heightCm.map { HeightLimits.centimeters.contains($0) } ?? true
    }

    /// True when the weight, in kilos whatever the unit of the field, is empty or within the bounds of a weigh-in
    /// (`BodyService.weightRange`, 20 to 400 kg).
    public var isWeightValid: Bool {
        profile.weightKg.map { BodyService.weightRange.contains($0) } ?? true
    }

    /// « Continuer » stays inactive at the profile step while the height or the weight is out of its bounds.
    public var canContinueFromProfile: Bool {
        isHeightValid && isWeightValid
    }

    /// The message under the height field; `nil` when it is empty or valid.
    public var heightError: String? {
        isHeightValid ? nil : OnboardingCopy.invalidHeightMessage
    }

    /// The message under the weight field, with the bounds in the unit of the field; `nil` when it is empty or valid.
    public var weightError: String? {
        isWeightValid ? nil : OnboardingCopy.invalidWeightMessage(units: units)
    }

    /// The latest possible birth date: today.
    public var latestBirthDate: Date {
        environment.now()
    }

    /// Going back is offered from the profile on, except during the reading of the nights (a calibration that starts is not interrupted).
    public var canGoBack: Bool {
        guard step.rawValue >= OnboardingStep.profile.rawValue else { return false }
        guard step == .calibration else { return true }
        switch calibration {
        case .idle, .reading: return false
        case .scored, .needsCheckIn: return true
        }
    }

    /// The running level is asked only if the slider puts runs in the week.
    public var asksRunningLevel: Bool {
        requestedRuns > 0
    }
}
