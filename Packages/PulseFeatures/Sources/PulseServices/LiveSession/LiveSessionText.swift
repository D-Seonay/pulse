import Foundation
import PulseDomain
import PulseRecoveryEngine

/// A set duration in minutes and seconds, as typed on the keyboard (issue #153): 90 → « 1:30 », 5 → « 0:05 ». The set
/// cell, « Précédent », « Dernière fois », the notification and the Live Activity all write it this way.
public enum SetDurationText {
    /// 90 → « 1:30 », 5 → « 0:05 », 600 → « 10:00 ».
    public static func clock(seconds: Int) -> String {
        let total = max(0, seconds)
        return "\(total / 60):\(total % 60 < 10 ? "0" : "")\(total % 60)"
    }

    /// The same duration said in words, as VoiceOver says it in the cell: « 45 secondes », « 1 minute », « 1 minute 30 »,
    /// « 2 minutes 5 ». The seconds that follow minutes are said without a unit.
    static func spoken(seconds: Int) -> String {
        let total = max(0, seconds)
        let minutes = total / 60
        let rest = total % 60
        guard minutes > 0 else {
            return rest <= 1 ? String(localized: "\(rest) seconde", bundle: .module)
                : String(localized: "\(rest) secondes", bundle: .module)
        }
        let minutesText = minutes == 1 ? String(localized: "1 minute", bundle: .module)
            : String(localized: "\(minutes) minutes", bundle: .module)
        return rest == 0 ? minutesText : String(localized: "\(minutesText) \(rest)", bundle: .module)
    }

    /// The written range of a held exercise: « 30–60 s », « 45 s », or « 10–20 min » when both bounds fall on whole minutes
    /// (a cardio machine).
    public static func range(min low: Int, max high: Int) -> String {
        let inMinutes = isInMinutes(low) && isInMinutes(high)
        let scale = inMinutes ? 60 : 1
        let values = low == high ? "\(low / scale)" : "\(low / scale)\u{2013}\(high / scale)"
        return values + (inMinutes ? " min" : " s")
    }

    /// True for a duration said in whole minutes: one minute or more, with no seconds.
    public static func isInMinutes(_ seconds: Int) -> Bool {
        seconds >= 60 && seconds.isMultiple(of: 60)
    }
}

/// The distance of a cardio set, typed in kilometers or miles and stored in meters.
public enum SetDistanceText {
    /// « 3,2 km », « 2 mi »: two decimals at most, in the app's unit.
    public static func written(meters: Double, units: PulseUnits = .current) -> String {
        units.distance(meters: meters, maxFractionDigits: 2)
    }

    /// « 3,2 kilomètres », « 1 kilomètre », « 2 miles »: the same distance said to VoiceOver.
    public static func spoken(meters: Double, units: PulseUnits = .current) -> String {
        let value = (units.displayedDistance(meters: meters) * 100).rounded() / 100
        let number = value.formatted(.number.locale(PulseLocale.current).grouping(.never).precision(.fractionLength(0...2)))
        let singular = PulseLocale.takesSingular(value)
        switch units.distanceUnit {
        case .km:
            return singular ? String(localized: "\(number) kilomètre", bundle: .module)
                : String(localized: "\(number) kilomètres", bundle: .module)
        case .mi:
            return singular ? String(localized: "\(number) mile", bundle: .module)
                : String(localized: "\(number) miles", bundle: .module)
        }
    }
}

/// The texts of an exercise in a session: « précédent » per set, « Dernière fois… » and the line that says what the day
/// changed. `PulseFormat` (design system) is not reachable from here: durations and decimals are formatted the French way here.
enum LiveSessionText {
    private static var appLocale: Locale { PulseLocale.current }

    /// 2,5; 62,5; 60: the French way, without « ,0 ».
    static func decimal(_ value: Double) -> String {
        value.formatted(.number.locale(appLocale).grouping(.never).precision(.fractionLength(0...2)))
    }

    /// A weight in kilos, written in the displayed unit, without a symbol: 72.5 → « 72,5 » (one decimal at most in pounds).
    static func weight(_ kilograms: Double) -> String {
        PulseUnits.current.weightNumber(kilograms, maxFractionDigits: 2)
    }

    /// 105 → « 1:45 ».
    static func clock(seconds: Int) -> String {
        SetDurationText.clock(seconds: seconds)
    }

    /// The load and the value (reps, or duration in minutes and seconds) of a previous set; `nil` without a value.
    private struct Parts {
        var weight: String?
        var value: String
    }

