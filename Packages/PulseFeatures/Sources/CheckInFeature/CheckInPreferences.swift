/// What the user said about the check-in, kept on this iPhone (`UserDefaults`, read by `@AppStorage`).
public enum CheckInPreferences {
    /// True when the user said they wear neither a watch nor a band: the Today check-in banner no longer asks every morning whether
    /// their watch is flat, nor to connect Apple Health to measure their recovery. Settings → Apple Health brings it back.
    public static let noWatchKey = "checkIn.noWatch"
}
