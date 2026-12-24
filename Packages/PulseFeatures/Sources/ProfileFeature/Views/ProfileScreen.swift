import PhotosFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import StatsFeature
import SupplementsFeature
import SwiftUI
import TrainFeature

/// The screens pushed from the Profile page.
enum ProfileDestination: Hashable {
    case weight
    case bodyPhotos
    case supplements
    case settings
    case myData
    /// The history of pains during the year (#245).
    case pains
    /// The detail screen of a lift on the records wall, opened on its progression.
    case exercise(ExerciseReference)
}

/// The Profile tab (spec M7 §13): the header, the two tiles, weight (and body photos), the records wall, the badge
/// showcase, then the links to Statistics, Supplements, Settings and My Data.
public struct ProfileScreen: View {
    private let model: ProfileModel
    private let supplements: SupplementsModel
    /// The app's screens (diagnostic, debug, deletion confirmation), for Settings and My Data.
    private let screens: ProfileAppScreens
    private let onOpenStats: () -> Void
    private let onOpenRecords: () -> Void
    /// Fires once everything is deleted from My Data.
    private let onErased: () async -> Void
    /// True when a tapped photo reminder asks for the Body Photos screen: the stack goes back there, then sets it to false.
    @Binding private var opensBodyPhotos: Bool
    @State private var path = NavigationPath()
    /// The year review, opened full screen from its row.
    @State private var yearReview: YearReviewModel?

    public init(model: ProfileModel, supplements: SupplementsModel, screens: ProfileAppScreens,
                opensBodyPhotos: Binding<Bool> = .constant(false), onOpenStats: @escaping () -> Void,
                onOpenRecords: @escaping () -> Void, onErased: @escaping () async -> Void) {
        self.model = model
        self.supplements = supplements
        self.screens = screens
        _opensBodyPhotos = opensBodyPhotos
        self.onOpenStats = onOpenStats
        self.onOpenRecords = onOpenRecords
        self.onErased = onErased
    }

    public var body: some View {
        NavigationStack(path: $path) {
            content
                .pulseScreenBackground(aura: 0.5)
                .hidingNavigationBar()
                .navigationDestination(for: ProfileDestination.self) { destination($0) }
        }
        .presentsYearReview($yearReview)
        .task {
            if !model.hasLoaded { await model.load() }
        }
        // On a cold launch, the request arrives before the tab: `initial` handles it as soon as the tab appears.
        .onChange(of: opensBodyPhotos, initial: true) { _, opens in
            guard opens else { return }
            opensBodyPhotos = false
            showBodyPhotos()
        }
    }

    /// Brings the stack back to the Body Photos screen alone, which asks for Face ID when it appears, as from the profile row.
    private func showBodyPhotos() {
        guard model.environment.offersBodyPhotos else { return }
        var photos = NavigationPath()
        photos.append(ProfileDestination.bodyPhotos)
        if path != photos { path = photos }
    }

