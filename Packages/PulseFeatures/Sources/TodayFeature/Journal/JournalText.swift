import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Les textes du journal, du carnet et des écarts tags ↔ biométrie. Des fonctions pures.
enum JournalText {
    static func title(_ tag: JournalTag) -> String {
        habitTitle(tag) ?? stateTitle(tag)
    }

    /// A titled group of evening tags on the journal card.
    struct TagGroup {
        let title: String
        let tags: [JournalTag]
    }

    /// « Habitudes » then « État », in catalogue order; « Rien de particulier » stands apart, before them.
    static var tagGroups: [TagGroup] {
        let tags = JournalTag.allCases.filter { $0 != .nothing }
        return [
            TagGroup(title: String(localized: "Habitudes", bundle: .module), tags: tags.filter { habitTitle($0) != nil }),
            TagGroup(title: String(localized: "État", bundle: .module), tags: tags.filter { habitTitle($0) == nil })
        ]
    }

    /// « Alcool, Stress · Anniversaire de Léa » : what a folded card shows, tags then the note; « Rien de noté » without either.
    static func foldedSummary(tags: [JournalTag], note: String?) -> String {
        let parts = [list(tags), JournalEntry.cleanedNote(note)].compactMap { $0 }
        return parts.isEmpty ? String(localized: "Rien de noté", bundle: .module) : parts.joined(separator: " · ")
    }

    /// Les habitudes du soir : alcool, stress, repas, caféine, écrans.
    private static func habitTitle(_ tag: JournalTag) -> String? {
        switch tag {
        case .alcohol: String(localized: "Alcool", bundle: .module)
        case .stress: String(localized: "Stress", bundle: .module)
        case .lateMeal: String(localized: "Repas tardif", bundle: .module)
        case .lateCaffeine: String(localized: "Caféine tardive", bundle: .module)
        case .lateScreen: String(localized: "Écrans tard", bundle: .module)
        default: nil
        }
    }

    /// L'état et le contexte : malade, voyage, sieste, courbatures, nuit dérangée, rien de particulier.
    private static func stateTitle(_ tag: JournalTag) -> String {
        switch tag {
        case .sick: String(localized: "Malade", bundle: .module)
        case .travel: String(localized: "Voyage, décalage", bundle: .module)
        case .nap: String(localized: "Sieste", bundle: .module)
        case .soreness: String(localized: "Courbatures", bundle: .module)
        case .disturbedNight: String(localized: "Nuit dérangée", bundle: .module)
        case .nothing: String(localized: "Rien de particulier", bundle: .module)
        // Jamais atteint : déjà nommés par `habitTitle`.
        case .alcohol, .stress, .lateMeal, .lateCaffeine, .lateScreen: habitTitle(tag) ?? ""
        }
    }

    static func title(_ tag: DetectedTag) -> String {
        switch tag {
        case .lateWorkout: String(localized: "Séance tardive", bundle: .module)
        case .hardSession: String(localized: "Grosse séance", bundle: .module)
        case .longRun: String(localized: "Longue course", bundle: .module)
        }
    }

    static func title(_ factor: ImpactFactor) -> String {
        switch factor {
        case .journal(let tag): title(tag)
        case .detected(let tag): title(tag)
        }
    }

    /// « 8 soirées », suivi de « détecté » pour un tag déduit des séances.
    static func count(_ impact: TagImpact) -> String {
        guard case .detected = impact.factor else { return evenings(impact.taggedCount) }
        return String(localized: "\(evenings(impact.taggedCount)), détecté", bundle: .module)
    }

    /// « Alcool, Stress » ; `nil` sans tag.
    static func list(_ tags: [JournalTag]) -> String? {
        tags.isEmpty ? nil : tags.map(title).joined(separator: ", ")
    }

    /// « 1 soirée », « 8 soirées ».
    static func evenings(_ count: Int) -> String {
        count == 1 ? String(localized: "1 soirée", bundle: .module)
            : String(localized: "\(String(count)) soirées", bundle: .module)
    }

    /// « 14 % » : la valeur absolue de l'écart relatif, arrondie au pour cent (espace fine insécable en français, « 14% » en
    /// anglais).
    static func percent(_ relativeChange: Double) -> String {
        let value = Int((abs(relativeChange) * 100).rounded())
        return PulseLocale.isFrench() ? "\(value)\u{202F}%" : "\(value)%"
    }

