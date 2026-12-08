import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Les séances faites face à celles prévues pour une discipline de la semaine.
public struct WeekReviewTally: Sendable, Equatable {
    public var done: Int
    public var planned: Int

    public init(done: Int, planned: Int) {
        self.done = done
        self.planned = planned
    }

    /// Ni faite ni prévue : la discipline ne s'affiche pas.
    public var isEmpty: Bool { done == 0 && planned == 0 }
}

/// Un groupe musculaire et ses séries pondérées de la semaine (1 par série de travail en muscle principal, 0,5 en secondaire,
/// comme la vue Muscles).
public struct WeekReviewGroup: Sendable, Equatable, Identifiable {
    public var group: MuscleGroup
    public var sets: Double

    public var id: MuscleGroup { group }

    public init(group: MuscleGroup, sets: Double) {
        self.group = group
        self.sets = sets
    }
}

/// Une séance prévue de la semaine suivante, d'après la semaine datée du Planning.
public struct WeekReviewPlannedDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var name: String
    public var kind: RoutineDayKind

    public var id: Date { date }

    public init(date: Date, name: String, kind: RoutineDayKind) {
        self.date = date
        self.name = name
        self.kind = kind
    }
}

/// La décharge de la semaine suivante : acceptée (elle court encore lundi), ou proposée à l'accueil en ce moment.
public enum WeekReviewDeload: Sendable, Equatable {
    case planned(until: Date)
    case proposed
}

/// L'aperçu de la semaine suivante : ses séances prévues et sa décharge éventuelle.
public struct WeekReviewNextWeek: Sendable, Equatable {
    /// Le lundi de la semaine suivante, à minuit.
    public var weekStart: Date
    public var days: [WeekReviewPlannedDay]
    public var deload: WeekReviewDeload?

    public init(weekStart: Date, days: [WeekReviewPlannedDay], deload: WeekReviewDeload?) {
        self.weekStart = weekStart
        self.days = days
        self.deload = deload
    }
}

/// Le ton du bilan : une semaine vide ou presque (vacances, maladie) se dit avec douceur, jamais comme un échec.
public enum WeekReviewTone: Sendable, Equatable {
    /// Aucune séance, ou une seule quand au moins trois étaient prévues.
    case quiet
    /// Des séances faites, pas toutes celles prévues (ou sans programme).
    case steady
    /// Toutes les séances prévues sont faites.
    case complete
}

/// Le bilan d'une semaine du lundi au dimanche, la semaine du Planning (`WeekSchedule.weekStart`). Calculé à la volée, jamais
/// stocké : ses chiffres viennent des mêmes fonctions que les vues Stats, sur la semaine seule.
public struct WeekReview: Sendable, Equatable, Identifiable {
    /// Le lundi de la semaine, à minuit.
    public var weekStart: Date
    /// Vrai tant que la semaine n'est pas finie (le bilan lu un dimanche avant minuit).
    public var isInProgress: Bool
    public var strength: WeekReviewTally
    public var run: WeekReviewTally
    /// Les séries hors échauffement des séances de musculation terminées (vue Séances).
    public var workingSets: Int
    /// Le tonnage des séances de musculation comptées (vue Charge).
    public var tonnageKg: Double
    /// Les trois groupes musculaires les plus travaillés, du plus au moins travaillé.
    public var topGroups: [WeekReviewGroup]
    /// Les séries pondérées par muscle (vue Muscles), pour la carte musculaire de l'image partagée.
    public var muscleWeights: [Muscle: Double]
    /// Les mètres courus (vue Charge).
    public var runMeters: Double
    /// Le sommeil moyen par nuit mesurée, en minutes (vue Biométrie) ; `nil` sans nuit mesurée.
    public var sleepMinutes: Double?
    public var sleepGoalMinutes: Int
    /// Le score moyen de la semaine, et celui de la semaine d'avant (vue Biométrie) ; `nil` sans score.
    public var score: StatsComparison?
    /// Les records de force battus dans la semaine, du plus récent au plus ancien, `RecentRecords.maximumLines` au plus.
    public var records: [RecentRecordLine]
    /// Le nombre d'exercices qui ont battu un record dans une séance de la semaine (sans plafond).
    public var recordCount: Int
    /// Les meilleurs temps de course posés dans la semaine (5 km, 10 km, semi).
    public var runRecords: [RunBest]
    /// `nil` quand la semaine suivante est déjà passée (un ancien bilan).
    public var nextWeek: WeekReviewNextWeek?

