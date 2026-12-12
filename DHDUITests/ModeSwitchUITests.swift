import XCTest

final class ModeSwitchUITests: DHDUITestCase {
    @MainActor
    private func gateStatus(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["gate-status"].firstMatch
    }

    @MainActor
    func testTabBarHasNoStargate() throws {
        let app = try launch()

        XCTAssertTrue(app.tabBars.buttons["DHD"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.tabBars.buttons["Cartouche"].exists)
        XCTAssertFalse(app.tabBars.buttons["Stargate"].exists)
    }

    @MainActor
    func testSwitchToStargateAndBack() throws {
        let app = try launch()

        switchMode(in: app)
        XCTAssertTrue(gateStatus(in: app).waitForExistence(timeout: 3))
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Stargate mode has no tab bar")

        switchMode(in: app)
        XCTAssertTrue(app.buttons["dome"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.tabBars.buttons["Cartouche"].exists)
    }

    @MainActor
    func testReopensInLastMode() throws {
        let app = try launch()
        switchMode(in: app)
        XCTAssertTrue(gateStatus(in: app).waitForExistence(timeout: 3))
        app.terminate()

        let relaunched = try launch(mode: nil)
        XCTAssertTrue(gateStatus(in: relaunched).waitForExistence(timeout: 3))
    }

    @MainActor
    func testSwitchWithAddressDialedNeedsNoConfirmation() throws {
        // A gate search can't be held open in UI tests (nearby is off, so it ends at once and the unknown-address
        // sheet takes over); `DHDGateDialingTests.testLeavingDuringSearchDropsLateConnection` covers that case.
        let app = try launch()
        dial(Array(address.prefix(3)), in: app)
        switchMode(in: app)

        XCTAssertTrue(gateStatus(in: app).waitForExistence(timeout: 3))
        XCTAssertFalse(app.sheets.firstMatch.exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
