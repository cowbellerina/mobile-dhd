import XCTest
@testable import DHD

final class WormholeFrameTests: XCTestCase {
    func testControlRoundTrip() {
        let messages: [WormholeMessage] = [.hello(gateName: nil), .hello(gateName: "Abydos"),
                                           .iris(closed: true), .iris(closed: false), .shutdown]
        for message in messages {
            let frame = WormholeFrame.control(message)
            XCTAssertEqual(WormholeFrame(frame.encoded()), frame)
        }
    }

    func testAudioRoundTrip() {
        let frame = WormholeFrame.audio(Data([0, 1, 2, 250]))
        XCTAssertEqual(frame.encoded().first, 0x02)
        XCTAssertEqual(WormholeFrame(frame.encoded()), frame)
    }

    func testGarbageIsNil() {
        XCTAssertNil(WormholeFrame(Data()))
        XCTAssertNil(WormholeFrame(Data([0x09])))
        XCTAssertNil(WormholeFrame(Data([0x01, 0x7B])))
    }
}
