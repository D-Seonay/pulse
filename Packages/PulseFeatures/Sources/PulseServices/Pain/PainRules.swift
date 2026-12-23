import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The answer to « Ton épaule, ça va mieux ? » (#245).
public enum PainFollowUpAnswer: Sendable, Equatable, CaseIterable {
    case healed
    case better
    case same
}

/// The rules for pains during the year (#245). Pure: the episodes and the profile are read before the call. Pulse does not
/// diagnose: it removes or replaces what loads the area, asks for news and advises to consult.
public enum PainRules {
    /// A question every three calendar days, since the report or the last answer.
    public static let followUpIntervalDays = 3
    /// Beyond two weeks without healing, Pulse advises to consult.
    public static let consultAfterDays = 14
    /// A healing less than four weeks old gives the excluded exercises a lightened comeback: beyond that, the comeback after a
    /// break (`LoadDropRule.layoffDays`) takes over.
    public static let returnWindowDays = LoadDropRule.layoffDays - 1

    /// The episodes as Pulse shows them: duplicate episodes of the same area become one (#277). Two offline devices, or a new
    /// iPhone before the old one arrives, can each open an episode for the same pain:
    /// - the active episodes of an area are merged;
    ///   - the healed episodes of an area whose periods overlap (start to healing) are merged: two duplicates closed
    ///   together by « Guéri », or healed on two devices, make a single line in the history.
    ///
    /// The merged episode keeps the identifier and the start of the oldest (the pain has lasted since the first report), the
    /// latest healing, the intensity of the most recently updated one (the user's last word; on a tie, the highest) and the
    /// last question asked. Repository order: from the most recent to the oldest start. Nothing is written:
    /// `PainService` acts on the whole group (`groups`).
    public static func merged(_ episodes: [PainEpisode]) -> [PainEpisode] {
        let groups = groups(episodes)
        guard groups.contains(where: { $0.count > 1 }) else { return episodes }
        return groups.map(mergedGroup).sorted { ($0.startedAt, $0.createdAt) > ($1.startedAt, $1.createdAt) }
    }

    /// The episodes arranged by group of duplicates, each shown as one episode by `merged`: the active ones of an area, and
    /// the healed ones of an area that overlap step by step. An episode without duplicates is a group on its own.
    public static func groups(_ episodes: [PainEpisode]) -> [[PainEpisode]] {
        var groups = Array(Dictionary(grouping: episodes.filter(\.isActive), by: \.area).values)
        let healedByArea = Dictionary(grouping: episodes.filter { !$0.isActive }, by: \.area)
        for healed in healedByArea.values {
            var current: [PainEpisode] = []
            var currentEnd = Date.distantPast
            for episode in healed.sorted(by: { ($0.startedAt, $0.createdAt) < ($1.startedAt, $1.createdAt) }) {
                let end = episode.healedAt ?? episode.startedAt
                if !current.isEmpty, episode.startedAt <= currentEnd {
                    current.append(episode)
                    currentEnd = max(currentEnd, end)
                } else {
                    if !current.isEmpty { groups.append(current) }
                    current = [episode]
                    currentEnd = end
                }
            }
            if !current.isEmpty { groups.append(current) }
        }
        return groups
    }

    /// One episode for a group of duplicates (at least one).
    private static func mergedGroup(_ group: [PainEpisode]) -> PainEpisode {
        guard group.count > 1,
              let oldest = group.min(by: { ($0.startedAt, $0.createdAt) < ($1.startedAt, $1.createdAt) }),
              let latest = group.max(by: { ($0.updatedAt, $0.intensity.rank) < ($1.updatedAt, $1.intensity.rank) })
        else { return group[0] }
        var merged = oldest
        merged.intensity = latest.intensity
        merged.lastAskedAt = group.compactMap(\.lastAskedAt).max()
        merged.healedAt = group.contains(where: \.isActive) ? nil : group.compactMap(\.healedAt).max()
        merged.updatedAt = latest.updatedAt
        return merged
    }

    /// The areas of the active episodes.
    public static func activeAreas(_ episodes: [PainEpisode]) -> Set<PainArea> {
        Set(episodes.filter(\.isActive).map(\.area))
    }

    /// The areas to spare: the profile's permanent pains and those of the active episodes.
    public static func effectiveAreas(profile: UserProfile?, episodes: [PainEpisode]) -> Set<PainArea> {
        Set(profile?.painAreas ?? []).union(activeAreas(episodes))
    }

    /// The calendar days of the episode: from the start to the healing, or to `now` while it lasts.
    public static func days(of episode: PainEpisode, now: Date, calendar: Calendar) -> Int {
        max(0, LoadDropRule.calendarDays(from: episode.startedAt, to: episode.healedAt ?? now, calendar: calendar))
    }

    /// The active episode Pulse must ask news about today: at least three calendar days since the report or the last
    /// answer. The oldest first; `nil` with no question to ask.
    public static func followUpDue(_ episodes: [PainEpisode], now: Date, calendar: Calendar) -> PainEpisode? {
        episodes.filter(\.isActive)
            .filter { LoadDropRule.calendarDays(from: $0.lastAskedAt ?? $0.startedAt, to: now, calendar: calendar) >= followUpIntervalDays }
            .min { $0.startedAt < $1.startedAt }
    }

    /// True when Pulse advises to consult: an area that cannot be used, or a pain that has lasted two weeks without healing.
    public static func advisesConsulting(_ episode: PainEpisode, now: Date, calendar: Calendar) -> Bool {
        episode.isActive && (episode.intensity == .unusable || days(of: episode, now: now, calendar: calendar) >= consultAfterDays)
    }

    /// The episode after the answer to the day's question: « Guéri » closes it, the other two only note the question; the
    /// next question comes three days later.
    public static func answering(_ episode: PainEpisode, with answer: PainFollowUpAnswer, now: Date) -> PainEpisode {
        var answered = episode
        answered.lastAskedAt = now
        answered.updatedAt = now
        if answer == .healed { answered.healedAt = now }
        return answered
    }

    /// The area healed less than `returnWindowDays` days ago that earns a lightened comeback for an exercise that loads it
    /// (`riskAreas`), if it has not been redone since the healing (`lastDoneAt`). `nil` with no comeback: no recent healing,
    /// the exercise already redone, or the area painful again (the exercise is then excluded).
    public static func returningArea(riskAreas: [PainArea], episodes: [PainEpisode], lastDoneAt: Date?, now: Date,
                                     calendar: Calendar) -> PainArea? {
        let active = activeAreas(episodes)
        let healed = episodes.compactMap { episode -> (area: PainArea, healedAt: Date)? in
            guard let healedAt = episode.healedAt, riskAreas.contains(episode.area), !active.contains(episode.area),
                  healedAt <= now,
                  LoadDropRule.calendarDays(from: healedAt, to: now, calendar: calendar) <= returnWindowDays else { return nil }
            return (episode.area, healedAt)
        }
        return healed.filter { entry in lastDoneAt.map { $0 < entry.healedAt } ?? true }.max { $0.healedAt < $1.healedAt }?.area
    }
}

extension PainIntensity {
    /// The order of intensities, from discomfort to unusable area.
    var rank: Int {
        switch self {
        case .discomfort: 0
        case .pain: 1
        case .unusable: 2
        }
    }
}
