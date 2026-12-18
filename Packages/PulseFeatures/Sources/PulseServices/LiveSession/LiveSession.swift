import Foundation
import PulseDomain
import PulseRecoveryEngine

/// L'état d'une séance en cours. Il est écrit en JSON dans `ActiveSessionSnapshot.payload` après chaque changement
/// (spec M4 §16) ; `formatVersion` permet de refuser un format que cette version ne sait pas lire.
public struct LiveSession: Sendable, Equatable, Codable, Identifiable {
    public static let currentFormat = 1

    public var formatVersion: Int
    public var id: UUID
    public var title: String
    public var startedAt: Date
    public var lastActionAt: Date
    public var programID: UUID?
    public var routineDayID: UUID?
    public var appliedAdjustments: [SessionAdjustment]
    public var refusedAdjustments: [SessionAdjustment]
    /// La règle de hausse du jour : elle sert encore aux exercices ajoutés en séance, après une relance.
    public var policy: ProgressionPolicy
    public var exercises: [LiveExercise]
    public var rest: LiveRest?
    /// La fin d'une séance passée saisie après coup (spec M4 §19.4) : ni repos, ni notification, ni Live Activity, et
    /// l'historique lu est celui d'avant `startedAt`. `nil` en direct ; optionnel, une séance enregistrée avant M4c se relit sans.
    public var pastEndedAt: Date?
    /// Le facteur des charges externes proposées au lancement : 0,9 pendant une semaine de décharge (spec M6 §10). Il vaut
    /// aussi pour les exercices ajoutés ou remplacés en séance. `nil` vaut 1 ; optionnel, une séance enregistrée avant se relit.
    public var loadFactor: Double?
    /// Pendant une décharge, son début : les charges des exercices ajoutés ou remplacés partent des séances d'avant, comme
    /// celles du lancement, pour que la baisse de 10 % ne se cumule pas. `nil` hors décharge.
    public var deloadStartedAt: Date?

    public init(formatVersion: Int = LiveSession.currentFormat, id: UUID = UUID(), title: String, startedAt: Date,
                lastActionAt: Date, programID: UUID? = nil, routineDayID: UUID? = nil,
                appliedAdjustments: [SessionAdjustment] = [], refusedAdjustments: [SessionAdjustment] = [],
                policy: ProgressionPolicy = ProgressionPolicy(allowsIncrease: true), exercises: [LiveExercise] = [],
                rest: LiveRest? = nil, pastEndedAt: Date? = nil, loadFactor: Double? = nil, deloadStartedAt: Date? = nil) {
        self.formatVersion = formatVersion
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.lastActionAt = lastActionAt
        self.programID = programID
        self.routineDayID = routineDayID
        self.appliedAdjustments = appliedAdjustments
        self.refusedAdjustments = refusedAdjustments
        self.policy = policy
        self.exercises = exercises
        self.rest = rest
        self.pastEndedAt = pastEndedAt
        self.loadFactor = loadFactor
        self.deloadStartedAt = deloadStartedAt
    }

    /// Vrai pour une séance passée saisie après coup.
    public var isPastEntry: Bool { pastEndedAt != nil }

    /// L'historique que la séance lit : celui d'avant son début pour une séance passée, tout l'historique en direct.
    public var historyLimit: Date { isPastEntry ? startedAt : .distantFuture }

    /// L'historique d'où partent les charges proposées aux exercices ajoutés ou remplacés : `historyLimit`, ramené au début de
    /// la décharge pendant une décharge.
    public var proposalHistoryLimit: Date { min(historyLimit, deloadStartedAt ?? .distantFuture) }

    /// Le facteur des charges proposées aux exercices ajoutés ou remplacés : celui du lancement.
    public var addedLoadFactor: Double { loadFactor ?? 1 }

