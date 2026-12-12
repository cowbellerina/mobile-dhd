import XCTest
@testable import DHD

final class ScreenAwakeTests: XCTestCase {
    func testStaysAwakeInStargateModeOrDuringAWormhole() {
        XCTAssertTrue(ScreenAwake.shouldStayAwake(inStargateMode: true, wormholeOpen: false, dialing: false))
        XCTAssertTrue(ScreenAwake.shouldStayAwake(inStargateMode: false, wormholeOpen: true, dialing: false))
        XCTAssertTrue(ScreenAwake.shouldStayAwake(inStargateMode: false, wormholeOpen: false, dialing: true))
        XCTAssertFalse(ScreenAwake.shouldStayAwake(inStargateMode: false, wormholeOpen: false, dialing: false))
    }
}
