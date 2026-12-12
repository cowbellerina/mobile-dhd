import MultipeerConnectivity
import XCTest
@testable import DHD

@MainActor
final class MultipeerLinkTests: XCTestCase {
    private func makeLink() -> MultipeerLink {
        MultipeerLink(localPeer: MCPeerID(displayName: "dhd-test"))
    }

    func testKeepAliveLastsUntilTheLinkCloses() {
        let link = makeLink()
        var stops = 0
        link.keepUntilClosed { stops += 1 }
        XCTAssertEqual(stops, 0, "Still open")

        link.close()
        XCTAssertEqual(stops, 1)

        link.close()
        XCTAssertEqual(stops, 1, "Stopped once")
    }

    func testKeepAliveHandedToAClosedLinkStopsAtOnce() {
        let link = makeLink()
        link.close()
        var stops = 0
        link.keepUntilClosed { stops += 1 }
        XCTAssertEqual(stops, 1)
    }
}
