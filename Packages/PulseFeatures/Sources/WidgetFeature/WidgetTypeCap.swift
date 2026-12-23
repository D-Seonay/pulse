import SwiftUI

/// The text size caps of the widgets, one per widget. No widget family (158 pt, 338 x 158, 338 x 354, the 76 pt circle, the
/// 66 pt rectangle) fits at the accessibility sizes: text grows up to `xxxLarge`, the VoiceOver label carries the rest.
///
/// Each public view applies its cap around the view that declares the `@ScaledMetric` properties: a `ScaledMetric` reads the
/// environment of the view that declares it, so a cap set in the body of that same view would not cap it.
public enum WidgetTypeCap {
    public static let loadSmall: DynamicTypeSize = .xxxLarge
    public static let loadCircular: DynamicTypeSize = .xxxLarge
    public static let streakSmall: DynamicTypeSize = .xxxLarge
    public static let streakCircular: DynamicTypeSize = .xxxLarge
    public static let nextWorkoutSmall: DynamicTypeSize = .xxxLarge
    public static let recoverySmall: DynamicTypeSize = .xxxLarge
    public static let sessionMedium: DynamicTypeSize = .xxxLarge
    public static let sessionRectangular: DynamicTypeSize = .xxxLarge
    public static let weekLarge: DynamicTypeSize = .xxxLarge

    /// All the caps, for the test: never beyond `accessibility3`.
    static let all: [DynamicTypeSize] = [loadSmall, loadCircular, streakSmall, streakCircular, nextWorkoutSmall, recoverySmall,
                                         sessionMedium, sessionRectangular, weekLarge]
}
