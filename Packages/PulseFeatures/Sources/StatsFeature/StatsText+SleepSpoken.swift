import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// What VoiceOver says about the Stats sleep chart: the period summary and each bar.
extension StatsText {
    /// « Sommeil, 30 jours : 7 heures 12 minutes en moyenne, profond 19 %, léger 58 %, paradoxal 23 %, nuit la plus courte
    /// 5 heures 30 minutes le 3 novembre, nuit la plus longue 9 heures le 5 novembre. » With no known stages in the period,
    /// only the deep share is spoken, like the « Sommeil moyen » tile.
    static func sleepSummary(points: [SleepPoint], deepShare: Double?, stageShares: StageShares?, period: StatsPeriod,
                             calendar: Calendar) -> String {
        let title = period.title
        let bucket = period.chartBucket
        let minutes = points.map(\.asleepMinutes)
        let average = durationSpoken(minutes: minutes.isEmpty ? .nan : minutes.reduce(0, +) / Double(minutes.count))
        var text = String(localized: "Sommeil, \(title) : \(average) en moyenne", bundle: .module)
        if let shares = sleepSharesSpoken(deepShare: deepShare, stageShares: stageShares) {
            text += ", " + shares
        }
        if points.count > 1, let shortest = points.min(by: { $0.asleepMinutes < $1.asleepMinutes }),
           let longest = points.max(by: { $0.asleepMinutes < $1.asleepMinutes }) {
            text += ", " + extreme(shortest, isShortest: true, bucket: bucket, calendar: calendar)
            text += ", " + extreme(longest, isShortest: false, bucket: bucket, calendar: calendar)
        }
        return text + "."
    }

    /// « profond 19 %, léger 58 %, paradoxal 23 % » (plus « sans phase 2 % » if there is one), in the stacking order of the
    /// bars; « profond 19 % » with no known stages; nothing with no share to say.
    static func sleepSharesSpoken(deepShare: Double?, stageShares: StageShares?) -> String? {
        let parts = sleepShareParts(deepShare: deepShare, stageShares: stageShares, order: [.deep, .core, .rem, .asleepUnspecified])
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// The sleep shares to speak or write, in `order`: « profond 19 % », « léger 58 % »… A share is included only if it rounds
    /// above 0%, the threshold of the chart legend, which names only the slices drawn: a source with no REM does not make it
    /// say « paradoxal 0 % ». With no known stages, only the deep share.
    static func sleepShareParts(deepShare: Double?, stageShares: StageShares?, order: [SleepStage]) -> [String] {
        let values: [(SleepStage, Double)] = if let shares = stageShares {
            order.compactMap { stage in share(of: stage, in: shares).map { (stage, $0) } }
        } else {
            deepShare.map { [(SleepStage.deep, $0)] } ?? []
        }
        return values.compactMap { stage, share in
            guard share.isFinite, (share * 100).rounded() > 0 else { return nil }
            return sharePart(stage, percent: PulseFormat.integer(share * 100, unit: "%"))
        }
    }

    private static func share(of stage: SleepStage, in shares: StageShares) -> Double? {
        switch stage {
        case .deep: shares.deep
        case .core: shares.core
        case .rem: shares.rem
        case .asleepUnspecified: shares.unspecified
        case .awake, .inBed: nil
        }
    }

    private static func sharePart(_ stage: SleepStage, percent: String) -> String {
        switch stage {
        case .deep: String(localized: "profond \(percent)", bundle: .module)
        case .core: String(localized: "léger \(percent)", bundle: .module)
        case .rem: String(localized: "paradoxal \(percent)", bundle: .module)
        case .asleepUnspecified, .awake, .inBed: String(localized: "sans phase \(percent)", bundle: .module)
        }
    }

    private static func extreme(_ point: SleepPoint, isShortest: Bool, bucket: StatsBucket, calendar: Calendar) -> String {
        let duration = durationSpoken(minutes: point.asleepMinutes)
        let date = PulseSpoken.date(point.date, calendar: calendar)
        switch (bucket, isShortest) {
        case (.day, true): return String(localized: "nuit la plus courte \(duration) le \(date)", bundle: .module)
        case (.day, false): return String(localized: "nuit la plus longue \(duration) le \(date)", bundle: .module)
        case (.week, true): return String(localized: "semaine la plus courte \(duration) la semaine du \(date)", bundle: .module)
        case (.week, false): return String(localized: "semaine la plus longue \(duration) la semaine du \(date)", bundle: .module)
        }
    }

    /// « Nuit du 12 novembre » and « 7 heures 12 minutes, dont 1 heure 20 minutes de sommeil profond ».
    static func sleepPointSpoken(point: SleepPoint, bucket: StatsBucket, calendar: Calendar) -> (label: String, value: String) {
        var value = durationSpoken(minutes: point.asleepMinutes)
        if point.hasStages {
            let parts = [(point.deepMinutes, String(localized: "de profond", bundle: .module)),
                         (point.coreMinutes, String(localized: "de léger", bundle: .module)),
                         (point.remMinutes, String(localized: "de paradoxal", bundle: .module)),
                         (point.unspecifiedMinutes, String(localized: "sans phase", bundle: .module))]
                .compactMap { minutes, name -> String? in
                    guard let minutes, minutes.rounded() > 0 else { return nil }
                    return "\(durationSpoken(minutes: minutes)) \(name)"
                }
            if !parts.isEmpty {
                value += String(localized: ", dont \(parts.joined(separator: ", "))", bundle: .module)
            }
            return (nightLabel(point.date, bucket: bucket, calendar: calendar), value)
        }
        if let deep = point.deepMinutes, deep > 0 {
            let duration = durationSpoken(minutes: min(deep, point.asleepMinutes))
            value += String(localized: ", dont \(duration) de sommeil profond", bundle: .module)
        }
        return (nightLabel(point.date, bucket: bucket, calendar: calendar), value)
    }
}