    /// « VFC 14 % plus basse », « Sommeil 6 % plus long » ; « VFC à peu près égale » sous 1 %.
    static func effect(_ effect: TagImpactEffect) -> String {
        let value = percent(effect.relativeChange)
        guard Int((abs(effect.relativeChange) * 100).rounded()) != 0 else { return roughlyEqual(effect.metric) }
        return directional(effect.metric, higher: effect.taggedMean > effect.otherMean, value: value)
    }

    private static func roughlyEqual(_ metric: TagImpactMetric) -> String {
        switch metric {
        case .score: String(localized: "Score à peu près égal", bundle: .module)
        case .hrv: String(localized: "VFC à peu près égale", bundle: .module)
        case .restingHeartRate: String(localized: "FC au repos à peu près égale", bundle: .module)
        case .sleep: String(localized: "Sommeil à peu près égal", bundle: .module)
        }
    }

    private static func directional(_ metric: TagImpactMetric, higher: Bool, value: String) -> String {
        switch (metric, higher) {
        case (.score, true): String(localized: "Score \(value) plus haut", bundle: .module)
        case (.score, false): String(localized: "Score \(value) plus bas", bundle: .module)
        case (.hrv, true): String(localized: "VFC \(value) plus haute", bundle: .module)
        case (.hrv, false): String(localized: "VFC \(value) plus basse", bundle: .module)
        case (.restingHeartRate, true): String(localized: "FC au repos \(value) plus haute", bundle: .module)
        case (.restingHeartRate, false): String(localized: "FC au repos \(value) plus basse", bundle: .module)
        case (.sleep, true): String(localized: "Sommeil \(value) plus long", bundle: .module)
        case (.sleep, false): String(localized: "Sommeil \(value) plus court", bundle: .module)
        }
    }

    /// The tags that get their own row: enough evenings to compare, or enough evenings but too few other mornings.
    static func comparable(_ impacts: [TagImpact]) -> [TagImpact] {
        impacts.filter { $0.taggedCount >= TagImpactAnalyzer.minimumCount }
    }

    /// « Alcool 7/10 · Stress 4/10 »: the tags still short of evenings, on one line; `nil` when there are none.
    static func shortOfEvenings(_ impacts: [TagImpact]) -> String? {
        let waiting = impacts.filter { $0.taggedCount < TagImpactAnalyzer.minimumCount }
        guard !waiting.isEmpty else { return nil }
        // No-break spaces inside an item: a line wraps between two tags, never inside one.
        return waiting.map {
            "\(title($0.factor)) \($0.taggedCount)/\(TagImpactAnalyzer.minimumCount)".replacingOccurrences(of: " ", with: "\u{00A0}")
        }
        .joined(separator: " · ")
    }

    /// « Alcool, 7 soirées sur 10. Stress, 4 soirées sur 10. »: the same line for VoiceOver.
    static func shortOfEveningsSpoken(_ impacts: [TagImpact]) -> String {
        impacts.filter { $0.taggedCount < TagImpactAnalyzer.minimumCount }
            .map {
                String(localized: "\(title($0.factor)), \(evenings($0.taggedCount)) sur \(String(TagImpactAnalyzer.minimumCount)).",
                       bundle: .module)
            }
            .joined(separator: " ")
    }

    /// The empty carnet's invitation, with the real threshold (`TagImpactAnalyzer.minimumCount`).
    static var howComparisonStarts: String {
        let count = TagImpactAnalyzer.minimumCount
        return String(localized: """
            Tague tes soirées depuis l'accueil, même les calmes avec « Rien de particulier » : après \(count) soirées avec un \
            même tag, Pulse compare tes lendemains.
            """, bundle: .module)
    }

    /// La phrase d'un tag : ses écarts nets (deux au plus), « peu d'effet », ou ce qu'il manque.
    static func summary(_ impact: TagImpact) -> String {
        guard impact.hasEnoughData else {
            if impact.taggedCount >= TagImpactAnalyzer.minimumCount {
                return String(localized: "Pas encore assez d'autres matins pour comparer.", bundle: .module)
            }
            let progress = "\(impact.taggedCount)/\(TagImpactAnalyzer.minimumCount)"
            return String(localized: "Pas encore assez de soirées pour comparer (\(progress)).", bundle: .module)
        }
        let notable = impact.notableEffects.prefix(2).map(effect)
        guard !notable.isEmpty else {
            return String(localized: "Peu d'effet visible sur tes lendemains.", bundle: .module)
        }
        let joined = notable.joined(separator: ", ")
        switch impact.comparison {
        case .loggedEvenings: return String(localized: "En moyenne le lendemain : \(joined).", bundle: .module)
        case .allMornings:
            return String(localized: "En moyenne le lendemain, face à tous les autres matins : \(joined).", bundle: .module)
        }
    }

