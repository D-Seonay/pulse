import AppIntents

/// Pulse's shortcuts, offered by Siri, Spotlight and the Shortcuts app. The phrases are in French, the app's language
/// (`CFBundleDevelopmentRegion` set to `fr`); `AppShortcuts.xcstrings`, also in French, repeats them as they are so that
/// the French table exists whatever the project's language setting. They all carry the app name.
struct PulseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecoveryScoreIntent(),
            phrases: [
                "Quel est mon score de récupération dans \(.applicationName)",
                "Mon score de récupération \(.applicationName)",
                "Comment je récupère selon \(.applicationName)"
            ],
            shortTitle: "Score de récupération",
            systemImageName: "heart")
        AppShortcut(
            intent: StartTodaySessionIntent(),
            phrases: [
                "Démarrer la séance du jour dans \(.applicationName)",
                "Lance ma séance \(.applicationName)",
                "Démarrer ma séance avec \(.applicationName)"
            ],
            shortTitle: "Séance du jour",
            systemImageName: "dumbbell")
        AppShortcut(
            intent: TakeSupplementIntent(),
            phrases: [
                "J'ai pris ma \(\.$supplement) dans \(.applicationName)",
                "J'ai pris mon \(\.$supplement) dans \(.applicationName)",
                "J'ai pris \(\.$supplement) avec \(.applicationName)",
                "Cocher un complément dans \(.applicationName)"
            ],
            shortTitle: "Complément pris",
            systemImageName: "pills")
        AppShortcut(
            intent: StartRunIntent(),
            phrases: [
                "Lancer une course avec \(.applicationName)",
                "Lance une course \(.applicationName)",
                "Courir avec \(.applicationName)"
            ],
            shortTitle: "Lancer une course",
            systemImageName: "figure.run")
        AppShortcut(
            intent: OneRepMaxIntent(),
            phrases: [
                "Quel est mon 1RM au \(\.$exercise) dans \(.applicationName)",
                "Mon 1RM au \(\.$exercise) dans \(.applicationName)",
                "Quel est mon 1RM dans \(.applicationName)",
                "Mon 1RM estimé dans \(.applicationName)"
            ],
            shortTitle: "1RM estimé",
            systemImageName: "scalemass")
        AppShortcut(
            intent: MonthRecordsIntent(),
            phrases: [
                "Mes records du mois dans \(.applicationName)",
                "Quels sont mes records du mois dans \(.applicationName)",
                "Mes records \(.applicationName)"
            ],
            shortTitle: "Records du mois",
            systemImageName: "trophy")
        AppShortcut(
            intent: WeekSessionsIntent(),
            phrases: [
                "Combien de séances cette semaine dans \(.applicationName)",
                "Mes séances de la semaine dans \(.applicationName)",
                "Combien de séances j'ai faites cette semaine avec \(.applicationName)"
            ],
            shortTitle: "Séances de la semaine",
            systemImageName: "calendar")
    }
}