    private static func parts(of set: WorkoutSet, loadKind: LoadKind, tracksDuration: Bool) -> Parts? {
        let weightKg = set.actualWeightKg ?? 0
        let weight: String? = switch loadKind {
        case .external: set.actualWeightKg.map(weight)
        case .bodyweight: weightKg > 0 ? "+" + weight(weightKg) : nil
        case .assisted: weightKg > 0 ? "−" + weight(weightKg) : nil
        }
        if tracksDuration {
            guard let seconds = set.durationSeconds else { return nil }
            // A cardio set with its distance: « 20:00 · 3,2 km ».
            let distance = set.distanceMeters.map { " \u{00B7} " + SetDistanceText.written(meters: $0) } ?? ""
            return Parts(weight: weight, value: clock(seconds: seconds) + distance)
        }
        guard let reps = set.actualReps else { return nil }
        return Parts(weight: weight, value: "\(reps)")
    }

    private static func joined(_ parts: Parts, weight: String?) -> String {
        guard let weight else { return parts.value }
        return String(localized: "\(weight) × \(parts.value)", bundle: .module)
    }

    /// « 70 × 5 »: the same set the last time.
    static func previous(_ set: WorkoutSet?, loadKind: LoadKind, tracksDuration: Bool) -> String? {
        guard let set, let parts = parts(of: set, loadKind: loadKind, tracksDuration: tracksDuration) else { return nil }
        return joined(parts, weight: parts.weight)
    }

    /// « Dernière fois 60 × 12 · 70 × 5 · 5 »: a set that keeps the load of the previous one shows only its value.
    static func lastTime(_ sets: [WorkoutSet], loadKind: LoadKind, tracksDuration: Bool) -> String? {
        var texts: [String] = []
        var previousWeight: String?
        for set in sets {
            guard let parts = parts(of: set, loadKind: loadKind, tracksDuration: tracksDuration) else { continue }
            if texts.isEmpty || parts.weight != previousWeight {
                texts.append(joined(parts, weight: parts.weight ?? (previousWeight == nil ? nil : "0")))
            } else {
                texts.append(parts.value)
            }
            previousWeight = parts.weight
        }
        guard !texts.isEmpty else { return nil }
        let list = texts.joined(separator: " · ")
        return String(localized: "Dernière fois \(list)", bundle: .module)
    }

    // MARK: VoiceOver

    /// « 70 kilos, 5 répétitions », « lest de 10 kilos, 8 répétitions », « 1 minute 30 »: `previous` said in words; `nil`
    /// without a value.
    static func previousSpoken(_ set: WorkoutSet?, loadKind: LoadKind, tracksDuration: Bool) -> String? {
        guard let set, let parts = spokenParts(of: set, loadKind: loadKind, tracksDuration: tracksDuration) else { return nil }
        return joinedSpoken(weight: parts.weight, value: parts.value)
    }

    /// « Dernière fois : 60 kilos, 12 répétitions, puis 70 kilos, 5 répétitions, puis 5 répétitions »: `lastTime` said in
    /// words. As on screen, a set that keeps the load of the previous one says only its value.
    static func lastTimeSpoken(_ sets: [WorkoutSet], loadKind: LoadKind, tracksDuration: Bool) -> String? {
        var texts: [String] = []
        var previousWeight: String?
        for set in sets {
            guard let parts = parts(of: set, loadKind: loadKind, tracksDuration: tracksDuration),
                  let spoken = spokenParts(of: set, loadKind: loadKind, tracksDuration: tracksDuration) else { continue }
            if texts.isEmpty || parts.weight != previousWeight {
                let weight = spoken.weight ?? (previousWeight == nil ? nil : noLoadSpoken(loadKind))
                texts.append(joinedSpoken(weight: weight, value: spoken.value))
            } else {
                texts.append(spoken.value)
            }
            previousWeight = parts.weight
        }
        guard !texts.isEmpty else { return nil }
        let list = texts.joined(separator: String(localized: ", puis ", bundle: .module))
        return String(localized: "Dernière fois : \(list)", bundle: .module)
    }

    private static func spokenParts(of set: WorkoutSet, loadKind: LoadKind, tracksDuration: Bool) -> Parts? {
        let weightKg = set.actualWeightKg ?? 0
        let weight: String? = switch loadKind {
        case .external: set.actualWeightKg.map { kilosSpoken($0) }
        case .bodyweight: weightKg > 0 ? String(localized: "lest de \(kilosSpoken(weightKg))", bundle: .module) : nil
        case .assisted: weightKg > 0 ? String(localized: "assistance de \(kilosSpoken(weightKg))", bundle: .module) : nil
        }
        if tracksDuration {
            guard let seconds = set.durationSeconds else { return nil }
            let distance = set.distanceMeters.map { ", " + SetDistanceText.spoken(meters: $0) } ?? ""
            return Parts(weight: weight, value: SetDurationText.spoken(seconds: seconds) + distance)
        }
        guard let reps = set.actualReps else { return nil }
        return Parts(weight: weight, value: repetitions(reps))
    }

    private static func joinedSpoken(weight: String?, value: String) -> String {
        guard let weight else { return value }
        return String(localized: "\(weight), \(value)", bundle: .module)
    }

