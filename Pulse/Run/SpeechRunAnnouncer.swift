import AVFoundation
import Foundation
import PulseDomain

/// The run voice announcements (spec V2a): a voice in the app language (French, or English with the region accent),
/// over lowered music or a paused podcast.
/// `announce` returns as soon as the sentence is queued: the run does not wait for the voice to finish. The audio session
/// is given back to other apps when the queue is empty, or at the latest by the safety net if iOS loses a completion callback.
final class SpeechRunAnnouncer: RunAnnouncing {
    func announce(_ text: String) async {
        await RunSpeaker.shared.speak(text)
    }
}

/// The synthesizer, kept for the whole life of the app and used on the main thread.
@MainActor
private final class RunSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = RunSpeaker()
    /// Wait before trying again to give back the audio session, if the system refused.
    private static let releaseRetryDelay = Duration.milliseconds(300)
    /// Pace of the safety net that watches the pending announcements.
    private static let watchdogInterval = Duration.seconds(5)
    /// Beyond this, an announcement is no longer awaited: a run sentence takes a few seconds to say.
    private static let maximumSpeechDuration = Duration.seconds(30)

    private let synthesizer = AVSpeechSynthesizer()
    private let voice = RunSpeaker.voice(for: PulseLocale.current)
    /// The announcements queued or in progress: the audio session is only given back at zero. `isSpeaking` is not enough,
    /// it may still be true when the delegate announces the end of the last sentence.
    private var pending = 0
    /// The safety net, active while announcements are awaited: iOS may lose the completion callback of a sentence, and the
    /// music would stay lowered.
    private var watchdog: Task<Void, Never>?
    /// The time of the last announcement queued.
    private var lastSpokenAt = ContinuousClock.now

    override private init() {
        super.init()
        synthesizer.delegate = self
    }

    /// The voice of the app language, with the region accent when iOS has one (« en-GB », « fr-CA »); otherwise the default
    /// voice of the language (« en-US » for English, « fr-FR » for French).
    nonisolated static func voice(for locale: Locale) -> AVSpeechSynthesisVoice? {
        let language = locale.language.languageCode?.identifier ?? "en"
        if let region = locale.region?.identifier, let voice = AVSpeechSynthesisVoice(language: "\(language)-\(region)") {
            return voice
        }
        return AVSpeechSynthesisVoice(language: language == "en" ? "en-US" : language == "fr" ? "fr-FR" : language)
    }

    func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        // A refusal of the audio session lets the voice cope with the one in place.
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        pending += 1
        lastSpokenAt = .now
        synthesizer.speak(utterance)
        watchPending()
    }

    /// Every 5 s while announcements are awaited: a synthesizer that has not spoken since the last announcement, or an
    /// announcement awaited for over 30 s, resets the counter and gives back the audio session, even without a callback.
    private func watchPending() {
        guard watchdog == nil else { return }
        watchdog = Task { @MainActor in
            while pending > 0 {
                try? await Task.sleep(for: Self.watchdogInterval)
                guard pending > 0 else { break }
                // An announcement queued just now gives the synthesizer time to start.
                let elapsed = ContinuousClock.now - lastSpokenAt
                let isStuck = elapsed > Self.maximumSpeechDuration
                guard (!synthesizer.isSpeaking && elapsed >= Self.watchdogInterval) || isStuck else { continue }
                if isStuck { synthesizer.stopSpeaking(at: .immediate) }
                pending = 0
                releaseAudioIfIdle(retrying: true)
            }
            watchdog = nil
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.utteranceEnded() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.utteranceEnded() }
    }

    private func utteranceEnded() {
        pending = max(0, pending - 1)
        releaseAudioIfIdle(retrying: true)
    }

    /// An announcement still queued keeps the session: the music only comes back up after the last one. A system refusal
    /// (session still busy) is retried once, a little later, if no announcement arrived in the meantime.
    private func releaseAudioIfIdle(retrying: Bool) {
        guard pending == 0 else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            guard retrying else { return }
            Task { @MainActor in
                try? await Task.sleep(for: Self.releaseRetryDelay)
                self.releaseAudioIfIdle(retrying: false)
            }
        }
    }
}
