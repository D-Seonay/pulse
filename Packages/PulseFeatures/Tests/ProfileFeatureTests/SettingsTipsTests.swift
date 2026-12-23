@testable import ProfileFeature
import SwiftUI
import Testing

/// « Revoir les astuces » in Settings (issue #100).
@MainActor
struct SettingsTipsTests {
    /// Without an app action (previews, tests), the row does not appear.
    @Test func theRowNeedsTheAppToResetTheTips() {
        let screens = ProfileAppScreens(healthDiagnostics: { AnyView(EmptyView()) }, dataDebug: nil,
                                        eraseConfirmation: { _ in AnyView(EmptyView()) })
        #expect(screens.reviewTips == nil)
    }

    /// The tips come back right away, or at the next launch when the store starts from scratch; the Live Activity one then waits for
    /// a new recorded session.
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
