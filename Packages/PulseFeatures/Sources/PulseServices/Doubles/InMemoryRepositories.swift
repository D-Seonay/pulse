import Foundation
import PulseDomain

/// In-memory fakes of the SwiftData repositories, with the same observable semantics: `RepositoryContract` runs the same
/// checks on them and on the real repositories (#216). Two gaps remain, intended or out of a fake's reach: `updatedAt`
/// stays what it is given (the real repository sets the write time there, service tests compare it to their clock), and
/// deleting a session does not take its track or its photos, which live in other fakes.

public actor InMemoryProfileRepository: ProfileRepository {
    private var profiles: [UserProfile] = []
    private var deletedIDs: Set<UUID> = []

    public init() {}

    public func load() async throws -> UserProfile? {
        current()
    }

    public func save(_ profile: UserProfile) async throws {
        store(profile)
    }

    /// Soft delete: the profile stays stored but is no longer returned.
    public func delete(id: UUID) async throws {
        if profiles.contains(where: { $0.id == id }) {
            deletedIDs.insert(id)
        }
    }

    /// No suspension between the read and the write: the actor serializes updates. `updatedAt` stays what `transform` sets, so
    /// tests compare it to their clock.
    @discardableResult
    public func update(_ transform: @Sendable (inout UserProfile) throws -> Void) async throws -> ProfileUpdate? {
        guard let before = current() else { return nil }
        var after = before
        try transform(&after)
        guard after != before else { return ProfileUpdate(before: before, after: before) }
        store(after)
        return ProfileUpdate(before: before, after: after)
    }

    private func current() -> UserProfile? {
        profiles.filter { !deletedIDs.contains($0.id) }.min { lhs, rhs in
            lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private func store(_ profile: UserProfile) {
        deletedIDs.remove(profile.id)
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
    }
}

public actor InMemoryProgramRepository: ProgramRepository {
    private var stored: [Program] = []
    private var deletedIDs: Set<UUID> = []

    public init() {}

    public func programs(includeArchived: Bool) async throws -> [Program] {
        stored
            .filter { !deletedIDs.contains($0.id) && (includeArchived || !$0.isArchived) }
            .sorted { lhs, rhs in lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.name < rhs.name }
    }

    public func program(id: UUID) async throws -> Program? {
        deletedIDs.contains(id) ? nil : stored.first { $0.id == id }
    }

    /// Replaces the whole program, days and exercises included.
    public func save(_ program: Program) async throws {
        deletedIDs.remove(program.id)
        if let index = stored.firstIndex(where: { $0.id == program.id }) {
            stored[index] = program
        } else {
            stored.append(program)
        }
    }

    public func delete(id: UUID) async throws {
        if stored.contains(where: { $0.id == id }) {
            deletedIDs.insert(id)
        }
    }
}

/// One record per local day: the day is normalized with `calendar`, `save` replaces while keeping `id` and `createdAt`.
public actor InMemoryRecoveryRepository: RecoveryRepository {
    private let calendar: Calendar
    private var recoveries: [Date: DailyRecovery] = [:]
    private var checkInsByDay: [Date: CheckIn] = [:]

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    public func dailyRecoveries(from: Date, to: Date) async throws -> [DailyRecovery] {
        recoveries.values.filter { $0.day >= from && $0.day < to }.sorted { $0.day < $1.day }
    }

    public func save(_ recovery: DailyRecovery) async throws {
        var stamped = recovery
        stamped.day = calendar.startOfDay(for: recovery.day)
        if let existing = recoveries[stamped.day] {
            stamped.id = existing.id
            stamped.createdAt = existing.createdAt
        }
        recoveries[stamped.day] = stamped
    }

    public func checkIns(from: Date, to: Date) async throws -> [CheckIn] {
        checkInsByDay.values.filter { $0.day >= from && $0.day < to }.sorted { $0.day < $1.day }
    }

    public func backfillSleepStages(_ nights: [NightSample]) async throws {
        for night in nights {
            guard let sleep = night.sleep, sleep.coreMinutes != nil else { continue }
            let day = calendar.startOfDay(for: night.day)
            guard var recovery = recoveries[day], recovery.coreMinutes == nil,
                  recovery.asleepMinutes == sleep.asleepMinutes, recovery.deepMinutes == sleep.deepMinutes else { continue }
            recovery.coreMinutes = sleep.coreMinutes
            recovery.remMinutes = sleep.remMinutes
            recovery.unspecifiedMinutes = sleep.unspecifiedMinutes
            recovery.awakeMinutes = sleep.awakeMinutes
            recoveries[day] = recovery
        }
    }

    public func save(_ checkIn: CheckIn) async throws {
        var stamped = checkIn
        stamped.day = calendar.startOfDay(for: checkIn.day)
        if let existing = checkInsByDay[stamped.day] {
            stamped.id = existing.id
            stamped.createdAt = existing.createdAt
        }
        checkInsByDay[stamped.day] = stamped
    }
}

/// The sessions in memory: `sessions(from:to:)` returns those whose `startedAt` is in `[from, to)`, from oldest to newest.
public actor InMemoryWorkoutRepository: WorkoutRepository {
    private var stored: [UUID: WorkoutSession] = [:]

    public init() {}

    public func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        stored.values
            .filter { $0.startedAt >= from && $0.startedAt < to }
            .sorted { lhs, rhs in lhs.startedAt != rhs.startedAt ? lhs.startedAt < rhs.startedAt : lhs.createdAt < rhs.createdAt }
    }

    public func session(id: UUID) async throws -> WorkoutSession? {
        stored[id]
    }

    public func save(_ session: WorkoutSession) async throws {
        stored[session.id] = session
    }

    public func delete(id: UUID) async throws {
        stored[id] = nil
    }

    /// Non-warm-up sets of the last completed or abandoned session containing the exercise and started before `date`, in order.
    public func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        let finished = stored.values.filter { $0.status != .inProgress && $0.startedAt < date && !$0.isDeloaded }.sorted { lhs, rhs in
            lhs.startedAt != rhs.startedAt ? lhs.startedAt > rhs.startedAt : lhs.createdAt > rhs.createdAt
        }
        for session in finished {
            let sets = session.sets.filter { $0.exercise == exercise && $0.setType != .warmup }
            if !sets.isEmpty {
                return sets.sorted { $0.order < $1.order }
            }
        }
        return []
    }
}