    /// Les exercices déjà dans la séance et ceux qu'un remplacement en a retirés : changer d'exercice ne les repropose pas.
    public var usedExercises: Set<ExerciseReference> {
        Set(exercises.map(\.exercise) + exercises.compactMap(\.replacedExercise))
    }

    /// Les séries de travail prévues, échauffement exclu.
    public var plannedWorkingSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter { $0.setType != .warmup }.count }
    }

    /// Les séries de travail validées.
    public var doneWorkingSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter { $0.setType != .warmup && $0.completedAt != nil }.count }
    }

    /// Vrai dès qu'une série est validée, échauffement compris : c'est ce qu'une séance terminée ou abandonnée enregistre. Sans
    /// aucune, il n'y a rien à enregistrer (issue #205).
    public var hasValidatedSet: Bool {
        exercises.contains { $0.sets.contains { $0.completedAt != nil } }
    }

    /// Le tonnage des séries validées (spec M4 §8.2).
    public var tonnageKg: Double {
        exercises.reduce(0) { total, exercise in
            let done = exercise.sets.filter { $0.completedAt != nil }.map { set in
                WorkoutSet(order: 0, exercise: exercise.exercise, exerciseName: exercise.name, setType: set.setType,
                           actualWeightKg: set.weightKg, actualReps: set.reps)
            }
            return total + SessionTonnage.kilograms(of: done, loadKind: { _ in exercise.loadKind })
        }
    }

    /// La première série non validée, dans l'ordre de la séance : `nil` quand il n'en reste aucune.
    public var nextSet: (exerciseIndex: Int, setIndex: Int)? {
        nextSet(after: nil)
    }

    /// La série validée le plus tard, `nil` tant qu'aucune ne l'est.
    public var lastCheckedSet: (exerciseIndex: Int, setIndex: Int)? {
        var last: (position: (exerciseIndex: Int, setIndex: Int), completedAt: Date)?
        for position in orderedSets {
            guard let completedAt = exercises[position.exerciseIndex].sets[position.setIndex].completedAt else { continue }
            if completedAt >= last?.completedAt ?? .distantPast { last = (position, completedAt) }
        }
        return last?.position
    }

    /// La première série non validée qui suit `position` dans l'ordre de la séance, en reprenant au début après la dernière
    /// (spec M4 §15.2) ; sans `position`, la première non validée.
    public func nextSet(after position: (exerciseIndex: Int, setIndex: Int)?) -> (exerciseIndex: Int, setIndex: Int)? {
        let order = orderedSets
        let start = position.flatMap { position in order.firstIndex { $0 == position } }.map { $0 + 1 } ?? 0
        return (order[start...] + order[..<start]).first { exercises[$0.exerciseIndex].sets[$0.setIndex].completedAt == nil }
    }

    /// Toutes les séries dans l'ordre de la séance. Un exercice seul garde ses séries dans leur ordre. Les exercices d'un même
    /// super set font d'abord leurs échauffements, exercice par exercice, puis alternent leurs séries de travail : A1, B1, A2,
    /// B2… Un tour apparie les séries de même rang parmi les séries de travail, pas de même rang brut (issue #203). Un
    /// remplaçant entré en cours de route reprend au tour de l'exercice remplacé (`roundOffset`) ; ses échauffements passent
    /// juste avant sa première série de travail, pas avant les tours déjà faits.
    private var orderedSets: [(exerciseIndex: Int, setIndex: Int)] {
        var order: [(exerciseIndex: Int, setIndex: Int)] = []
        var start = 0
        while start < exercises.count {
            let block = block(containing: start)
            if block.count == 1 {
                order += exercises[start].sets.indices.map { (start, $0) }
            } else {
                order += orderedSets(ofSuperset: block)
            }
            start = block.upperBound
        }
        return order
    }

    private func orderedSets(ofSuperset block: Range<Int>) -> [(exerciseIndex: Int, setIndex: Int)] {
        var order: [(exerciseIndex: Int, setIndex: Int)] = []
        let lanes = block.map { index in
            (index: index, offset: roundOffset(of: index), warmups: exercises[index].sets.indices.filter { !isWorking($0, of: index) },
             working: exercises[index].sets.indices.filter { isWorking($0, of: index) })
        }
        for lane in lanes where lane.offset == 0 || lane.working.isEmpty {
            order += lane.warmups.map { (lane.index, $0) }
        }
        for round in 0..<(lanes.map { $0.offset + $0.working.count }.max() ?? 0) {
            for lane in lanes where lane.working.indices.contains(round - lane.offset) {
                if round == lane.offset, lane.offset > 0 { order += lane.warmups.map { (lane.index, $0) } }
                order.append((lane.index, lane.working[round - lane.offset]))
            }
        }
        return order
    }

    /// Les tours du super set déjà faits avant la première série de travail de l'exercice : 0, sauf pour un remplaçant.
    /// Borné des deux côtés : une valeur négative ou énorme, lue d'un JSON abîmé, ne casse ni ne ralentit l'ordre des séries.
    private func roundOffset(of exerciseIndex: Int) -> Int {
        min(max(0, exercises[exerciseIndex].roundOffset ?? 0), Self.maxRoundOffset)
    }

    /// Aucun super set ne fait autant de tours.
    static let maxRoundOffset = 100

    private func isWorking(_ setIndex: Int, of exerciseIndex: Int) -> Bool {
        exercises[exerciseIndex].sets[setIndex].setType != .warmup
    }

    /// L'exercice seul, ou les exercices voisins du même super set.
    func block(containing index: Int) -> Range<Int> {
        guard let group = exercises[index].supersetGroup else { return index..<(index + 1) }
        var start = index
        while start > 0, exercises[start - 1].supersetGroup == group { start -= 1 }
        var end = index + 1
        while end < exercises.count, exercises[end].supersetGroup == group { end += 1 }
        return start..<end
    }

    /// Le tour d'une série dans son super set : son rang parmi les séries de travail de l'exercice. `nil` pour un échauffement,
    /// qui passe avant le premier tour.
    func round(ofSet setIndex: Int, in exerciseIndex: Int) -> Int? {
        guard isWorking(setIndex, of: exerciseIndex) else { return nil }
        return roundOffset(of: exerciseIndex) + exercises[exerciseIndex].sets[..<setIndex].count(where: { $0.setType != .warmup })
    }

    /// Vrai quand la série de travail du tour `round` reste à faire sur l'exercice ; faux s'il n'a pas autant de séries.
    func isRoundPending(_ round: Int, in exerciseIndex: Int) -> Bool {
        let working = exercises[exerciseIndex].sets.filter { $0.setType != .warmup }
        let rank = round - roundOffset(of: exerciseIndex)
        return working.indices.contains(rank) && working[rank].completedAt == nil
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Rend `nil` pour un format inconnu ou un JSON illisible : l'appelant propose alors d'abandonner la séance.
    public static func decode(_ data: Data) -> LiveSession? {
        struct Header: Decodable { var formatVersion: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.formatVersion == currentFormat else {
            return nil
        }
        return try? JSONDecoder().decode(LiveSession.self, from: data)
    }
}

public struct LiveExercise: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var exercise: ExerciseReference
    public var name: String
    public var loadKind: LoadKind
    public var tracksDuration: Bool
    public var isBarbell: Bool
    public var incrementKg: Double
    public var supersetGroup: Int?
    /// Le repos de la routine, avec le supplément du jour.
    public var restSeconds: Int
    public var rpeCap: Double?
    /// Ce que le jour a changé, ou la raison de la hausse (spec M4 §14.3).
    public var dayNote: String?
    /// « Dernière fois 70 × 5 · 5 ».
    public var lastTimeText: String?
    /// La même chose dite à VoiceOver : « Dernière fois : 70 kilos, 5 répétitions, puis 5 répétitions ». Optionnel : une
    /// séance enregistrée avant M8 se relit sans.
    public var lastTimeSpoken: String?
    /// How many sets `lastTimeText` sums up. Optional: a session saved before decodes without it and keeps its line.
    public var lastTimeSetCount: Int?
    public var note: String?
    public var sets: [LiveSet]
    /// L'échauffement automatique de l'exercice, pour le recalculer quand la première charge de travail change ; `nil` quand
    /// Pulse ne l'échauffe pas. Optionnel : une séance enregistrée avant M4c se relit sans.
    public var warmupPlan: LiveWarmupPlan?
    /// L'exercice que celui-ci remplace depuis le menu « Remplacer », et pourquoi (spec M4 §19.3). Optionnels, comme
    /// `warmupPlan`.
    public var replacedExercise: ExerciseReference?
    public var replacementReason: ReplacementReason?
    /// La baisse des charges du jour (reprise après une pause, échecs répétés), tant qu'elle n'est pas remise. Optionnelle :
    /// une séance enregistrée avant se relit sans.
    public var loadDrop: LiveLoadDrop?
    /// La barre de l'exercice, retenue ou devinée, s'il se charge en disques (issue #153). Optionnelle, comme `loadDrop`.
    public var barType: BarType?
    /// Faux quand l'exercice ne demande pas le RPE (issue #153) ; `nil` le demande, comme une séance enregistrée avant.
    public var rpeEnabled: Bool?
    /// L'objectif à long terme de la fiche (issue #150), figé au lancement s'il n'était pas encore atteint : la série qui
    /// l'atteint porte sa marque. Optionnel : une séance enregistrée avant se relit sans.
    public var longTermGoal: LongTermGoal?
    /// Pour un remplaçant entré dans un super set en cours : les tours que l'exercice remplacé avait déjà faits. Sa première
    /// série de travail est celle du tour suivant, pas du premier. `nil` vaut 0 ; optionnel, comme `loadDrop`.
    public var roundOffset: Int?
    /// Faux pour une machine de cardio : la série n'a pas de colonne de charge. `nil` la montre, comme une séance enregistrée
    /// avant.
    public var tracksLoad: Bool?

    /// Vrai quand la ligne de série montre la case du RPE.
    public var asksRPE: Bool {
        rpeEnabled ?? true
    }

    /// Vrai quand la ligne de série montre la case de la charge.
    public var showsLoad: Bool {
        tracksLoad ?? true
    }

    /// True when the « Précédent » column already shows every set of last time, so the « Dernière fois » line would add
    /// nothing. False without the count, or as soon as last time had more sets than the column shows (a set deleted during
    /// the session, a shorter session today).
    public var previousColumnShowsLastTime: Bool {
        guard let count = lastTimeSetCount, count > 0 else { return false }
        return sets.filter { $0.previous != nil }.count >= count
    }

    public init(id: UUID = UUID(), exercise: ExerciseReference, name: String, loadKind: LoadKind, tracksDuration: Bool,
                isBarbell: Bool, incrementKg: Double, supersetGroup: Int? = nil, restSeconds: Int, rpeCap: Double? = nil,
                dayNote: String? = nil, lastTimeText: String? = nil, lastTimeSpoken: String? = nil,
                lastTimeSetCount: Int? = nil, note: String? = nil, sets: [LiveSet],
                warmupPlan: LiveWarmupPlan? = nil, replacedExercise: ExerciseReference? = nil,
                replacementReason: ReplacementReason? = nil, loadDrop: LiveLoadDrop? = nil, barType: BarType? = nil,
                rpeEnabled: Bool? = nil, longTermGoal: LongTermGoal? = nil, tracksLoad: Bool? = nil) {
        self.id = id
        self.exercise = exercise
        self.name = name
        self.loadKind = loadKind
        self.tracksDuration = tracksDuration
        self.isBarbell = isBarbell
        self.incrementKg = incrementKg
        self.supersetGroup = supersetGroup
        self.restSeconds = restSeconds
        self.rpeCap = rpeCap
        self.dayNote = dayNote
        self.lastTimeText = lastTimeText
        self.lastTimeSpoken = lastTimeSpoken
        self.lastTimeSetCount = lastTimeSetCount
        self.note = note
        self.sets = sets
        self.warmupPlan = warmupPlan
        self.replacedExercise = replacedExercise
        self.replacementReason = replacementReason
        self.loadDrop = loadDrop
        self.barType = barType
        self.rpeEnabled = rpeEnabled
        self.longTermGoal = longTermGoal
        self.tracksLoad = tracksLoad
    }
}

