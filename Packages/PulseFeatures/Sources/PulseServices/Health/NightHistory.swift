import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Les nuits agrégées, et l'instant de la lecture Apple Santé qui les a produites (`nil` : reconstruites depuis le cache).
public struct NightHistorySnapshot: Sendable, Equatable {
    public var nights: [NightSample]
    public var readAt: Date?
    /// Les nuits plus anciennes que `nights` tombées dans les phases lutéales des deux derniers cycles, en phase lutéale
    /// seulement (#278) : le score et l'écran « Pourquoi » s'y comparent, rien d'autre ne les lit. Chronologiques.
    public var cycleNights: [NightSample]

    public init(nights: [NightSample], readAt: Date?, cycleNights: [NightSample] = []) {
        self.nights = nights
        self.readAt = readAt
        self.cycleNights = cycleNights
    }
}

/// Met à jour le cache local par lectures ancrées d'Apple Santé, un signal à la fois, puis agrège les 60 dernières nuits depuis ce cache.
/// La fréquence cardiaque brute, qui fait la FC de repos de la nuit, n'est lue que sur `NightSignal.heartRateHistoryDays` jours.
///
/// Avec le suivi du cycle, la ligne de base lutéale compare le jour aux phases lutéales des deux derniers cycles, qui sortent
/// des 60 jours en cours de phase (#278) : quand c'est le cas, la VFC, la FC au repos et le sommeil sont lus sur
/// `NightSignal.cycleHistoryDays` jours, et les nuits de ces phases sont rendues à part (`cycleNights`).
public struct NightHistory: Sendable {
    public static let historyDays = 60

    private let source: any HealthSampleSource
    private let cache: any HealthSampleCache
    private let windows: any HealthReadWindowStore
    private let calendar: Calendar

    /// `windows` retient jusqu'où la dernière lecture complète de chaque signal est allée : l'ancre d'une lecture de 60 jours
    /// ne rapporte rien de plus ancien, la lecture élargie doit repartir de zéro une fois. Tous les `NightHistory` d'un même
    /// cache doivent partager le même stockage, gardé et vidé avec lui (l'app lui donne celui de ses préférences) : une
    /// lecture complète de 60 jours retenue ailleurs laisserait croire le cache couvert sur 110. La valeur par défaut, en
    /// mémoire, ne sert qu'aux tests et aux aperçus.
    public init(source: any HealthSampleSource, cache: any HealthSampleCache, calendar: Calendar,
                windows: any HealthReadWindowStore = InMemoryHealthReadWindowStore()) {
        self.source = source
        self.cache = cache
        self.windows = windows
        self.calendar = calendar
    }

    private struct RawSamples {
        var sdnn: [TimedSample]
        var restingHeartRate: [TimedSample]
        var heartRate: [TimedSample]
        var sleep: [SleepInterval]
    }

    /// Chaque signal repart de l'ancre gardée dans le cache : sans ancre (premier lancement, cache de M3a) la lecture est complète et
    /// remplace le cache du signal, sinon elle n'apporte que les changements. Un signal qui échoue garde son ancre et son cache,
    /// les autres avancent, et `readAt` reste `nil`. Quand l'accès à Santé est révoqué, HealthKit ne signale aucune erreur : il ne
    /// renvoie rien de nouveau, et les nuits continuent d'être construites depuis le cache.
    /// `cycle` : la phase du jour et les phases lutéales précédentes, quand le suivi du cycle est allumé ; `nil` sinon, et la
    /// lecture reste sur 60 jours.
    public func refresh(now: Date, cycle: CycleContext? = nil,
                        progress: @Sendable (Double) -> Void = { _ in }) async -> NightHistorySnapshot {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -Self.historyDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let days = (0..<Self.historyDays).compactMap { calendar.date(byAdding: .day, value: $0 - (Self.historyDays - 1), to: today) }
        // La veille du plus ancien jour couvert : sa nuit commence le soir.
        let heartRateStart = calendar.date(byAdding: .day, value: -(NightSignal.heartRateHistoryDays + 1), to: today) ?? today
        let firstDay = days.first ?? today
        let cycleStart = Self.needsCycleHistory(cycle, firstDay: firstDay, calendar: calendar)
            ? calendar.date(byAdding: .day, value: -NightSignal.cycleHistoryDays, to: today) : nil

        var allSucceeded = true
        let signals = NightSignal.allCases
        for (index, signal) in signals.enumerated() {
            let widened = signal.servesCycleBaseline ? cycleStart : nil
            let from = signal == .heartRate ? heartRateStart : widened ?? start
            let succeeded = await sync(signal, from: from, windowDays: widened == nil ? Self.historyDays : NightSignal.cycleHistoryDays,
                                       fetchedAt: now)
            allSucceeded = allSucceeded && succeeded
            progress(Double(index + 1) / Double(signals.count + 1))
        }
        progress(1)
        let raw = await cached(from: start, heartRateFrom: heartRateStart, to: end)
        let aggregator = NightAggregator(calendar: calendar)
        let nights = aggregator.nights(
            days: days, sdnn: raw.sdnn, restingHeartRate: raw.restingHeartRate, heartRate: raw.heartRate, sleep: raw.sleep)
        let lutealDays = cycle?.phase == .luteal
            ? Self.cycleBaselineDays(cycle, before: firstDay, notBefore: cycleStart ?? firstDay, calendar: calendar) : []
        let cycleNights = await self.cycleNights(days: lutealDays, aggregator: aggregator)
        return NightHistorySnapshot(nights: nights, readAt: allSucceeded ? now : nil, cycleNights: cycleNights)
    }

