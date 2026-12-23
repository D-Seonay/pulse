/// The session settings kept on this iPhone (`UserDefaults`, read by `@AppStorage`): they depend on how the phone is held,
/// not on the synced profile.
public enum LiveSessionPreferences {
    /// True when the rest timer opens full screen at each validated set that starts a rest (issue #184). Off by default: the
    /// banner is enough, the ring or the « agrandir » button opens full screen on demand.
    public static let restFullScreenKey = "live.restFullScreen"
}
