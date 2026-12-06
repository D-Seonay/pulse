import Foundation
import PulseDomain

/// Tient à jour le cache des meilleurs segments des courses (5 km, 10 km, semi) : au passage du jour, chaque course Pulse qui a
/// un tracé, et chaque course d'Apple Santé quand la source sait lire son parcours, est calculée une fois si elle n'a pas encore
/// d'entrée, et les séances disparues sont oubliées. Les Stats et le Profil lisent ensuite le cache sans relire les parcours.
public struct RunBestEffortIndex: Sendable {
    private let workouts: any WorkoutRepository
    private let tracks: any RunTrackRepository
    private let store: any RunBestEffortStore
    private let health: (any HealthRunPathSource)?

    /// Sans `health`, les courses d'Apple Santé ne sont pas lues : leurs records restent à l'allure moyenne.
    public init(workouts: any WorkoutRepository, tracks: any RunTrackRepository, store: any RunBestEffortStore,
                health: (any HealthRunPathSource)? = nil) {
        self.workouts = workouts
        self.tracks = tracks
        self.store = store
        self.health = health
    }

    /// Au-delà de ce délai après la course, un tracé absent n'arrivera plus d'iCloud : la course est retenue comme traitée.
    public static let missingTrackGrace: TimeInterval = 3 * 86_400

    /// Le nombre de courses d'Apple Santé lues par passage, des plus récentes aux plus anciennes : un premier passage sur des
    /// années de courses se répartit sur les suivants.
    public static let healthRunsPerPass = 30

    /// Calcule les courses manquantes et rend leur nombre. Une lecture qui échoue laisse le cache tel quel : la course est
    /// retentée au passage suivant. Une course sans tracé ni échantillons utilisables est retenue avec une liste vide (ses records
    /// restent à l'allure moyenne), pour ne pas être relue à chaque passage.
    @discardableResult
    public func refresh(now: Date) async -> Int {
        // Le cache est lu avant les séances : une course finie entre les deux lectures, déjà rangée dans le cache avec ses points
        // bruts, n'est pas prise pour une séance disparue.
        let cached = await store.all()
        // Les en-têtes suffisent (genre, statut, source, distance, dates) : aucune série n'est lue à chaque passage (#214).
        guard let sessions = try? await workouts.sessionHeaders(from: .distantPast, to: .distantFuture) else { return 0 }
        let completed = sessions.filter { $0.kind == .run && $0.status == .completed }
        let runs = completed.filter { $0.source == .pulse }
        let healthRuns = health == nil ? [] : completed.filter { $0.source == .appleHealth && $0.healthKitUUID != nil }
        let gone = Set(cached.keys).subtracting((runs + healthRuns).map(\.id))
        if !gone.isEmpty { await store.remove(gone) }

        var computed: [RunBestEfforts] = []
        for run in runs where cached[run.id] == nil {
            // Sous 5 km, aucun segment à chercher : le tracé n'est pas lu.
            guard let meters = run.distanceMeters, meters >= Self.distances[0] else { continue }
            let fetched: RunTrack?
            do {
                fetched = try await tracks.track(for: run.id)
            } catch {
                continue
            }
            if let track = fetched, track.points.count >= 2 {
                computed.append(Self.efforts(of: track, session: run))
            } else if fetched != nil || now.timeIntervalSince(run.endedAt ?? run.startedAt) > Self.missingTrackGrace {
                // Un tracé sans assez de points, ou absent trop longtemps après la course : rien à chercher, une fois pour toutes.
                computed.append(RunBestEfforts(id: run.id, efforts: []))
            }
            // Sinon le tracé n'est pas encore arrivé d'iCloud : la course est relue au passage suivant.
        }
        computed += await healthEfforts(healthRuns.filter { cached[$0.id] == nil })
        // Une course finie pendant le passage a pu ranger entre-temps ses segments, plus justes (points bruts) : ils restent.
        let latest = computed.isEmpty ? [:] : await store.all()
        computed.removeAll { latest[$0.id] != nil }
        if !computed.isEmpty { await store.save(computed) }
        return computed.count
    }