    /// Vrai si une phase lutéale de la ligne de base commence avant `firstDay`, la première des 60 nuits.
    static func needsCycleHistory(_ cycle: CycleContext?, firstDay: Date, calendar: Calendar) -> Bool {
        guard let cycle else { return false }
        return RecoveryCalculator.lutealBaselinePhases(of: cycle, calendar: calendar).contains { $0.lowerBound < firstDay }
    }

    /// Les jours (à minuit) des phases lutéales de la ligne de base d'avant `firstDay`, et pas avant `notBefore`, chronologiques.
    static func cycleBaselineDays(_ cycle: CycleContext?, before firstDay: Date, notBefore earliest: Date,
                                  calendar: Calendar) -> [Date] {
        guard let cycle else { return [] }
        return RecoveryCalculator.lutealBaselinePhases(of: cycle, calendar: calendar).flatMap { phase -> [Date] in
            var days: [Date] = []
            var day = calendar.startOfDay(for: phase.lowerBound)
            while day <= phase.upperBound, day < firstDay {
                if day >= earliest { days.append(day) }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
            return days
        }
    }

    /// Les nuits de `days` construites depuis le cache, sans la fréquence cardiaque brute (gardée 10 jours) : leur FC au repos
    /// est l'échantillon Apple, celle à laquelle la ligne de base lutéale compare déjà.
    private func cycleNights(days: [Date], aggregator: NightAggregator) async -> [NightSample] {
        guard let first = days.first, let last = days.last,
              let from = calendar.date(byAdding: .day, value: -1, to: first),
              let to = calendar.date(byAdding: .day, value: 1, to: last) else { return [] }
        let raw = await cached(from: from, heartRateFrom: to, to: to)
        return aggregator.nights(days: days, sdnn: raw.sdnn, restingHeartRate: raw.restingHeartRate, sleep: raw.sleep)
    }

    /// Lit les changements d'un signal depuis l'ancre du cache et les y applique en une écriture ; vrai si les deux ont réussi.
    /// Une lecture plus large (`windowDays`) que la dernière lecture complète du signal ignore l'ancre : elle repart de zéro, une
    /// fois. Chaque lecture complète retient la fenêtre qu'elle a couverte.
    private func sync(_ signal: NightSignal, from start: Date, windowDays: Int, fetchedAt: Date) async -> Bool {
        let windowIsCurrent = windowDays <= Self.historyDays || (windows.days(for: signal.kind) ?? 0) >= windowDays
        let anchor = windowIsCurrent ? try? await cache.anchor(for: signal.kind) : nil
        do {
            var changes = try await source.changes(of: signal, since: anchor, from: start)
            changes.added = changes.added.map { sample in
                var stamped = sample
                stamped.fetchedAt = fetchedAt
                return stamped
            }
            try await cache.apply(changes)
            if changes.isFullRead, signal.servesCycleBaseline { windows.save(days: windowDays, for: signal.kind) }
            return true
        } catch {
            return false
        }
    }

    private func cached(from: Date, heartRateFrom: Date, to: Date) async -> RawSamples {
        let sdnn = (try? await cache.samples(kind: .sdnn, from: from, to: to)) ?? []
        let restingHeartRate = (try? await cache.samples(kind: .restingHeartRate, from: from, to: to)) ?? []
        let heartRate = (try? await cache.samples(kind: .heartRate, from: heartRateFrom, to: to)) ?? []
        let sleep = (try? await cache.samples(kind: .sleep, from: from, to: to)) ?? []
        return RawSamples(sdnn: CachedSampleMapping.timedSamples(sdnn),
                          restingHeartRate: CachedSampleMapping.timedSamples(restingHeartRate),
                          heartRate: CachedSampleMapping.timedSamples(heartRate),
                          sleep: CachedSampleMapping.sleepIntervals(sleep))
    }
}
