@testable import ProfileFeature
import SwiftUI
import Testing

/// « Revoir les astuces » dans les Paramètres (issue #100).
@MainActor
struct SettingsTipsTests {
    /// Sans action de l'app (aperçus, tests), la ligne n'apparaît pas.
    @Test func theRowNeedsTheAppToResetTheTips() {
        let screens = ProfileAppScreens(healthDiagnostics: { AnyView(EmptyView()) }, dataDebug: nil,
                                        eraseConfirmation: { _ in AnyView(EmptyView()) })
        #expect(screens.reviewTips == nil)
    }

    /// Les astuces reviennent tout de suite, ou au prochain lancement quand le magasin repart de zéro ; celle de la Live
    /// Activity attend alors une nouvelle séance enregistrée.
    @Test func theFooterSaysWhenTheTipsComeBack() {
        #expect(TipsSettingsSection.footerText == """
            Balayer une série, archiver d'un appui long, toucher le calendrier : chaque astuce ne se montre qu'une fois. \
            Revues, elles reviennent tout de suite ou au prochain lancement ; celle de la Live Activity attend une nouvelle \
            séance enregistrée.
            """)
        #expect(TipsSettingsSection.reviewedText == """
            Les astuces reviendront une à la fois, au bon moment : tout de suite ou au prochain lancement. Celle de la Live \
            Activity attend une nouvelle séance enregistrée.
            """)
    }
}
