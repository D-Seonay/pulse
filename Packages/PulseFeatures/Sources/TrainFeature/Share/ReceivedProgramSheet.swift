import PulseDesignSystem
import SwiftUI

/// The sheet of a program received by link (design of 2026-12-26, §7.2): what the link holds, with « En faire mon
/// programme » and « Ajouter sans l'activer » docked under it, in reach however long the program is (`docksFooter` says
/// when they are not). A link written by a later version of Pulse, or a damaged one, says so and only offers to close.
public struct ReceivedProgramSheet: View {
    /// Kept by the sheet: the first model received wins, as `@State` does.
    @State private var model: ReceivedProgramModel
    private let onClose: () -> Void
    private let onActivated: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `onClose`: « Fermer » was tapped. `onActivated`: the program is now the active one, and the sheet has nothing left
    /// to show.
    public init(model: ReceivedProgramModel, onClose: @escaping () -> Void, onActivated: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
        self.onActivated = onActivated
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                    content
                }
                .padding(PulseMetrics.spacing)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
            .pulseScreenBackground(aura: 0.5)
            .navigationTitle(String(localized: "Programme reçu", bundle: .module))
            .pulseInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Fermer", bundle: .module), action: onClose)
                        .disabled(model.isSaving)
                }
            }
            .pulseAnnounceError(model.errorMessage)
            .pulseAnnounce(model.completion == .added ? TrainText.receivedProgramAdded : nil)
        }
        // A save in progress ends before the sheet goes: its result is shown, or the app is told.
        .interactiveDismissDisabled(model.isSaving)
        .accessibilityIdentifier(TrainIdentifiers.receivedProgram)
        .task { await model.load() }
        .onChange(of: model.completion) { _, completion in
            if completion == .activated { onActivated() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.content {
        case .loading:
            // Reading a link is immediate: nothing to show in the meantime.
            EmptyView()
        case .program(let summary):
            ReceivedProgramSections(summary: summary)
            if !docksFooter { footer(of: summary) }
        case .newer:
            ReceivedProgramClosing(message: TrainText.linkFromNewerVersion, onClose: onClose)
        case .unreadable:
            ReceivedProgramClosing(message: TrainText.linkUnreadable, onClose: onClose)
        }
    }

    /// The footer of a readable program stays at the bottom of the sheet while the program scrolls behind it. At
    /// accessibility sizes it goes back to the end of the content, as in onboarding: docked, two buttons and a sentence
    /// that tall would hide half of the program.
    private var docksFooter: Bool {
        !dynamicTypeSize.isAccessibilitySize
    }

    @ViewBuilder
    private var dock: some View {
        if docksFooter, case .program(let summary) = model.content {
            footer(of: summary)
                .padding(.horizontal, PulseMetrics.spacing)
                .padding(.top, ReceivedProgramDockBackground.fade)
                .padding(.bottom, PulseSpacing.sm)
                .background { ReceivedProgramDockBackground() }
        }
    }

    /// Under a readable program: its two buttons, then where the program went once it is added.
    @ViewBuilder
    private func footer(of summary: ReceivedProgramSummary) -> some View {
        if model.completion == .added {
            ReceivedProgramClosing(message: TrainText.receivedProgramAdded, isConfirmation: true, onClose: onClose)
        } else {
            ReceivedProgramActions(model: model, mentionsCurrentProgram: summary.mentionsCurrentProgram)
        }
    }
}

/// Behind the docked footer: the rows of the program fade out over its top margin instead of being cut by an edge, and
/// the paper goes down to the bottom of the sheet.
private struct ReceivedProgramDockBackground: View {
    static let fade: CGFloat = PulseSpacing.lg

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [PulsePalette.background.opacity(0), PulsePalette.background], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.fade)
            PulsePalette.background
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

/// The two buttons of the sheet and, above them, the save that failed.
private struct ReceivedProgramActions: View {
    let model: ReceivedProgramModel
    let mentionsCurrentProgram: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let message = model.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(String(localized: "En faire mon programme", bundle: .module)) {
                Task { await model.makeActive() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier(TrainIdentifiers.receivedProgramActivate)
            if mentionsCurrentProgram {
                Text(String(localized: "Ton programme actuel reste dans tes programmes.", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            Button(String(localized: "Ajouter sans l'activer", bundle: .module)) {
                Task { await model.addOnly() }
            }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityIdentifier(TrainIdentifiers.receivedProgramAdd)
        }
        .disabled(model.isSaving || model.completion != nil)
    }
}

/// A sentence and « Fermer »: a link that cannot be opened, or the program once added (`isConfirmation`).
private struct ReceivedProgramClosing: View {
    let message: String
    var isConfirmation = false
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if isConfirmation {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(PulsePalette.ok)
                        .accessibilityHidden(true)
                }
                Text(message)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(String(localized: "Fermer", bundle: .module), action: onClose)
                .buttonStyle(PrimaryButtonStyle())
        }
    }
}

#if DEBUG
/// The sheet of `fragment` on the in-memory tab, where « PPL » is the active program.
private struct ReceivedProgramPreviewHost: View {
    let fragment: String
    @State private var model: ReceivedProgramModel?

    var body: some View {
        Group {
            if let model {
                ReceivedProgramSheet(model: model, onClose: {}, onActivated: {})
            } else {
                ProgressView()
            }
        }
        .task {
            let train = await TrainPreviewSupport.model(now: TrainPreviewSupport.date(day: 2, hour: 9), templateID: "ppl-3")
            model = train.receivedProgramModel(id: UUID(), fragment: fragment)
        }
        .preferredColorScheme(.light)
    }
}

#Preview("Received program: the example of the design") {
    ReceivedProgramPreviewHost(fragment: """
        v1.RU9BTsMwEPxKtOcNOKGtio89II4cuEU-OMZKI7mOsWOgivJ3xkopF69nd2Z2diFPkl51nqvH6qQTMX2T7AT77Bw3W7mhVjF9YLjcNWD_oNFRb7051yHa\
        lOpex946R7zjAzeCj9y0QjE8nwps9nx82PNBKLXyZrXt3ZxCTuc6BwK5CPE839Z3XVEjRIeB-Cvq3-ZlmubRD7CKJBe6omV1ugJfSO7EuiK_ued_H6MebHXR\
        Y5o8OAEkcnouURL-OGo0NiSCyn5iZnTvbCFqgC8b59Fo95bLpRQH9HIINgKMHlta3EgxkUR8MhPJOWa7qvUX
        """)
}

#Preview("Received program: a link from a later version") {
    ReceivedProgramPreviewHost(fragment: "v2.x")
}

#Preview("Received program: a damaged link") {
    ReceivedProgramPreviewHost(fragment: "v1.x")
}
#endif
