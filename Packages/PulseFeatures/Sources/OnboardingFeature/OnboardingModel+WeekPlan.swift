import Foundation
import PulseDomain
import PulseServices

/// The proposed week: what the goals step announces, what the cards of the program step draw and what
/// adoption saves come from the same computation, `plannedProgram(for:)`. So they cannot contradict each other.
extension OnboardingModel {
    /// The runs the slider asks for: the days that strength training, `round(jours × (1 − focus))`, does not take.
    public var requestedRuns: Int {
        RunDayPlanner.requestedRuns(focus: profile.focus, daysPerWeek: profile.trainingDaysPerWeek)
    }

    /// The sessions of the week that adopting the recommended template will give, never more than the chosen sessions per week
    /// (unless the template alone has more): the strength sessions the template keeps, and the slider's runs
    /// that find a free day (those of the template count). A run with no place is not announced. Follows the slider, the
    /// sessions per week and the rest days. With no template, the split the slider asks for.
    public var weekProposal: (strength: Int, runs: Int) {
        let recommendedID = recommendation()
        guard let template = environment.library.programTemplates.first(where: { $0.id == recommendedID }) else {
            return (profile.trainingDaysPerWeek - requestedRuns, requestedRuns)
        }
        let week = ProgramWeekPreview.days(of: plannedProgram(for: template))
        return (week.filter { $0.kind == .strength }.count, week.filter { $0.kind == .run }.count)
    }

    /// The program that adopting `template` saves: adapted to the equipment, pains and rests of the draft, and
    /// to the week split the slider asks for (`WeekSplit`, applied by `ProgramAdopter`).
    func plannedProgram(for template: ProgramTemplate) -> Program {
        adopter.adopt(template, equipment: profile.equipmentAccess, painAreas: profile.painAreas,
                      restWeekdays: profile.restWeekdays,
                      split: WeekSplit(focus: profile.focus, daysPerWeek: profile.trainingDaysPerWeek), now: environment.now())
    }

    /// What the card of `template` shows: the week of `plannedProgram(for:)` and the routines it leaves out. A mixed day the
    /// template itself leaves off its week (the Hyrox race simulation, started from Train when wanted) is not left out.
    func weekPlan(for template: ProgramTemplate) -> TemplateWeekPlan {
        let program = plannedProgram(for: template)
        let placed = Set(program.weekLayout.compactMap { $0 })
        // The program's first days are the template's, in its order; the runs the slider adds come after them.
        let optional = Set(zip(template.days, program.days).compactMap { templateDay, day in
            templateDay.mixedCircuit != nil && !template.suggestedWeek.contains(templateDay.id) ? day.id : nil
        })
        return TemplateWeekPlan(week: ProgramWeekPreview.days(of: program),
                                unplacedRoutines: program.days.filter {
                                    $0.kind == .strength && !placed.contains($0.id) && !optional.contains($0.id)
                                }.count)
    }

    /// The M to S preview of the card of `template`.
    func weekPreview(for template: ProgramTemplate) -> [WeekPreviewDay] {
        weekPlan(for: template).week
    }
}

/// The week that adopting a template will give, for its card.
struct TemplateWeekPlan: Equatable {
    let week: [WeekPreviewDay]
    /// The strength routines of the program that fall on no day: those a shortened template sets aside,
    /// or those the mandatory rests did not let be placed.
    let unplacedRoutines: Int
}

extension TemplateWeekPlan {
    /// The strength sessions actually placed in the week.
    var strength: Int { week.filter { $0.kind == .strength }.count }
    /// The runs actually placed in the week.
    var runs: Int { week.filter { $0.kind == .run }.count }
    var sessions: Int { strength + runs }
}

/// One template of the program screen, with the week its adoption will give.
struct ProgramChoice: Identifiable, Equatable {
    let template: ProgramTemplate
    let plan: TemplateWeekPlan

    var id: String { template.id }
}

/// The program screen: the recommended one alone at the top, then the templates that fit in the sessions per week asked for,
/// then those that ask for more.
struct ProgramChoices: Equatable {
    var recommended: ProgramChoice?
    var fitting: [ProgramChoice] = []
    var larger: [ProgramChoice] = []
}

extension OnboardingModel {
    /// The templates in the order of `templates`, ranked by the sessions their week really places: a template that keeps
    /// more than the sessions per week asked for (it counts them alone) goes in the last group.
    var programChoices: ProgramChoices {
        let requested = profile.trainingDaysPerWeek
        var choices = ProgramChoices()
        for template in templates {
            let choice = ProgramChoice(template: template, plan: weekPlan(for: template))
            if template.id == recommendedTemplateID {
                choices.recommended = choice
            } else if choice.plan.sessions <= requested {
                choices.fitting.append(choice)
            } else {
                choices.larger.append(choice)
            }
        }
        return choices
    }
}
