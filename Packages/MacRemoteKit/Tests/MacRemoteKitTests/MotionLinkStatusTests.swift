import Testing

@testable import MacRemoteKit

struct MotionLinkStatusTests {
    @Test func bothLinksCount() {
        var status = MotionLinkStatus()
        status.received(via: .udp, at: 0)
        status.received(via: .bluetooth, at: 0.5)
        #expect(status.links(at: 1) == [.udp, .bluetooth])
    }

    /// A link with no packet in the last 2 s drops off the panel.
    @Test func staleLinkDrops() {
        var status = MotionLinkStatus()
        status.received(via: .bluetooth, at: 0)
        status.received(via: .udp, at: 2.5)
        #expect(status.links(at: 2.6) == [.udp])
    }

    @Test func noPacketsNoLinks() {
        #expect(MotionLinkStatus().links(at: 5).isEmpty)
    }
}
