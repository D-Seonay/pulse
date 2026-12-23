import Foundation
import PulseServices
#if os(iOS)
import AVFoundation
import PulseDomain
import UIKit
#endif

/// The session sounds (#186), next to its vibrations (`LiveSessionHaptics`): the model calls them through this, so that
/// the tests count them. `restEnded` adds to the rest end vibration, `tick` to the ticks of the last three seconds when
/// « Bips 3-2-1 » is on, `record` to the validation of a set that beats a record (« Son des records »).
///
/// VoiceOver: the rest end is spoken aloud (« Repos terminé. Série suivante : … ») at the same moment. The model then goes
/// through `restEndedAfterAnnouncement`, which waits for the announcement to end to play the sound instead of covering it.
struct LiveSessionSounds {
    var restEnded: @MainActor () -> Void
    var restEndedAfterAnnouncement: @MainActor () -> Void = {}
    var tick: @MainActor () -> Void = {}
    var isVoiceOverRunning: @MainActor () -> Bool = { false }
    var record: @MainActor () -> Void = {}

    /// No sound: the previews.
    static let silent = LiveSessionSounds(restEnded: {})

    #if os(iOS)
    static let system = LiveSessionSounds(
        restEnded: { RestSoundPlayer.shared.play(.restEnd) },
        restEndedAfterAnnouncement: { RestSoundPlayer.shared.playAfterAnnouncement(.restEnd) },
        tick: { RestSoundPlayer.shared.play(.restTick) }, isVoiceOverRunning: { UIAccessibility.isVoiceOverRunning },
        record: { RestSoundPlayer.shared.play(.record) })
    #else
    static let system = silent
    #endif
}

/// The audio session of the rest sounds, described without AVFoundation so the tests check it on Mac.
struct RestSoundSession: Equatable {
    /// True: category `.ambient`, which the silent switch mutes (only the vibration and the VoiceOver announcement remain).
    /// False would be `.playback`, which ignores the silent switch: never for Pulse.
    var followsSilentSwitch: Bool
    /// Lowers the music of other apps (Spotify, Music) for the duration of the sound, instead of cutting it; the session is
    /// released right after, and the music comes back up.
    var ducksOthers: Bool

    static let rest = RestSoundSession(followsSilentSwitch: true, ducksOthers: true)
}

#if os(iOS)
extension RestSoundSession {
    var category: AVAudioSession.Category { followsSilentSwitch ? .ambient : .playback }
    /// `.duckOthers` alone: `.ambient` already mixes with other sounds, and `.mixWithOthers` is only allowed with `.playback`,
    /// `.playAndRecord` and `.multiRoute` (AVAudioSession header); `.duckOthers` enables it by itself.
    var options: AVAudioSession.CategoryOptions { ducksOthers ? [.duckOthers] : [] }
}

/// Plays the rest sounds, stored at the root of the app bundle with the notification that shares them. Outside the app
/// (previews, tests), the files are missing and nothing rings.
@MainActor
final class RestSoundPlayer {
    static let shared = RestSoundPlayer()
    /// The time left after a sound ends before releasing the audio session: more than a second, so that the 3, 2, 1 beeps and
    /// the end sound keep the music lowered throughout instead of letting it come back up between two.
    private static let releaseDelay: TimeInterval = 1.2
    /// At most this wait for a VoiceOver announcement to end: without an announcement (or without a reported end), the sound
    /// plays anyway. « Repos terminé. Série suivante : … » takes 4 to 5 s to say at the default speed.
    private static let announcementTimeout = Duration.seconds(6)
    private static let logger = PulseLog.logger("sounds")

    private var players: [PulseSound: AVAudioPlayer] = [:]
    /// The handing back of the audio session to other apps, pushed back by each sound.
    private var release: Task<Void, Never>?
    /// The sound waiting for the VoiceOver announcement to end.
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
            // Without the `.ambient` category, the sound could ignore the silent switch: none is played.
            Self.logger.failure("Audio session of the rest sound refused", error)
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

    /// Plays the sound at the end of the current VoiceOver announcement (`announcementDidFinishNotification`, finished or
    /// interrupted), at the latest after `announcementTimeout`. The rest end announcement starts from the screen right after
    /// the call: listening starts before it ends.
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
        guard let player = Self.logger.attempt("Playing the rest sound", { try AVAudioPlayer(contentsOf: url) }) else { return nil }
        player.prepareToPlay()
        players[sound] = player
        return player
    }

    /// Releases the session: the music of other apps comes back up (`.notifyOthersOnDeactivation`).
    private func releaseSession() {
        _ = Self.logger.attempt("Ending the audio session of the rest sound") {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
#endif

/// What decides the rest sounds, for the session model. The end sound only plays if the screen saw the rest end live: its
/// last second seen just before (`window`). An app back in the foreground after the end (the notification already rang,
/// or it was long ago) does not play it; the vibration and the announcement remain. No sound with the setting off; with
/// VoiceOver, after its announcement.
struct RestSoundCue {
    /// The gap allowed between the last second seen and the rest end, for a screen that stayed in the foreground: one second,
    /// plus the delay of a redraw.
    static let window: TimeInterval = 1.5

    let sounds: LiveSessionSounds
    /// Read at each sound: a changed setting applies from the next rest, even during the session.
    let preferences: any RestSoundPreferencesStore
    /// The rest whose last second the screen saw go by, and when.
    private var lastSecondSeen: (restStartedAt: Date, at: Date)?
    /// The rest whose end the screen saw live.
    private var endSeenLive: Date?

    init(sounds: LiveSessionSounds, preferences: any RestSoundPreferencesStore) {
        self.sounds = sounds
        self.preferences = preferences
    }

    /// One of the last three seconds, only once per second and per rest (the model guarantees it): the beep of « Bips 3-2-1 »,
    /// and the time at which the screen saw the last one.
    @MainActor mutating func countdown(secondsLeft: Int, of rest: LiveRest, at now: Date) {
        if secondsLeft == 1 { lastSecondSeen = (rest.startedAt, now) }
        if preferences.countdownBeeps { sounds.tick() }
    }

    /// The rest end, only once per rest (the model guarantees it). With VoiceOver, the sound waits for the announcement to end.
    @MainActor mutating func restEnded(_ rest: LiveRest, at now: Date) {
        guard sawLastSecond(of: rest, before: now) else { return }
        endSeenLive = rest.startedAt
        guard preferences.restEndSound else { return }
        if sounds.isVoiceOverRunning() {
            sounds.restEndedAfterAnnouncement()
        } else {
            sounds.restEnded()
        }
    }

    /// True when the screen sees this rest end live: its end seen right after its last second, or its last second seen less
    /// than `window` ago (the end is arriving right now). The end sound then comes from the screen, whatever the setting: the
    /// rest end notification stays silent in the foreground.
    func isWatchingEnd(of rest: LiveRest, at now: Date) -> Bool {
        endSeenLive == rest.startedAt || sawLastSecond(of: rest, before: now)
    }

    private func sawLastSecond(of rest: LiveRest, before now: Date) -> Bool {
        guard let seen = lastSecondSeen, seen.restStartedAt == rest.startedAt else { return false }
        return now.timeIntervalSince(seen.at) <= Self.window
    }
}
