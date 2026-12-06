import Foundation
import PulseServices
#if os(iOS)
import AVFoundation
import PulseDomain
import UIKit
#endif

/// Les sons de la séance (#186), à côté de ses vibrations (`LiveSessionHaptics`) : le modèle les appelle par ce biais, pour que
/// les tests les comptent. `restEnded` s'ajoute à la vibration de fin de repos, `tick` aux tics des trois dernières secondes
/// quand « Bips 3-2-1 » est activé.
///
/// VoiceOver : la fin du repos est dite à voix haute (« Repos terminé. Série suivante : … ») au même instant. Le modèle passe
/// alors par `restEndedAfterAnnouncement`, qui attend la fin de l'annonce pour jouer le son au lieu de la couvrir.
struct LiveSessionSounds {
    var restEnded: @MainActor () -> Void
    var restEndedAfterAnnouncement: @MainActor () -> Void = {}
    var tick: @MainActor () -> Void = {}
    var isVoiceOverRunning: @MainActor () -> Bool = { false }

    /// Aucun son : les aperçus.
    static let silent = LiveSessionSounds(restEnded: {})

    #if os(iOS)
    static let system = LiveSessionSounds(
        restEnded: { RestSoundPlayer.shared.play(.restEnd) },
        restEndedAfterAnnouncement: { RestSoundPlayer.shared.playAfterAnnouncement(.restEnd) },
        tick: { RestSoundPlayer.shared.play(.restTick) }, isVoiceOverRunning: { UIAccessibility.isVoiceOverRunning })
    #else
    static let system = silent
    #endif
}

/// La session audio des sons de repos, décrite sans AVFoundation pour que les tests la vérifient sur Mac.
struct RestSoundSession: Equatable {
    /// Vrai : catégorie `.ambient`, que le bouton silencieux coupe (seules la vibration et l'annonce VoiceOver restent). Faux
    /// serait `.playback`, qui passe outre le silencieux : jamais pour Pulse.
    var followsSilentSwitch: Bool
    /// Baisse la musique des autres apps (Spotify, Musique) le temps du son, au lieu de la couper ; la session est rendue juste
    /// après, et la musique remonte.
    var ducksOthers: Bool

    static let rest = RestSoundSession(followsSilentSwitch: true, ducksOthers: true)
}

#if os(iOS)
extension RestSoundSession {
    var category: AVAudioSession.Category { followsSilentSwitch ? .ambient : .playback }
    /// `.duckOthers` seul : `.ambient` se mêle déjà aux autres sons, et `.mixWithOthers` n'est admis qu'avec `.playback`,
    /// `.playAndRecord` et `.multiRoute` (en-tête d'AVAudioSession) ; `.duckOthers` l'active de lui-même.
    var options: AVAudioSession.CategoryOptions { ducksOthers ? [.duckOthers] : [] }
}

/// Joue les sons de repos, rangés à la racine du paquet de l'app avec la notification qui les partage. Hors de l'app (aperçus,
/// tests), les fichiers manquent et rien ne sonne.
@MainActor
final class RestSoundPlayer {
    static let shared = RestSoundPlayer()
    /// Le temps laissé après la fin d'un son avant de rendre la session audio : plus d'une seconde, pour que les bips 3, 2, 1 et
    /// le son de fin gardent la musique baissée d'un bout à l'autre au lieu de la faire remonter entre deux.
    private static let releaseDelay: TimeInterval = 1.2
    /// Au plus ce temps d'attente de la fin d'une annonce VoiceOver : sans annonce (ou sans fin signalée), le son part quand même.
    /// « Repos terminé. Série suivante : … » se dit en 4 à 5 s à la vitesse par défaut.
    private static let announcementTimeout = Duration.seconds(6)
    private static let logger = PulseLog.logger("sounds")

    private var players: [PulseSound: AVAudioPlayer] = [:]
    /// La remise de la session audio aux autres apps, repoussée par chaque son.
    private var release: Task<Void, Never>?
    /// Le son qui attend la fin de l'annonce VoiceOver.
    private var afterAnnouncement: Task<Void, Never>?

    private init() {}

