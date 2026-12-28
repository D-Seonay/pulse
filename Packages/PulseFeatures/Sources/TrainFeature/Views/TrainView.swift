import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// A screen pushed from the « Séance » tab.
enum TrainDestination: Hashable {
    /// The editor of routine `day` of program `program`.
    case routine(program: UUID, day: UUID)
    /// The editor of run `day` of program `program`.
    case run(program: UUID, day: UUID)
    case programEditor
    case library
    case history
    /// The detail of the past session `id`.
    case session(UUID)
    case hevyImport
}

/// The « Séance » tab: the Strength tile (« Démarrer », the only big filled button on the screen) and the Run tile (« Courir »),
/// « Mes routines » as one card (one row per routine and its launch button, « Mon programme », « + Nouvelle »), then
/// « Aller plus loin » as one card: the exercise library, the history, « Séance libre », « Saisir une séance passée »,
/// « Noter une activité » and the Hevy import. Starting a session hands it to the app, which opens the live screen
/// (« Courir » likewise hands over the run to start); if a session is already in progress, the tab offers to resume it. The
/// « Reprendre la séance » banner is the app's, above the tabs. A past session is entered alongside the one in progress.
public struct TrainView: View {
    private let model: TrainModel
    private let onOpenToday: () -> Void
    private let onStartSession: (SessionLaunch) -> Void
    private let onResumeSession: () -> Void
    private let onEnterPastSession: (SessionLaunch) -> Void
    private let onStartRun: (RunLaunch) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var path: [TrainDestination] = []
    @State private var creationFailed = false
    @State private var offersResume = false
    @State private var isEnteringPast = false
    @State private var isLoggingActivity = false
    /// The past session returned by the form: it opens once the sheet is closed, so two presentations do not
    /// overlap.
    @State private var pendingPastLaunch: SessionLaunch?

    /// `onOpenToday` shows Today; `onStartSession` starts the returned session; `onResumeSession` reopens the one in progress;
    /// `onEnterPastSession` opens the entry of the returned past session; `onStartRun` starts the returned run.
    public init(model: TrainModel, onOpenToday: @escaping () -> Void, onStartSession: @escaping (SessionLaunch) -> Void,
                onResumeSession: @escaping () -> Void, onEnterPastSession: @escaping (SessionLaunch) -> Void,
                onStartRun: @escaping (RunLaunch) -> Void = { _ in }) {
        self.model = model
        self.onOpenToday = onOpenToday
        self.onStartSession = onStartSession
        self.onResumeSession = onResumeSession
        self.onEnterPastSession = onEnterPastSession
        self.onStartRun = onStartRun
    }

    public var body: some View {
        NavigationStack(path: $path) {
            content
                .pulseScreenBackground(aura: 0.6)
                .hidingNavigationBar()
                .navigationDestination(for: TrainDestination.self, destination: destination)
        }
        // Read again each time the tab appears: Today may have saved today's score in the meantime.
        .task { await model.refresh() }
        // Coming back from an editor reads the program again: today's session and the routines may have changed.
        .onChange(of: path) { Task { await model.refresh() } }
        .sheet(isPresented: $isEnteringPast, onDismiss: openPendingPastSession) {
            NavigationStack {
                PastSessionForm(model: model) { pendingPastLaunch = $0 }
            }
        }
        .sheet(isPresented: $isLoggingActivity) {
            NavigationStack {
                ActivityLogForm(model: model)
            }
        }
        .confirmationDialog(String(localized: "Une séance est déjà en cours", bundle: .module), isPresented: $offersResume,
                            titleVisibility: .visible) {
            Button(String(localized: "Reprendre la séance", bundle: .module), action: onResumeSession)
            Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
        } message: {
            if let title = model.activeSessionTitle {
                Text(String(localized: "« \(title) » est en cours : reprends-la avant d'en lancer une autre.", bundle: .module))
            }
        }
    }

    private func openPendingPastSession() {
        guard let launch = pendingPastLaunch else { return }
        pendingPastLaunch = nil
        onEnterPastSession(launch)
    }

    /// Starts `launch`; with a session already in progress, offers to resume it instead.
    private func start(_ launch: SessionLaunch?) {
        guard let launch else { return }
        if model.activeSessionTitle == nil {
            onStartSession(launch)
        } else {
            offersResume = true
        }
    }