    private var content: some View {
        let calendar = model.environment.calendar
        let today = model.environment.now()
        return ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                ProfileHeader(summary: model.summary, calendar: calendar)
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let summary = model.summary {
                    ProfileTiles(summary: summary)
                    WeightCard(trend: model.body?.trend, targetWeightKg: model.body?.targetWeightKg, calendar: calendar,
                               today: today)
                    if model.environment.offersBodyPhotos {
                        BodyPhotosLink()
                    }
                    RecordsWall(lifts: summary.wallLifts, runs: summary.runs, calendar: calendar, today: today,
                                opensLifts: model.environment.train != nil, onOpenRecords: onOpenRecords)
                    BadgeShelfSection(shelf: summary.badges, calendar: calendar, today: today)
                } else if !model.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                        .accessibilityLabel(String(localized: "Chargement du profil", bundle: .module))
                }
                ProfileLinks(syncWarning: model.syncWarning, offersPains: model.environment.pains != nil, onOpenStats: onOpenStats) {
                    if let summary = model.yearSummary, let service = model.environment.yearReview {
                        YearReviewRow(summary: summary, calendar: calendar) {
                            yearReview = YearReviewModel(service: service, year: summary.year, calendar: calendar)
                        }
                    }
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await model.load() }
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
    }

    @ViewBuilder
    private func destination(_ destination: ProfileDestination) -> some View {
        switch destination {
        case .supplements:
            SupplementsView(model: supplements)
        case .weight:
            // Each weigh-in saved or deleted reads the page again: the Weight tile and card follow.
            WeightScreen(environment: model.environment, profileBody: model.body) { [model] in await model.load() }
        case .bodyPhotos:
            if let service = model.environment.bodyPhotos, let authentication = model.environment.ownerAuthentication {
                BodyPhotosScreen(service: service, authentication: authentication,
                                 lock: model.environment.bodyPhotoLock, reminders: model.environment.bodyPhotoReminders,
                                 calendar: model.environment.calendar, now: model.environment.now)
            }
        case .settings:
            // A saved setting goes to the app (theme, first name); the page reads again only for a changed first name.
            SettingsScreen(environment: model.environment, screens: screens) { [model] profile in
                Task { await model.settingsSaved(profile) }
            }
        case .myData:
            MyDataScreen(environment: model.environment, screens: screens, onErased: onErased)
        case .pains:
            if let pains = model.environment.pains {
                PainsScreen(service: pains, calendar: model.environment.calendar, now: model.environment.now)
            }
        case .exercise(let reference):
            if let train = model.environment.train {
                ExerciseSheetView(model: Self.progressionSheet(train: train, reference: reference))
            }
        }
    }

    /// The detail screen of an exercise, opened on the Progression tab, as from Stats → Records.
    private static func progressionSheet(train: TrainEnvironment, reference: ExerciseReference) -> ExerciseSheetModel {
        let sheet = ExerciseSheetModel(environment: train, reference: reference)
        sheet.tab = .progression
        return sheet
    }
}

/// The « Photos de corps » row, just under the Weight card: a lock, the locked screen opens on tap.
struct BodyPhotosLink: View {
    var body: some View {
        NavigationLink(value: ProfileDestination.bodyPhotos) {
            PulseRow(systemImage: "lock.fill", title: String(localized: "Photos de corps", bundle: .module),
                     detail: String(localized: "Privées, sur cet iPhone seulement", bundle: .module))
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// The header: the initial in a badge, the first name (or « Ton profil ») and the sessions since the first one.
private struct ProfileHeader: View {
    let summary: ProfileSummary?
    let calendar: Calendar
    @ScaledMetric(relativeTo: .largeTitle) private var badgeSize: CGFloat = 56
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The badge next to the first name; at accessibility sizes, above it, and the first name wraps without shrinking.
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))
        return VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Profil", bundle: .module))
                .pulseEyebrow(PulsePalette.text2)
            layout {
                initial
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(PulseFont.title(.largeTitle, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(isLarge ? nil : 1)
                        .minimumScaleFactor(isLarge ? 1 : 0.6)
                    if let summary {
                        Text(ProfileText.sessionsSince(summary.sessionsTotal, firstSession: summary.firstSession,
                                                       calendar: calendar))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(ProfileIdentifiers.screen)
    }

    private var spoken: String {
        let sessions = summary.map {
            ProfileText.sessionsSinceSpoken($0.sessionsTotal, firstSession: $0.firstSession, calendar: calendar)
        }
        return ProfileText.headerSpoken(name: name, sessions: sessions)
    }

    private var firstName: String? {
        summary?.firstName.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var name: String {
        firstName ?? String(localized: "Ton profil", bundle: .module)
    }

    /// The initial cut out of an ink badge; a figure without a first name.
    private var initial: some View {
        Group {
            if let letter = firstName?.first {
                Text(String(letter).uppercased())
                    .font(PulseFont.title(.title, weight: .semibold))
            } else {
                Image(systemName: "person.fill")
                    .font(.title2.weight(.semibold))
            }
        }
        .foregroundStyle(PulsePalette.page)
        .frame(width: min(badgeSize, 80), height: min(badgeSize, 80))
        .background(Circle().fill(PulsePalette.ink))
        .accessibilityHidden(true)
    }
}

extension View {
    /// The tab has its own header: the navigation bar appears only on pushed screens. No effect on Mac.
    func hidingNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
