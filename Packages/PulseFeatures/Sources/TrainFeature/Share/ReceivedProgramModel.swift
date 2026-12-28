import Foundation
import Observation
import PulseDomain
import PulseServices

/// The sheet of a program received by link (design of 2026-12-26, §7): what the link holds, then its two buttons,
/// « En faire mon programme » and « Ajouter sans l'activer ».
@MainActor
@Observable
public final class ReceivedProgramModel {
    /// What the link turned out to be.
    public enum Content: Equatable {
        case loading
        case program(ReceivedProgramSummary)
        /// Written by a later version of Pulse.
        case newer
        /// Cut, damaged or over a limit.
        case unreadable
    }

    /// What a save did.
    public enum Completion: Equatable {
        /// The program is saved and is now the active one.
        case activated
        /// The program is saved; the active one did not change.
        case added
    }

    public private(set) var content: Content = .loading
    /// `nil` until a save succeeds; then the sheet has nothing more to add.
    public private(set) var completion: Completion?
    /// The last save failed; `nil` as soon as another one starts.
    public private(set) var errorMessage: String?
    public private(set) var isSaving = false

    @ObservationIgnored private let environment: TrainEnvironment
    @ObservationIgnored private let fragment: String
    @ObservationIgnored private let onSaved: @MainActor () -> Void
    /// The program of the link, once read.
    @ObservationIgnored private var received: ReceivedProgram?
    @ObservationIgnored private var hasRead = false

    /// `fragment`: what follows `#` in the link. `onSaved` is called after each program saved.
    init(environment: TrainEnvironment, fragment: String, onSaved: @escaping @MainActor () -> Void = {}) {
        self.environment = environment
        self.fragment = fragment
        self.onSaved = onSaved
    }

    /// Reads the link, once: a second call changes nothing and counts nothing. The reading is counted with its result and
    /// nothing of the link.
    public func load() async {
        guard !hasRead else { return }
        hasRead = true
        switch ProgramLinkReader(library: environment.library).read(fragment: fragment, now: environment.now()) {
        case .newer:
            environment.analytics.track(.programLinkOpened(.newer))
            content = .newer
        case .unreadable:
            environment.analytics.track(.programLinkOpened(.invalid))
            content = .unreadable
        case .program(let received):
            environment.analytics.track(.programLinkOpened(.ok))
            self.received = received
            content = .program(await summary(of: received))
        }
    }

    /// Saves the program and makes it the active one: the previous one stays in the user's programs.
    public func makeActive() async {
        await save(activate: true)
    }

    /// Saves the program without touching the active one.
    public func addOnly() async {
        await save(activate: false)
    }

    // MARK: - Internal

    private var importer: ProgramImporter {
        ProgramImporter(programs: environment.programs, userExercises: environment.userExercises, profiles: environment.profiles,
                        now: environment.now, analytics: environment.analytics)
    }

    /// When the user's exercises cannot be read, every exercise of the link counts as one to create; when the profile
    /// cannot be read, no current program is mentioned. A save would fail the same way and say so.
    private func summary(of received: ReceivedProgram) async -> ReceivedProgramSummary {
        let created = (try? await importer.newExercises(for: received))?.count ?? received.customExercises.count
        let profile = try? await environment.profiles.load()
        return ReceivedProgramSummary.make(received, library: environment.library, createdExercises: created,
                                           hasActiveProgram: profile?.activeProgramID != nil)
    }

    /// One save at a time, and one in all: a tap during a save or after a success does nothing. The other tabs and the
    /// program editor are told before the sheet learns it is done, so they are up to date when it closes.
    private func save(activate: Bool) async {
        guard let received, !isSaving, completion == nil else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        do {
            try await importer.save(received, activate: activate)
        } catch {
            errorMessage = TrainText.receivedProgramNotAdded
            return
        }
        environment.onDataChanged()
        onSaved()
        completion = activate ? .activated : .added
    }
}