/// Comment l'échauffement d'un exercice se calcule (spec M4 §8.3) : l'arrondi de ses charges et le nombre maximal de séries.
public struct LiveWarmupPlan: Sendable, Equatable, Codable {
    public var rounding: WeightRounding
    /// `warmupSetCount` des réglages de l'exercice ; `nil` garde toutes les séries.
    public var maxCount: Int?

    public init(rounding: WeightRounding, maxCount: Int?) {
        self.rounding = rounding
        self.maxCount = maxCount
    }
}

/// Une série en séance. Tant que `isEdited` est faux, `weightKg`, `reps` et `durationSeconds` valent la proposition.
public struct LiveSet: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var setType: SetType
    /// La même série la dernière fois : « 70 × 5 ».
    public var previous: String?
    /// La même chose dite à VoiceOver : « 70 kilos, 5 répétitions ». Optionnel : une séance enregistrée avant M8 se relit
    /// sans.
    public var previousSpoken: String?
    public var proposed: ProposedSet
    /// L'objectif du jour, figé au lancement de la séance (Overload, `SPEC.md` §7.10) : la proposition de Pulse pour une série
    /// de travail d'un exercice déjà fait. `nil` au premier passage sur l'exercice, pour une série ajoutée en séance et pour un
    /// échauffement. Il ne suit ni la proposition qui change en séance (charge reportée, série suivante préremplie), ni le
    /// type de la série. Optionnel : une séance en cours enregistrée avant se relit sans objectif.
    public var goal: ProposedSet?
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?
    /// La distance d'une série de cardio, en mètres, toujours tapée à la main : Pulse ne la propose pas. Optionnelle : une
    /// séance enregistrée avant se relit sans.
    public var distanceMeters: Double?
    public var rpe: Double?
    /// Vrai quand une valeur a été changée à la main.
    public var isEdited: Bool
    public var completedAt: Date?

    public init(id: UUID = UUID(), setType: SetType = .working, previous: String? = nil, previousSpoken: String? = nil,
                proposed: ProposedSet, weightKg: Double? = nil, reps: Int? = nil, durationSeconds: Int? = nil,
                rpe: Double? = nil, isEdited: Bool = false, completedAt: Date? = nil, goal: ProposedSet? = nil,
                distanceMeters: Double? = nil) {
        self.id = id
        self.setType = setType
        self.previous = previous
        self.previousSpoken = previousSpoken
        self.proposed = proposed
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.isEdited = isEdited
        self.completedAt = completedAt
        self.goal = goal
    }

    /// Une série qui prend les valeurs de sa proposition.
    public init(proposed: ProposedSet, previous: String?, previousSpoken: String? = nil) {
        self.init(previous: previous, previousSpoken: previousSpoken, proposed: proposed, weightKg: proposed.weightKg,
                  reps: proposed.reps, durationSeconds: proposed.durationSeconds)
    }
}

/// Le chrono de repos en cours.
public struct LiveRest: Sendable, Equatable, Codable {
    public var startedAt: Date
    public var endsAt: Date
    public var exerciseID: UUID

    public init(startedAt: Date, endsAt: Date, exerciseID: UUID) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.exerciseID = exerciseID
    }
}
