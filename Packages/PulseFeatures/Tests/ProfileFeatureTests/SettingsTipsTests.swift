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

    @Test func theFooterSaysWhatHappens() {
        #expect(TipsSettingsSection.footerText
                == "Balayer une série, archiver d'un appui long, toucher le calendrier : chaque astuce ne se montre qu'une fois.")
        #expect(TipsSettingsSection.reviewedText == "Les astuces reviendront, une à la fois, au bon moment.")
    }
}
