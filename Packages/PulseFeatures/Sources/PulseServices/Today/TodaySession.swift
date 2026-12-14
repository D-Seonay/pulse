import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// La séance du jour : celle du programme, ajustée au score, ou rétablie si l'utilisateur a gardé l'originale.
public struct TodaySession: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case planned, adjusted, restored
    }

    public var plannedDay: PlannedDay
    public var adjusted: AdjustedSession?
    public var originalChosen: Bool
    /// Vrai pendant une semaine de décharge acceptée ou prévue par le bloc : le jour de musculation perd 40 % de ses séries
    /// (spec M6 §10, #247).
    public var isDeload: Bool
    /// Ce que les douleurs en cours ont changé au jour prévu (#245) : `plannedDay` est déjà sans les exercices écartés.
    public var painChanges: [PainChange]
    /// La semaine du bloc du programme actif (#247) ; `nil` sans bloc en cours.
    public var block: BlockToday?
    /// La catégorie du score du jour ; `nil` sans score.
    public var category: RecoveryCategory?

    /// `recovery` est le score du jour : nul avant 4 h ou tant qu'aucun score n'existe. Les consignes s'appliquent dans l'ordre
    /// de `BlockSchedule` : les douleurs (`painChanges`, déjà retirées ou remplacées dans `plannedDay`), puis la décharge, ou à
    /// défaut l'intensification du bloc, puis le score, qui ajuste le jour ainsi obtenu.
    public init(plannedDay: PlannedDay, recovery: DailyRecovery?, deload: Bool = false, painChanges: [PainChange] = [],
                block: BlockToday? = nil) {
        self.plannedDay = plannedDay
        self.painChanges = painChanges
        self.block = block
        isDeload = deload && plannedDay.routineDay?.kind == .strength
        let base = plannedDay.routineDay.map { Self.base(of: $0, deload: deload, block: block) }
        adjusted = recovery.flatMap { recovery in
            base.map { SessionAdjuster.adjust($0, category: recovery.category) }
        }
        originalChosen = recovery?.originalSessionChosen == true
        category = recovery?.category
    }

    /// Vrai quand l'allure cible d'une sortie facile ou longue glisse de 10 s/km : fatigue modérée, sauf si la séance d'origine
    /// a été rétablie (elle part alors telle que prévue).
    public var easesRunPace: Bool {
        category == .moderateFatigue && status != .restored
    }

    /// La même séance sous un autre score : le jour prévu, la décharge (`deload`, sinon celle de la séance), les douleurs et le
    /// bloc restent.
    public func rescored(_ recovery: DailyRecovery?, deload: Bool? = nil) -> TodaySession {
        TodaySession(plannedDay: plannedDay, recovery: recovery, deload: deload ?? isDeload, painChanges: painChanges, block: block)
    }

    /// Le jour prévu après la décharge, ou à défaut l'intensification du bloc ; avant le score.
    private static func base(of day: RoutineDay, deload: Bool, block: BlockToday?) -> RoutineDay {
        if deload { return DeloadAdjuster.apply(day).day }
        if block?.isIntensification == true { return BlockAdjuster.intensify(day).day }
        return day
    }

    /// Vrai pendant la semaine de décharge prévue du bloc ; faux pour une décharge anticipée (ACWR).
    public var isPlannedDeload: Bool {
        isDeload && block?.isPlannedDeload == true
    }

    /// La consigne de la semaine d'intensification quand elle change la séance : pas pendant une décharge, ni un jour de course,
    /// ni quand aucun RPE ne peut monter.
    public var intensification: SessionAdjustment? {
        guard !isDeload, block?.isIntensification == true, let day = originalDay else { return nil }
        return BlockAdjuster.intensify(day).adjustments.first
    }

    /// Planifiée tant qu'aucun ajustement ne s'applique (pas de score, repos, ou score optimal) ; rétablie seulement s'il y en avait un.
    public var status: Status {
        guard let adjusted, !adjusted.adjustments.isEmpty else { return .planned }
        return originalChosen ? .restored : .adjusted
    }

    public var originalDay: RoutineDay? { plannedDay.routineDay }

    /// Le jour prévu, allégé pendant une décharge ou intensifié par le bloc : ce que « Séance d'origine » démarre.
    public var baseDay: RoutineDay? {
        originalDay.map { Self.base(of: $0, deload: isDeload, block: block) }
    }

    /// Le jour à faire : l'ajusté tant que l'ajustement tient, le jour prévu (allégé pendant une décharge) sinon.
    public var activeDay: RoutineDay? {
        status == .adjusted ? adjusted?.day : baseDay
    }

    /// Vrai si la séance est allégée : en décharge, ou ajustée avec au moins un ajustement autre que le repos conseillé.
    public var isLightened: Bool {
        if isDeload { return true }
        guard status == .adjusted, let adjusted else { return false }
        return adjusted.adjustments.contains { $0.kind != .rest }
    }

    public var title: String? {
        guard let day = originalDay else { return nil }
        switch day.kind {
        case .run:
            return day.runType?.localizedName ?? day.name
        case .strength:
            if isDeload { return String(localized: "\(day.name), décharge", bundle: .module) }
            guard status == .adjusted, adjusted?.isVolumeReduced == true else { return day.name }
            return String(localized: "\(day.name), volume allégé", bundle: .module)
        }
    }
}