    /// Starts today's run or a free run; with a strength session in progress, offers to resume it instead.
    private func startRun() {
        if model.activeSessionTitle == nil {
            onStartRun(model.runLaunch())
        } else {
            offersResume = true
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                // No « Reprendre » banner here: the app's, above the tabs, already shows it, with « Abandonner ».
                TrainHeader()
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                TrainTiles(model: model, onOpenToday: onOpenToday,
                           onStart: model.launchToday() == nil ? nil : { start(model.launchToday()) },
                           onStartRun: startRun)
                if offersHevyImportOnTop {
                    // The best time to import: while progression has no reference.
                    NavigationLink(value: TrainDestination.hevyImport) { HevyImportOfferLabel() }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityIdentifier(TrainIdentifiers.hevyImportOffer)
                }
                routines
                entries
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await model.refresh() }
        .pulseAnnounceError(model.errorMessage)
        .pulseAnnounceError(creationErrorMessage)
    }

    /// With no session at all, the Hevy import is offered as a card under the tiles; otherwise it is the last row of « Aller plus loin ».
    private var offersHevyImportOnTop: Bool {
        model.hasLoaded && !model.hasHistory
    }

    private var creationErrorMessage: String? {
        creationFailed ? String(localized: "Pulse n'a pas pu créer la routine.", bundle: .module) : nil
    }

