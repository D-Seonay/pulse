import Foundation
import PulseDomain

extension PlanningService {
    /// Rattrape la séance manquée de `source`, un jour passé de la semaine en cours, sur `target`, un jour à venir de la même
    /// semaine (`CatchUp`). Une semaine passée ne se rattrape pas.
    public func catchUp(_ source: Date, on target: Date) async throws {
        try await writes.run { try await self.catchUpInQueue(source, on: target) }
    }

    /// La séance d'hier à proposer de rattraper aujourd'hui, ou `nil` : pas de programme, hier hors de la semaine en cours ou
    /// avant l'onboarding ou le programme, ni manqué ni rattrapable, aujourd'hui validé ou repos imposé (`CatchUp.targets`), même
    /// routine les deux jours. Lecture seule.
    public func catchUpOffer() async throws -> CatchUpOffer? {
        let now = now()
        let (profile, program) = try await profileAndProgram()
        guard let program else { return nil }
        let today = calendar.startOfDay(for: now)
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        guard let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart),
              let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              yesterday >= weekStart else { return nil }
        // Avant l'onboarding ou la création du programme, la séance d'hier n'était pas « manquée » : rien n'était prévu.
        if let onboarded = profile?.onboardingCompletedAt, yesterday < calendar.startOfDay(for: onboarded) { return nil }
        guard yesterday >= calendar.startOfDay(for: program.createdAt) else { return nil }
        let overrides = try await scheduledDays.days(from: weekStart, to: weekEnd)
        let sessions = try await workouts.sessions(from: weekStart, to: weekEnd)
        let context = ScheduleContext(program: program, overrides: overrides, sessions: sessions,
                                      restWeekdays: profile?.restWeekdays ?? [], calendar: calendar,
                                      breaks: profile?.trainingBreaks ?? [])
        let missedDay = WeekSchedule.day(on: yesterday, context: context, today: today)
        let todayDay = WeekSchedule.day(on: today, context: context, today: today)
        guard let target = CatchUp.targets(for: missedDay, in: [todayDay]).first, let missed = missedDay.routine else {
            return nil
        }
        // La même routine hier et aujourd'hui : « Faire X / Garder X » n'offrirait aucun choix.
        guard missed.id != target.replaces?.id else { return nil }
        return CatchUpOffer(missedDate: yesterday, missed: missed, today: today, replaces: target.replaces)
    }

    private func catchUpInQueue(_ source: Date, on target: Date) async throws {
        let now = now()
        let (profile, program) = try await profileAndProgram()
        guard let program else { throw PlanningError.noProgram }
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
        let overrides = try await scheduledDays.days(from: weekStart, to: weekEnd)
        let sessions = try await workouts.sessions(from: weekStart, to: weekEnd)
        let today = calendar.startOfDay(for: now)
        let context = ScheduleContext(program: program, overrides: overrides, sessions: sessions,
                                      restWeekdays: profile?.restWeekdays ?? [], calendar: calendar,
                                      breaks: profile?.trainingBreaks ?? [])
        let days = [source, target].map { WeekSchedule.day(on: calendar.startOfDay(for: $0), context: context, today: today) }
        guard days.allSatisfy({ $0.date >= weekStart && $0.date < weekEnd }),
              CatchUp.targets(for: days[0], in: [days[1]]).count == 1 else { throw PlanningError.notMovable }
        try await adoptRuleMoves(touching: [days[1]], in: overrides, today: today, now: now)
        let lines = CatchUp.lines(source: days[0], target: days[1], programID: program.id, now: now)
        // La source d'abord : une lecture hors file ne voit jamais un rattrapage à moitié écrit (cible sans source rattrapée).
        try await scheduledDays.save(lines.source)
        try await scheduledDays.save(lines.target)
    }
}
