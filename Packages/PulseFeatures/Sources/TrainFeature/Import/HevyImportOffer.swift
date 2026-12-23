import PulseDesignSystem
import SwiftUI

/// « Tu viens d'une autre app ? »: the offer to import the Hevy history, where it matters most (empty history,
/// onboarding). The content of the row; the action (navigation link, sheet) is that of the screen that shows it.
public struct HevyImportOfferLabel: View {
    public init() {}

    public static var title: String { String(localized: "Tu viens d'une autre app ?", bundle: .module) }
    public static var detail: String {
        String(localized: "Importe ton historique Hevy : la progression part de tes charges dès la première séance.", bundle: .module)
    }

    public var body: some View {
        PulseRow(systemImage: "square.and.arrow.down", title: Self.title, detail: Self.detail)
    }
}
