import Foundation

/// The full-screen rest timer (issue #184). The model holds the open request (`isRestFullScreen`), which the view presents;
/// the screen sleep and the orientation (`RestScreenControl`) follow the full screen actually shown, from its appearance to
/// its disappearance. A request that is never shown (another presentation in progress) therefore changes nothing on the
/// phone, and a full screen still shown after the request ended keeps the screen on until it goes away.
extension LiveSessionModel {
    /// The rest time still needed to open: below it, the rest would end during the opening animation.
    static let minimumRestForFullScreen: TimeInterval = 1
    /// The time after which a request that was never shown is considered lost (another presentation was starting).
    static let lostRequestDelay: TimeInterval = 1

    /// Opens the full-screen rest timer, during a rest that still has at least one second to run. A second tap during the
    /// opening animation does nothing; a lost request (one second without being shown) is withdrawn then made again on the
    /// next turn, so that SwiftUI sees false then true and presents.
    public func openRestFullScreen() {
        let now = environment.now()
        guard !isRestScreenShown, let remaining = restRemaining(at: now),
              remaining >= Self.minimumRestForFullScreen else { return }
        guard isRestFullScreen else {
            isRestFullScreen = true
            restFullScreenRequestedAt = now
            return
        }
        guard let requestedAt = restFullScreenRequestedAt,
              now.timeIntervalSince(requestedAt) >= Self.lostRequestDelay else { return }
        isRestFullScreen = false
        restFullScreenReopen?.cancel()
        restFullScreenReopen = Task { [weak self] in
            guard let self, !Task.isCancelled, !self.isRestFullScreen else { return }
            self.openRestFullScreen()
        }
    }

    /// Withdraws the request (✕, swipe, rest ended or stopped, session minimized or finished): the view closes, and the screen
    /// sleep comes back when it disappears.
    public func closeRestFullScreen() {
        restFullScreenReopen?.cancel()
        restFullScreenReopen = nil
        restFullScreenRequestedAt = nil
        isRestFullScreen = false
    }

    /// The full screen just appeared: the screen stays on and landscape is allowed.
    func restFullScreenDidAppear() {
        guard !isRestScreenShown else { return }
        isRestScreenShown = true
        environment.restScreen.setPresented(true)
    }

    /// The full screen disappeared, through the model or through `dismiss()`: the screen sleep and portrait come back, and the
    /// request drops so that the next opening works.
    func restFullScreenDidDisappear() {
        closeRestFullScreen()
        guard isRestScreenShown else { return }
        isRestScreenShown = false
        environment.restScreen.setPresented(false)
    }

    /// Skip, −30 s down to now, an unvalidation or the Live Activity stopped the rest: the full screen closes.
    func closeRestFullScreenIfRestStopped() {
        if session.rest == nil { closeRestFullScreen() }
    }
}