    /// Les meilleurs segments des courses d'Apple Santé pas encore calculées, au plus `healthRunsPerPass` par passage. Un
    /// entraînement disparu d'Apple Santé, ou sans parcours, est retenu avec une liste vide.
    private func healthEfforts(_ runs: [WorkoutSession]) async -> [RunBestEfforts] {
        guard let health else { return [] }
        var computed: [RunBestEfforts] = []
        var reads = 0
        for run in runs.sorted(by: { $0.startedAt > $1.startedAt }) {
            guard let uuid = run.healthKitUUID, let meters = run.distanceMeters, meters >= Self.distances[0] else { continue }
            guard reads < Self.healthRunsPerPass else { break }
            reads += 1
            let path: HealthRunPath?
            do {
                path = try await health.runPath(healthKitUUID: uuid)
            } catch {
                continue
            }
            computed.append(Self.efforts(of: path ?? HealthRunPath(), session: run))
        }
        return computed
    }

    /// Les distances cherchées, de la plus courte à la plus longue.
    public static var distances: [Double] { RunDistance.allCases.map(\.rawValue) }

    /// Les meilleurs segments d'une suite d'instants ; une distance non couverte est omise.
    public static func efforts(sessionID: UUID, samples: [RunSegmentSample]) -> RunBestEfforts {
        RunBestEfforts(id: sessionID, efforts: distances.compactMap { meters in
            RunSegments.fastest(meters: meters, in: samples).map { RunBestEffort(meters: meters, seconds: $0) }
        })
    }

    /// Les meilleurs segments d'un tracé enregistré. Le tracé ne garde pas les pauses : un segment qui en traverse une compte
    /// leur durée, et la distance parcourue pendant une pause est écartée (pas trop rapide pour une course, tracé raccourci à la
    /// distance de la séance). Le segment est donc au pire plus lent que la réalité, jamais plus rapide.
    public static func efforts(of track: RunTrack, session: WorkoutSession) -> RunBestEfforts {
        efforts(sessionID: session.id, samples: RunSegments.samples(from: track.points, totalMeters: session.distanceMeters,
                                                                     maxSpeed: RunTrackBuilder.maxSpeed))
    }

    /// Les meilleurs segments d'une course d'Apple Santé : depuis ses échantillons de distance, sinon depuis son tracé, raccourci
    /// à la distance de la séance. Une pause compte en temps : le segment est au pire plus lent que la réalité, jamais plus rapide.
    public static func efforts(of path: HealthRunPath, session: WorkoutSession) -> RunBestEfforts {
        let distances = RunSegments.samples(from: path.distances, maxSpeed: RunTrackBuilder.maxSpeed)
        // Un seul échantillon (deux instants) sur toute la sortie ne dit que son allure moyenne : il ne fait pas un segment.
        let samples = distances.count > 2
            ? distances
            : RunSegments.samples(from: path.route, totalMeters: session.distanceMeters, maxSpeed: RunTrackBuilder.maxSpeed)
        return efforts(sessionID: session.id, samples: samples)
    }
}

/// Le cache dans `UserDefaults`, une seule clé en JSON : quelques durées par course, sans position. Seul le nom de la suite est
/// retenu (`UserDefaults` n'est pas `Sendable`) ; la suppression totale vide la suite en entier. Un acteur : deux écritures ne
/// se marchent pas dessus.
public actor UserDefaultsRunBestEffortStore: RunBestEffortStore {
    static let key = "pulse.runBestEfforts.v1"
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func all() async -> [UUID: RunBestEfforts] {
        load()
    }

    private func load() -> [UUID: RunBestEfforts] {
        guard let data = defaults.data(forKey: Self.key),
              let list = try? JSONDecoder().decode([RunBestEfforts].self, from: data) else { return [:] }
        return Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func save(_ efforts: [RunBestEfforts]) async {
        var stored = load()
        for effort in efforts { stored[effort.id] = effort }
        write(stored)
    }

    public func remove(_ sessionIDs: Set<UUID>) async {
        var stored = load()
        for id in sessionIDs { stored[id] = nil }
        write(stored)
    }

    private func write(_ stored: [UUID: RunBestEfforts]) {
        let list = stored.values.sorted { $0.id.uuidString < $1.id.uuidString }
        guard let data = try? JSONEncoder().encode(list) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