    /// « Hier soir : alcool. En moyenne le lendemain : VFC 14 % plus basse (8 soirées). » : la ligne de l'écran « Pourquoi ».
    static func lastEvening(_ impact: TagImpact) -> String {
        let name = title(impact.factor).lowercasedFirst
        let effects = impact.notableEffects.prefix(2).map(effect).joined(separator: ", ")
        let count = evenings(impact.taggedCount)
        return String(localized: "Hier soir : \(name). En moyenne le lendemain : \(effects) (\(count)).", bundle: .module)
    }

    /// « jeudi 19 novembre ».
    static func dayTitle(_ day: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.formatted(style).capitalizedFirst
    }

    /// « VFC 52 ms · FC 54 · Sommeil 7 h 30 » ; `nil` sans aucune valeur brute.
    static func biometry(_ recovery: DailyRecovery) -> String? {
        var parts: [String] = []
        if let hrv = recovery.sdnnMs { parts.append(String(localized: "VFC \(String(Int(hrv.rounded()))) ms", bundle: .module)) }
        if let rhr = recovery.restingHeartRate {
            parts.append(String(localized: "FC \(String(Int(rhr.rounded())))", bundle: .module))
        }
        if let asleep = recovery.asleepMinutes {
            parts.append(String(localized: "Sommeil \(PulseFormat.duration(minutes: asleep))", bundle: .module))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// « Score 72, normal » pour la récupération du matin ; « estimé » quand il vient du check-in.
    static func score(_ recovery: DailyRecovery) -> String {
        let value = String(Int(recovery.score.rounded()))
        return recovery.isEstimated ? String(localized: "Score \(value), estimé", bundle: .module)
            : String(localized: "Score \(value)", bundle: .module)
    }

    /// « Push · 8 000 kg · RPE 8 », « Course · 8,2 km · 45 min » ; en livres et en miles selon les unités de l'app.
    static func session(_ session: WorkoutSession) -> String {
        var parts = [session.title]
        if let meters = session.distanceMeters, meters > 0 {
            parts.append(PulseUnits.current.distance(meters: meters, maxFractionDigits: 1))
        } else if session.tonnageKg > 0 {
            parts.append(PulseUnits.current.weight(session.tonnageKg, maxFractionDigits: 0, grouped: true))
        }
        if let minutes = session.durationMinutes, minutes > 0, session.kind != .strength {
            parts.append(PulseFormat.duration(minutes: Int(minutes.rounded())))
        }
        if let rpe = session.overallRPE {
            parts.append(String(localized: "RPE \(PulseFormat.decimal(rpe, maxFractionDigits: 1))", bundle: .module))
        }
        return parts.joined(separator: " · ")
    }

    /// « Sommeil 3/4, douleur 4/4, motivation 2/4 » : les réponses du check-in, 4 étant le meilleur état.
    static func checkIn(_ checkIn: CheckIn) -> String {
        let sleep = "\(checkIn.answers.sleep)/4"
        let pain = "\(checkIn.answers.pain)/4"
        let motivation = "\(checkIn.answers.motivation)/4"
        return String(localized: "Ressenti : sommeil \(sleep), douleur \(pain), motivation \(motivation)", bundle: .module)
    }

    /// La ligne du carnet dite par VoiceOver, en une phrase.
    static func spokenRow(_ day: CarnetDay, calendar: Calendar) -> String {
        var parts = [dayTitle(day.day, calendar: calendar)]
        if let recovery = day.recovery {
            parts.append(score(recovery))
            if let biometry = biometry(recovery) { parts.append(biometry.replacingOccurrences(of: " · ", with: ", ")) }
        } else if let checkIn = day.checkIn {
            parts.append(Self.checkIn(checkIn))
        }
        parts += day.sessions.map { session($0).replacingOccurrences(of: " · ", with: ", ") }
        if let tags = day.journal.flatMap({ list($0.tags) }) {
            parts.append(String(localized: "Soirée : \(tags)", bundle: .module))
        }
        if let note = day.journal?.note { parts.append(note) }
        return parts.joined(separator: ". ")
    }
}

extension String {
    /// La première lettre en capitale : « Jeudi 19 novembre ».
    var capitalizedFirst: String {
        prefix(1).uppercased() + dropFirst()
    }

    /// La première lettre en minuscule : « alcool » dans une phrase.
    var lowercasedFirst: String {
        prefix(1).lowercased() + dropFirst()
    }
}
