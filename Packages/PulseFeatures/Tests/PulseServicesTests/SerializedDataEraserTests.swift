import PulseDomain
import PulseServices
import Testing

/// An eraser that notes its calls and what the widget had already received at that moment.
actor RecordingEraser: DataEraser {
    private let widgets: StubWidgetPublisher
    private(set) var calls: [EraseOptions] = []
    private(set) var publishedAtErase: Int?

    init(widgets: StubWidgetPublisher) {
        self.widgets = widgets
    }

    func eraseEverything(options: EraseOptions) async throws {
        calls.append(options)
        publishedAtErase = await widgets.published.count
    }
}

struct SerializedDataEraserTests {
    /// Publishing the snapshot is suspended: without a queue, the deletion would go before it, and the widget
    /// would receive the score after the erasure.
    @Test func eraseWaitsForTheRunningRefresh() async throws {
        let gate = Gate()
        let fixture = RefresherFixture(scenario: .goodNight, holdingPublishesAt: gate)
        try await fixture.adopt()
        let inner = RecordingEraser(widgets: fixture.widgets)
        let eraser = SerializedDataEraser(refresher: fixture.refresher, inner: inner)

        async let refresh = fixture.refresher.refresh(origin: .foreground)
        await gate.waitForArrival()
        async let erase: Void = eraser.eraseEverything(options: EraseOptions(includeAppleHealth: true))
        try await Task.sleep(for: .milliseconds(100))
        #expect(await inner.calls.isEmpty)
        await gate.open()
        _ = await refresh
        try await erase

        #expect(await inner.calls == [EraseOptions(includeAppleHealth: true)])
        let published = await fixture.widgets.published.count
        #expect(published == 1)
        #expect(await inner.publishedAtErase == published)
    }
}
