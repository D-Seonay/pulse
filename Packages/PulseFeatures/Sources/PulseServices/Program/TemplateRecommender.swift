import PulseDomain

/// Picks the program template offered at onboarding: the strength / endurance slider gives the focus, the strength
/// sessions the slider leaves in the week break ties.
public enum TemplateRecommender {
    /// Under 0.35: strength; over 0.65: endurance; in between: balanced.
    public static func focus(for value: Double) -> TrainingFocus {
        if value < 0.35 { .strength } else if value > 0.65 { .endurance } else { .balanced }
    }

    /// Among the templates of the focus, the one whose number of strength days is closest to what the week asks for
    /// (`WeekSplit.strength`: sessions per week minus the slider's runs); on a tie, the first in library order. The total
    /// number of sessions does not count: someone who wants 4 sessions including 2 runs gets a template designed for 2 or 3
    /// strength sessions, not for 4.
    /// With no template for the focus, the first template; nil with no template at all.
    public static func recommendedID(focus value: Double, daysPerWeek: Int, templates: [ProgramTemplate]) -> String? {
        let candidates = templates.filter { $0.recommendedFor.focus == focus(for: value) }
        guard var best = candidates.first else { return templates.first?.id }
        let strength = WeekSplit(focus: value, daysPerWeek: daysPerWeek).strength
        var bestDistance = abs(best.strengthDaysPerWeek - strength)
        for template in candidates.dropFirst() {
            let distance = abs(template.strengthDaysPerWeek - strength)
            if distance < bestDistance {
                best = template
                bestDistance = distance
            }
        }
        return best.id
    }
}

extension ProgramTemplate {
    /// The number of strength days in the template's suggested week. A mixed day (a run and station circuit) is not one.
    public var strengthDaysPerWeek: Int {
        let strengthIDs = Set(days.filter { $0.kind == .strength && $0.mixedCircuit == nil }.map(\.id))
        return suggestedWeek.compactMap { $0 }.filter(strengthIDs.contains).count
    }

    /// True if the template's week can be adopted with fewer strength sessions than it plans: only its first routines are
    /// then placed, the others stay in the program, off the week.
    ///
    /// This is the case for balanced templates (Full Body, Upper / Lower): their first routines already cover the whole body,
    /// removing one lowers the frequency without leaving a muscle out. A split (Push / Pull / Legs) cannot be shortened: each
    /// day carries one muscle group, removing a day removes that group from the week. Neither can the endurance template: its
    /// two strength sessions are already the minimum around its runs.
    public var canBeShortened: Bool {
        recommendedFor.focus == .balanced
    }
}