/// The supplements and their intakes in memory, sorted like the SwiftData repository; `delete` removes them.
public actor InMemorySupplementRepository: SupplementRepository {
    private var stored: [UUID: Supplement] = [:]
    private var storedIntakes: [UUID: SupplementIntake] = [:]

    public init(supplements: [Supplement] = [], intakes: [SupplementIntake] = []) {
        for supplement in supplements { stored[supplement.id] = supplement }
        for intake in intakes { storedIntakes[intake.id] = intake }
    }

    public func supplements(includeArchived: Bool) async throws -> [Supplement] {
        stored.values.filter { includeArchived || !$0.isArchived }
            .sorted { lhs, rhs in lhs.order != rhs.order ? lhs.order < rhs.order : lhs.createdAt < rhs.createdAt }
    }

    public func save(_ supplement: Supplement) async throws {
        stored[supplement.id] = supplement
    }

    public func delete(id: UUID) async throws {
        stored[id] = nil
    }

    public func intakes(from: Date, to: Date) async throws -> [SupplementIntake] {
        storedIntakes.values.filter { $0.takenAt >= from && $0.takenAt < to }
            .sorted { lhs, rhs in lhs.takenAt != rhs.takenAt ? lhs.takenAt < rhs.takenAt : lhs.createdAt < rhs.createdAt }
    }

    public func save(_ intake: SupplementIntake) async throws {
        storedIntakes[intake.id] = intake
    }

    public func delete(intakeID: UUID) async throws {
        storedIntakes[intakeID] = nil
    }
}

/// The run tracks in memory, one per session; `delete` removes them from reads.
public actor InMemoryRunTrackRepository: RunTrackRepository {
    private var stored: [UUID: RunTrack] = [:]

    public init() {}

    public func track(for sessionID: UUID) async throws -> RunTrack? {
        stored[sessionID]
    }

    public func save(_ track: RunTrack) async throws {
        stored[track.id] = track
    }

    public func delete(sessionID: UUID) async throws {
        stored[sessionID] = nil
    }
}

