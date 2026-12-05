import Testing

@testable import MacRemoteKit

struct MotionLinkStatusTests {
    @Test func bothLinksCount() {
        var status = MotionLinkStatus()
        status.received(via: .udp, hold: 1, at: 0)
        status.received(via: .bluetooth, hold: 1, at: 0.01)
        #expect(status.links == [.udp, .bluetooth])
    }

    /// The phone sends only during a hold. Between holds the panel shows the links of the last hold.
    @Test func linksStayBetweenHolds() {
        var status = MotionLinkStatus()
        status.received(via: .udp, hold: 1, at: 0)
        status.received(via: .bluetooth, hold: 1, at: 0)
        status.received(via: .udp, hold: 1, at: 0.5)
        status.received(via: .bluetooth, hold: 1, at: 0.5)
        #expect(status.links == [.udp, .bluetooth])
    }

    /// A new hold shows only the links that carry it.
    @Test func newHoldStartsAgain() {
        var status = MotionLinkStatus()
        status.received(via: .udp, hold: 1, at: 0)
        status.received(via: .bluetooth, hold: 1, at: 0)
        status.received(via: .bluetooth, hold: 2, at: 30)
        #expect(status.links == [.bluetooth])
    }

    /// A link that stops in a hold drops off when the other link has carried the hold for ``MotionLinkStatus/window``
    /// more.
    @Test func linkThatStopsInAHoldDrops() {
        var status = MotionLinkStatus()
        status.received(via: .udp, hold: 1, at: 0)
        status.received(via: .bluetooth, hold: 1, at: 0)
        status.received(via: .bluetooth, hold: 1, at: 0.9)
        #expect(status.links == [.udp, .bluetooth])
        status.received(via: .bluetooth, hold: 1, at: 1.1)
        #expect(status.links == [.bluetooth])
    }

    /// A late copy of an old hold does not change the links of the new hold.
    @Test func lateOldHoldIsIgnored() {
        var status = MotionLinkStatus()
        status.received(via: .bluetooth, hold: 2, at: 10)
        status.received(via: .udp, hold: 1, at: 10.01)
        #expect(status.links == [.bluetooth])
    }

    @Test func noPacketsNoLinks() {
        #expect(MotionLinkStatus().links.isEmpty)
    }
}