    public var id: Date { weekStart }

    public init(weekStart: Date, isInProgress: Bool, strength: WeekReviewTally, run: WeekReviewTally, workingSets: Int,
                tonnageKg: Double, topGroups: [WeekReviewGroup], muscleWeights: [Muscle: Double], runMeters: Double,
                sleepMinutes: Double?, sleepGoalMinutes: Int, score: StatsComparison?, records: [RecentRecordLine],
                recordCount: Int, runRecords: [RunBest], nextWeek: WeekReviewNextWeek?) {
        self.weekStart = weekStart
        self.isInProgress = isInProgress
        self.strength = strength
        self.run = run
        self.workingSets = workingSets
        self.tonnageKg = tonnageKg
        self.topGroups = topGroups
        self.muscleWeights = muscleWeights
        self.runMeters = runMeters
        self.sleepMinutes = sleepMinutes
        self.sleepGoalMinutes = sleepGoalMinutes
        self.score = score
        self.records = records
        self.recordCount = recordCount
        self.runRecords = runRecords
        self.nextWeek = nextWeek
    }

    public var sessionsDone: Int { strength.done + run.done }
    public var sessionsPlanned: Int { strength.planned + run.planned }
    /// Les records de force et de course de la semaine.
    public var totalRecords: Int { recordCount + runRecords.count }

    public var tone: WeekReviewTone {
        Self.tone(done: sessionsDone, planned: sessionsPlanned)
    }

    /// Calme sans séance, ou avec une seule quand au moins trois étaient prévues ; complète quand tout ce qui était prévu est
    /// fait ; régulière sinon.
    public static func tone(done: Int, planned: Int) -> WeekReviewTone {
        if done == 0 || (done == 1 && planned >= 3) { return .quiet }
        if planned > 0 && done >= planned { return .complete }
        return .steady
    }

    /// L'écart du score moyen avec la semaine d'avant, en points ; `nil` sans l'une des deux moyennes.
    public var scoreChange: Double? {
        guard let score, let previous = score.previous else { return nil }
        return score.value - previous
    }
}

/// Ce que lit le bilan : le profil et le programme, les séances (tout l'historique, pour les records et la décharge), les scores
/// depuis la semaine d'avant, les lignes de la semaine datée de la semaine et de la suivante, les exercices et les meilleurs
/// segments des courses.
public struct WeekReviewInput: Sendable {
    public var profile: UserProfile?
    public var program: Program?
    public var sessions: [WorkoutSession]
    public var recoveries: [DailyRecovery]
    public var overrides: [ScheduledDay]
    public var directory: ExerciseDirectory
    public var runEfforts: [UUID: RunBestEfforts]
    /// La charge des autres entraînements d'Apple Santé, pour la décharge proposée (comme à l'accueil).
    public var extraLoad: [LoadSession]

    public init(profile: UserProfile?, program: Program?, sessions: [WorkoutSession], recoveries: [DailyRecovery],
                overrides: [ScheduledDay] = [], directory: ExerciseDirectory, runEfforts: [UUID: RunBestEfforts] = [:],
                extraLoad: [LoadSession] = []) {
        self.profile = profile
        self.program = program
        self.sessions = sessions
        self.recoveries = recoveries
        self.overrides = overrides
        self.directory = directory
        self.runEfforts = runEfforts
        self.extraLoad = extraLoad
    }
}