/// The session photos in memory: `delete` and `deleteAll` remove the photo and its image, like the soft delete.
public actor InMemorySessionPhotoRepository: SessionPhotoRepository {
    private var stored: [UUID: (photo: SessionPhoto, image: PhotoImage)] = [:]

    public init() {}

    public func photos(for sessionID: UUID) async throws -> [SessionPhoto] {
        stored.values.map(\.photo).filter { $0.sessionID == sessionID }
            .sorted { $0.order != $1.order ? $0.order < $1.order : $0.createdAt < $1.createdAt }
    }

    public func image(of photoID: UUID) async throws -> PhotoImage? {
        stored[photoID]?.image
    }

    public func add(_ photo: SessionPhoto, image: PhotoImage) async throws {
        stored[photo.id] = (photo, image)
    }

    public func delete(photoID: UUID) async throws {
        stored[photoID] = nil
    }

    public func deleteAll(sessionID: UUID) async throws {
        stored = stored.filter { $0.value.photo.sessionID != sessionID }
    }
}

/// The body photos in memory: `save` replaces the photo with the same identifier, `deleteAll` empties everything.
public actor InMemoryBodyPhotoStore: BodyPhotoStore {
    private var stored: [UUID: (photo: BodyPhoto, image: PhotoImage)] = [:]
    /// Reads of whole images, to check that a thumbnail list makes none.
    public private(set) var imageReads = 0

    public init() {}

    public func photos() async throws -> [BodyPhoto] {
        stored.values.map(\.photo)
    }

    public func image(of photoID: UUID) async throws -> PhotoImage? {
        imageReads += 1
        return stored[photoID]?.image
    }

    public func thumbnail(of photoID: UUID) async throws -> Data? {
        stored[photoID]?.image.thumbnail
    }

    public func save(_ photo: BodyPhoto, image: PhotoImage) async throws {
        stored[photo.id] = (photo, image)
    }

    public func delete(photoID: UUID) async throws {
        stored[photoID] = nil
    }

    public func deleteAll() async throws {
        stored = [:]
    }

    /// A real zip makes no sense in memory: an empty file instead, for the export screen tests.
    public func exportArchive(to directory: URL) async throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("Pulse-photos-de-corps.zip")
        try Data().write(to: url)
        return url
    }
}

/// The draft of the run in progress in memory: a single one, replaced on each write.
public actor InMemoryRunDraftStore: RunDraftStore {
    private var draft: RunDraft?

    public init(_ draft: RunDraft? = nil) {
        self.draft = draft
    }

    public func load() async throws -> RunDraft? {
        draft
    }

    public func save(_ draft: RunDraft) async throws {
        self.draft = draft
    }

    public func clear() async throws {
        draft = nil
    }
}

/// The journal in memory: one entry per local day, an empty entry removes the day's one.
public actor InMemoryJournalRepository: JournalRepository {
    private let calendar: Calendar
    private var entriesByDay: [Date: JournalEntry] = [:]

    public init(calendar: Calendar, entries: [JournalEntry] = []) {
        self.calendar = calendar
        for entry in entries { entriesByDay[calendar.startOfDay(for: entry.day)] = entry }
    }

    public func entries(from: Date, to: Date) async throws -> [JournalEntry] {
        entriesByDay.values.filter { $0.day >= from && $0.day < to }.sorted { $0.day < $1.day }
    }

    public func save(_ entry: JournalEntry) async throws {
        let day = calendar.startOfDay(for: entry.day)
        guard !entry.isEmpty else {
            entriesByDay[day] = nil
            return
        }
        var stamped = entry
        stamped.day = day
        if let existing = entriesByDay[day] {
            stamped.id = existing.id
            stamped.createdAt = existing.createdAt
        }
        entriesByDay[day] = stamped
    }
}

public actor InMemoryPainEpisodeRepository: PainEpisodeRepository {
    private var stored: [PainEpisode]

    public init(episodes: [PainEpisode] = []) {
        stored = episodes
    }

    public func episodes() async throws -> [PainEpisode] {
        stored.sorted { ($0.startedAt, $0.createdAt) > ($1.startedAt, $1.createdAt) }
    }

    public func save(_ episode: PainEpisode) async throws {
        if let index = stored.firstIndex(where: { $0.id == episode.id }) {
            stored[index] = episode
        } else {
            stored.append(episode)
        }
    }

    public func delete(id: UUID) async throws {
        stored.removeAll { $0.id == id }
    }
}
