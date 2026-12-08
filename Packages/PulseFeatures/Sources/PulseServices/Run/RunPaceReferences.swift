import Foundation
import PulseDomain

/// Les efforts d'où vient l'allure cible des courses planifiées : les meilleurs segments déjà calculés des courses (5 km, 10 km,
/// semi, cache rempli à la fin d'une course et au passage du jour) et chaque sortie entière à son allure moyenne, comme les
/// records de course des Stats. Rien n'est écrit, aucun tracé n'est relu.
public enum RunPaceReferences {
    /// Les efforts des courses terminées de `sessions` : leurs segments du cache, puis la sortie entière (distance et durée).
    public static func efforts(sessions: [WorkoutSession], segments: [UUID: RunBestEfforts]) -> [RunPaceEffort] {
        sessions.filter { $0.kind == .run && $0.status == .completed }.flatMap { run -> [RunPaceEffort] in
            var efforts = (segments[run.id]?.efforts ?? []).filter { $0.seconds > 0 }.map {
                RunPaceEffort(meters: $0.meters, seconds: $0.seconds, date: run.startedAt)
            }
            if let meters = run.distanceMeters, let minutes = run.durationMinutes, minutes > 0 {
                efforts.append(RunPaceEffort(meters: meters, seconds: minutes * 60, date: run.startedAt))
            }
            return efforts
        }
    }

    /// Le meilleur effort exploitable des 180 derniers jours (`RunPaceEffort.best`), lu dans les en-têtes des séances et le cache
    /// des segments ; `nil` sans effort exploitable ou si les séances ne se lisent pas. Sans cache, seules les sorties entières
    /// comptent.
    public static func best(workouts: any WorkoutRepository, store: (any RunBestEffortStore)?, now: Date,
                            calendar: Calendar) async -> RunPaceEffort? {
        let start = calendar.date(byAdding: .day, value: -RunPaceEffort.windowDays, to: now) ?? .distantPast
        guard let sessions = try? await workouts.sessionHeaders(from: start, to: now) else { return nil }
        let segments = await store?.all() ?? [:]
        return RunPaceEffort.best(of: efforts(sessions: sessions, segments: segments), now: now, calendar: calendar)
    }
}