    func play(_ sound: PulseSound) {
        guard let player = player(for: sound) else { return }
        let session = AVAudioSession.sharedInstance()
        let configuration = RestSoundSession.rest
        do {
            try session.setCategory(configuration.category, mode: .default, options: configuration.options)
            try session.setActive(true)
        } catch {
            // Sans la catégorie `.ambient`, le son pourrait passer outre le bouton silencieux : on n'en joue aucun.
            Self.logger.failure("Session audio du son de repos refusée", error)
            return
        }
        release?.cancel()
        player.currentTime = 0
        player.play()
        let delay = player.duration + Self.releaseDelay
        release = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.releaseSession()
        }
    }

    /// Joue le son à la fin de l'annonce VoiceOver en cours (`announcementDidFinishNotification`, réussie ou interrompue), au
    /// plus tard après `announcementTimeout`. L'annonce de fin de repos part de l'écran juste après l'appel : l'écoute commence
    /// avant qu'elle ne finisse.
    func playAfterAnnouncement(_ sound: PulseSound) {
        afterAnnouncement?.cancel()
        afterAnnouncement = Task { [weak self] in
            await Self.nextAnnouncementEnd()
            guard !Task.isCancelled else { return }
            self?.play(sound)
        }
    }

    private nonisolated static func nextAnnouncementEnd() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                let ends = NotificationCenter.default.notifications(named: UIAccessibility.announcementDidFinishNotification)
                for await _ in ends { return }
            }
            group.addTask { try? await Task.sleep(for: announcementTimeout) }
            await group.next()
            group.cancelAll()
        }
    }

    private func player(for sound: PulseSound) -> AVAudioPlayer? {
        if let player = players[sound] { return player }
        guard let url = Bundle.main.url(forResource: sound.fileName, withExtension: nil) else { return nil }
        guard let player = Self.logger.attempt("Lecture du son de repos", { try AVAudioPlayer(contentsOf: url) }) else { return nil }
        player.prepareToPlay()
        players[sound] = player
        return player
    }

    /// Rend la session : la musique des autres apps remonte (`.notifyOthersOnDeactivation`).
    private func releaseSession() {
        _ = Self.logger.attempt("Fin de la session audio du son de repos") {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
#endif

/// Ce qui décide des sons du repos, pour le modèle de la séance. Le son de fin ne part que si l'écran a vu le repos finir en
/// direct : sa dernière seconde vue juste avant (`window`). Une app revenue au premier plan après la fin (la notification a déjà
/// sonné, ou c'était il y a longtemps) ne le joue pas ; la vibration et l'annonce restent. Pas de son avec le réglage coupé ;
/// avec VoiceOver, après son annonce.
struct RestSoundCue {
    /// L'écart admis entre la dernière seconde vue et la fin du repos, pour un écran resté au premier plan : une seconde, plus
    /// le retard d'un redessin.
    static let window: TimeInterval = 1.5

    let sounds: LiveSessionSounds
    /// Lu à chaque son : un réglage changé vaut dès le repos suivant, même pendant la séance.
    let preferences: any RestSoundPreferencesStore
    /// Le repos dont l'écran a vu passer la dernière seconde, et quand.
    private var lastSecondSeen: (restStartedAt: Date, at: Date)?
    /// Le repos dont l'écran a vu la fin en direct, et quand.
    private var endSeenLive: (restStartedAt: Date, at: Date)?

    init(sounds: LiveSessionSounds, preferences: any RestSoundPreferencesStore) {
        self.sounds = sounds
        self.preferences = preferences
    }

    /// Une des trois dernières secondes, une seule fois par seconde et par repos (le modèle le garantit) : le bip de « Bips
    /// 3-2-1 », et l'heure à laquelle l'écran a vu la dernière.
    @MainActor mutating func countdown(secondsLeft: Int, of rest: LiveRest, at now: Date) {
        if secondsLeft == 1 { lastSecondSeen = (rest.startedAt, now) }
        if preferences.countdownBeeps { sounds.tick() }
    }

    /// La fin du repos, une seule fois par repos (le modèle le garantit). Avec VoiceOver, le son attend la fin de l'annonce.
    @MainActor mutating func restEnded(_ rest: LiveRest, at now: Date) {
        guard sawLastSecond(of: rest, before: now) else { return }
        endSeenLive = (rest.startedAt, now)
        guard preferences.restEndSound else { return }
        if sounds.isVoiceOverRunning() {
            sounds.restEndedAfterAnnouncement()
        } else {
            sounds.restEnded()
        }
    }

    /// Vrai quand l'écran voit ce repos finir en direct : sa fin vue juste après sa dernière seconde, ou sa dernière seconde
    /// vue il y a moins de `window` (la fin arrive dans l'instant). Le son de fin vient alors de l'écran, quel que soit le
    /// réglage : la notification de fin de repos se tait au premier plan.
    ///
    /// `rest` est le repos de la séance à `now`. Une fin vue il y a moins de `clearedRestWindow` compte aussi quand la séance n'a
    /// plus ce repos : relue juste après la fin (commande de la montre, bouton de la Live Activity, retour au premier plan), elle
    /// l'a effacé avant que la notification n'arrive, qui sonnerait sinon par-dessus le son de l'écran.
    func isWatchingEnd(of rest: LiveRest?, at now: Date) -> Bool {
        if let end = endSeenLive, end.restStartedAt == rest?.startedAt || now.timeIntervalSince(end.at) <= Self.clearedRestWindow {
            return true
        }
        guard let rest else { return false }
        return sawLastSecond(of: rest, before: now)
    }

    /// Le retard admis de la notification sur la fin vue par l'écran, quand la séance relue n'a plus le repos.
    static let clearedRestWindow: TimeInterval = 5

    private func sawLastSecond(of rest: LiveRest, before now: Date) -> Bool {
        guard let seen = lastSecondSeen, seen.restStartedAt == rest.startedAt else { return false }
        return now.timeIntervalSince(seen.at) <= Self.window
    }
}