    /// A set without a load after a loaded set (« 0 × 6 » on screen).
    private static func noLoadSpoken(_ loadKind: LoadKind) -> String {
        switch loadKind {
        case .external: kilosSpoken(0)
        case .bodyweight: String(localized: "sans lest", bundle: .module)
        case .assisted: String(localized: "sans assistance", bundle: .module)
        }
    }

    /// « 1 kilo », « 1,5 kilo », « 70 kilos », « 12 450 kilos »; « 135 livres » when the app is in pounds. The plural starts
    /// at 2, based on the rounded value as it is said (1.996 gives « 2 kilos »), and thousands are separated by a narrow
    /// non-breaking space.
    static func kilosSpoken(_ kg: Double, units: PulseUnits = .current) -> String {
        let digits = units.weightFractionDigits(2)
        let value = units.snappedWeight(displayed: units.displayedWeight(kilograms: kg))
        let text = value.formatted(.number.locale(appLocale).grouping(.automatic).precision(.fractionLength(0...digits)))
        let scale = pow(10, Double(digits))
        let singular = PulseLocale.takesSingular((value * scale).rounded() / scale)
        switch units.weightUnit {
        case .kg:
            return singular ? String(localized: "\(text) kilo", bundle: .module) : String(localized: "\(text) kilos", bundle: .module)
        case .lb:
            return singular ? String(localized: "\(text) livre", bundle: .module)
                : String(localized: "\(text) livres", bundle: .module)
        }
    }

    /// « 1 répétition », « 8 répétitions »: singular up to 1.
    static func repetitions(_ count: Int) -> String {
        count <= 1 ? String(localized: "\(count) répétition", bundle: .module)
            : String(localized: "\(count) répétitions", bundle: .module)
    }

    /// The planned values of a set in a session, for the notification and the Live Activity: « 70 kg × 5 », « +10 kg × 8 »,
    /// « 8 rép. », « 0:30 »; `nil` without a value.
    static func planned(_ set: LiveSet, of exercise: LiveExercise) -> String? {
        let weightKg = set.weightKg ?? 0
        let weight: String? = switch exercise.loadKind {
        case .external: set.weightKg.map(weight)
        case .bodyweight: weightKg > 0 ? "+" + weight(weightKg) : nil
        case .assisted: weightKg > 0 ? "−" + weight(weightKg) : nil
        }
        let load = weight.map { "\($0) \(PulseUnits.current.weightSymbol)" }
        let value: String? = exercise.tracksDuration
            ? set.durationSeconds.map { clock(seconds: $0) }
            : set.reps.map { "\($0)" }
        switch (load, value) {
        case let (load?, value?): return String(localized: "\(load) × \(value)", bundle: .module)
        case let (load?, nil): return load
        case (nil, _) where exercise.tracksDuration: return value
        case (nil, _): return set.reps.map { String(localized: "\($0) rép.", bundle: .module) }
        }
    }

    /// What the day changed for an exercise, in order: load, sets, RPE, rest. `planned`: the exercise before the category's
    /// adjustments (`nil` for an exercise added during the session). `nil` if nothing changed.
    static func dayNote(loadAdjustment: SessionAdjustment?, hasHistory: Bool, policy: ProgressionPolicy,
                        planned: RoutineExercise?, adjusted: RoutineExercise, asksRPE: Bool = true) -> String? {
        var notes: [String] = []
        if !policy.allowsIncrease {
            if hasHistory { notes.append(String(localized: "Même charge", bundle: .module)) }
        } else if let reason = loadAdjustment?.reason {
            notes.append(reason)
        }
        if let planned {
            let removed = planned.sets - adjusted.sets
            if removed == 1 {
                notes.append(String(localized: "une série en moins", bundle: .module))
            } else if removed > 1 {
                notes.append(String(localized: "\(removed) séries en moins", bundle: .module))
            }
            if asksRPE, adjusted.targetRPE < planned.targetRPE {
                notes.append(String(localized: "RPE \(decimal(adjusted.targetRPE)) max", bundle: .module))
            }
            if adjusted.restSeconds != planned.restSeconds {
                notes.append(String(localized: "repos \(clock(seconds: adjusted.restSeconds))", bundle: .module))
            }
        }
        guard let first = notes.first else { return nil }
        notes[0] = first.prefix(1).uppercased() + first.dropFirst()
        return notes.joined(separator: ", ")
    }
}

public extension LiveExercise {
    /// The planned values of one of its sets: « 70 kg × 5 », « +10 kg × 8 », « 8 rép. », « 30 s »; `nil` without a value. The
    /// same phrase for the end-of-rest notification and the « série suivante » line of the screen's banner.
    func plannedText(for set: LiveSet) -> String? {
        LiveSessionText.planned(set, of: self)
    }
}
