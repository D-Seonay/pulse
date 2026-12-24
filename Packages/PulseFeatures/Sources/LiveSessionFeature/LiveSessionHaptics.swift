import PulseDesignSystem

/// The session haptics (spec M4 §14.4). The model calls them through this, so tests can count them. `exerciseDone` and `sessionDone`
/// follow the double vibration of the completion when it finishes an exercise or the session; `tick` marks an addition and the last
/// three seconds of rest; `soft` a step back (uncomplete, delete).
struct LiveSessionHaptics {
    var light: @MainActor () -> Void
    var validation: @MainActor () -> Void
    var restEnded: @MainActor () -> Void
    var exerciseDone: @MainActor () -> Void = {}
    var sessionDone: @MainActor () -> Void = {}
    var tick: @MainActor () -> Void = {}
    var soft: @MainActor () -> Void = {}

    static let system = LiveSessionHaptics(
        light: { PulseHaptics.light() }, validation: { PulseHaptics.validation() }, restEnded: { PulseHaptics.restEnded() },
        exerciseDone: { PulseHaptics.success() }, sessionDone: { PulseHaptics.celebration() },
        tick: { PulseHaptics.tick() }, soft: { PulseHaptics.soft() })
}