    private var routines: some View {
        VStack(alignment: .leading, spacing: 10) {
            routinesHeader
            if let message = creationErrorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
            }
            if model.showsNoRoutine {
                Text(model.noRoutineText)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            }
            if !model.routines.isEmpty {
                PulseListCard {
                    ForEach(model.routines) { routine in
                        routineRow(routine)
                    }
                }
            }
        }
    }

    /// « Mes routines », then « Mon programme » and « + Nouvelle » as pills; below at accessibility sizes.
    private var routinesHeader: some View {
        PulseSectionHeader(String(localized: "Mes routines", bundle: .module)) {
            NavigationLink(value: TrainDestination.programEditor) {
                Text(String(localized: "Mon programme", bundle: .module))
            }
            .buttonStyle(PillButtonStyle())
            .accessibilityIdentifier(TrainIdentifiers.programLink)
            if model.program != nil {
                Button(action: createRoutine) {
                    Label(String(localized: "Nouvelle", bundle: .module), systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .accessibilityLabel(String(localized: "Nouvelle routine", bundle: .module))
                .accessibilityIdentifier(TrainIdentifiers.routineCreate)
            }
        }
    }

    /// The round button starts a strength routine, or a run: its GPS run, with its goal.
    private func routineRow(_ routine: RoutineSummary) -> some View {
        let dayID = routine.day.id
        let isStrength = routine.day.kind == .strength
        return RoutineRow(routine: routine, programID: model.program?.id, onLaunch: {
            if isStrength {
                start(model.launch(routine: dayID))
            } else {
                startRun(routine: dayID)
            }
        })
    }

    /// Starts run `dayID` of « Mes routines »; with a strength session in progress, offers to resume it instead.
    private func startRun(routine dayID: UUID) {
        guard let launch = model.runLaunch(routine: dayID) else { return }
        if model.activeSessionTitle == nil {
            onStartRun(launch)
        } else {
            offersResume = true
        }
    }

    /// Creates an empty routine in the active program and opens its editor.
    private func createRoutine() {
        Task {
            // Reset before each attempt: a repeated failure changes the state again and is announced.
            creationFailed = false
            do {
                let id = try await model.addRoutine(named: String(localized: "Nouvelle routine", bundle: .module))
                guard let programID = model.program?.id else { return }
                creationFailed = false
                path.append(.routine(program: programID, day: id))
            } catch {
                creationFailed = true
            }
        }
    }

    /// One card, one row per shortcut: icon, title, chevron. The detail of each row is spoken by VoiceOver.
    private var entries: some View {
        VStack(spacing: 10) {
            PulseSectionHeader(String(localized: "Aller plus loin", bundle: .module))
            PulseListCard {
                EntryRow(destination: .library, systemImage: "book.closed",
                         title: String(localized: "Bibliothèque d'exercices", bundle: .module),
                         detail: String(localized: "Fiches, consignes et tes exercices perso", bundle: .module),
                         identifier: TrainIdentifiers.library)
                EntryRow(destination: .history, systemImage: "clock.arrow.circlepath",
                         title: String(localized: "Historique", bundle: .module),
                         detail: String(localized: "Tes séances passées et tes records", bundle: .module),
                         identifier: TrainIdentifiers.history)
                EntryButton(systemImage: "figure.strengthtraining.traditional",
                            title: String(localized: "Séance libre", bundle: .module),
                            detail: String(localized: "Sans routine : tu ajoutes les exercices au fil de la séance", bundle: .module),
                            identifier: TrainIdentifiers.freeSession) { start(model.freeLaunch()) }
                EntryButton(systemImage: "calendar.badge.clock",
                            title: String(localized: "Saisir une séance passée", bundle: .module),
                            detail: String(localized: "Une séance faite sans Pulse, avec sa date et sa durée", bundle: .module),
                            identifier: TrainIdentifiers.pastSession) { isEnteringPast = true }
                EntryButton(systemImage: ActivityType.pilates.systemImage,
                            title: String(localized: "Noter une activité", bundle: .module),
                            detail: String(localized: "Pilates, golf, natation, tennis… avec sa durée et ton effort", bundle: .module),
                            identifier: TrainIdentifiers.activityLog) { isLoggingActivity = true }
                if !offersHevyImportOnTop {
                    EntryRow(destination: .hevyImport, systemImage: "square.and.arrow.down",
                             title: String(localized: "Importer depuis Hevy", bundle: .module),
                             detail: String(localized: "Ton historique, depuis un export CSV", bundle: .module),
                             identifier: TrainIdentifiers.hevyImport)
                }
            }
        }
    }

    @ViewBuilder
    private func destination(_ destination: TrainDestination) -> some View {
        switch destination {
        case .routine(let program, let day):
            RoutineEditorView(model: model.routineEditorModel(programID: program, dayID: day))
        case .run(let program, let day):
            RunDayEditorView(model: model.runDayEditorModel(programID: program, dayID: day))
        case .programEditor:
            // A program received by link while the editor is on screen: a new editor reads the programs again.
            ProgramEditorView(model: model.programEditorModel())
                .id(model.programsVersion)
        case .library:
            LibraryView(model: model.libraryModel(mode: .browse))
        case .history:
            HistoryView(model: model.historyModel())
        case .session(let id):
            SessionDetailView(model: model.sessionDetailModel(sessionID: id)) { program, day in
                path.append(.routine(program: program, day: day))
            }
        case .hevyImport:
            HevyImportFlow(model: model.hevyImportModel(), onShowHistory: { path = [.history] }, onFinish: { path = [] })
        }
    }
}

/// « Séance » and its tagline.
private struct TrainHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Ce que ton corps peut encaisser aujourd'hui", bundle: .module))
                .pulseEyebrow(PulsePalette.text2)
            // The tab title, its own key: « Séance » in French, « Train » in English like the tab bar, while
            // « Séance » elsewhere is said « Workout ».
            Text(String(localized: "Séance (onglet)", defaultValue: "Séance", bundle: .module, comment: "Title of the « Séance » tab"))
                .font(PulseFont.title(.largeTitle, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An entry row to a screen of the tab: icon, title, chevron; the detail is the VoiceOver hint.
private struct EntryRow: View {
    let destination: TrainDestination
    let systemImage: String
    let title: String
    let detail: String
    let identifier: String

    var body: some View {
        NavigationLink(value: destination) {
            EntryLabel(systemImage: systemImage, title: title)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}

/// An entry row that performs an action instead of opening a screen.
private struct EntryButton: View {
    let systemImage: String
    let title: String
    let detail: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            EntryLabel(systemImage: systemImage, title: title)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}

/// The icon, the title and the chevron of an « Aller plus loin » row.
private struct EntryLabel: View {
    let systemImage: String
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            IconChip(systemName: systemImage, size: 32)
            Text(title)
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            RowChevron()
        }
        .pulseListRow()
    }
}

private extension View {
    /// The tab has its own header: the navigation bar only appears on pushed screens. No effect on Mac.
    func hidingNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
