import SwiftUI
import TrainFeature

/// The sheet of a program received by link, kept apart to keep `MainTabView` under the allowed length.
extension MainTabView {
    /// The received program to show as a sheet over the tabs: none while a live session, a run or a past-session entry
    /// covers them, and none while the week recap is up. The request is read here rather than in the binding: the tabs
    /// are evaluated again when what covered them closes, and the sheet follows. Closing the sheet forgets the request.
    var shownSharedProgram: Binding<SharedProgramRequest?> {
        let isCovered = liveSession.isPresented || run.isPresented || pastSession.isPresented
        let request = router.presentableSharedProgram(isCovered: isCovered)
        return Binding(get: { request }, set: { router.sharedProgram = $0 })
    }

    /// The sheet of `request`. `TrainModel` keeps one model per request: the link is read, and counted, once however
    /// many times the sheet is built. Once the program is the active one, the sheet closes on the « Séance » tab.
    func sharedProgramSheet(_ request: SharedProgramRequest) -> some View {
        let model = train.receivedProgramModel(id: request.id, fragment: request.fragment)
        return ReceivedProgramSheet(model: model, onClose: { router.sharedProgram = nil }, onActivated: {
            router.sharedProgram = nil
            router.selectedTab = .session
        })
    }
}
