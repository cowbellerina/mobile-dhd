import XCTest

final class GateScreenUITests: DHDUITestCase {
    private let addressNames = "Virgo, Triangulum, Taurus, Sextans, Scutum, Sculptor, Scorpius"
    private let other = ["orion", "hydra", "gemini", "aries", "norma", "cra", "mic"]
    private let otherNames = "Orion, Hydra, Gemini, Aries, Norma, Corona Australis, Microscopium"

    @MainActor
    private func openStargate(_ app: XCUIApplication) {
        switchMode(in: app)
    }

    @MainActor
    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    func testStargateTabShowsSeededAddress() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)

        let gateAddress = element("gate-address", in: app)
        XCTAssertTrue(gateAddress.waitForExistence(timeout: 3))
        XCTAssertEqual(gateAddress.value as? String, addressNames)
        XCTAssertEqual(element("gate-status", in: app).label, "Waiting for a dial")
    }

    @MainActor
    func testFirstOpenCreatesAnAddress() throws {
        let app = try launch()
        openStargate(app)

        XCTAssertTrue(element("gate-address", in: app).waitForExistence(timeout: 3))
        let saved = try savedGate()
        XCTAssertEqual((saved["address"] as? [String])?.count, 7)
    }

    @MainActor
    func testEditAddressOnTheDHD() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)
        element("gate-edit-address", in: app).tap()

        XCTAssertTrue(element("gate-address-picker", in: app).waitForExistence(timeout: 3))
        dial(other, in: app)
        app.buttons["dome"].tap()

        waitForValue(otherNames, of: element("gate-address", in: app))
        let saved = try savedGate()
        XCTAssertEqual(saved["address"] as? [String], other)
    }

    @MainActor
    func testCancelEditKeepsAddress() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)
        element("gate-edit-address", in: app).tap()

        XCTAssertTrue(element("gate-address-picker", in: app).waitForExistence(timeout: 3))
        dial(Array(other.prefix(3)), in: app)
        app.buttons["gate-address-cancel"].tap()

        waitForValue(addressNames, of: element("gate-address", in: app))
        let saved = try savedGate()
        XCTAssertEqual(saved["address"] as? [String], address)
    }

    @MainActor
    func testRenameGate() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)

        let nameButton = app.buttons["gate-name-button"]
        XCTAssertTrue(nameButton.waitForExistence(timeout: 3))
        XCTAssertEqual(nameButton.label, "Add a name")
        nameButton.tap()

        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.typeText("Abydos")
        app.alerts.buttons["Save"].tap()

        waitForLabel("Abydos", of: nameButton)
        let saved = try savedGate()
        XCTAssertEqual(saved["name"] as? String, "Abydos")
    }

    @MainActor
    func testHelpIsBehindTheInfoButton() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)

        let help = app.staticTexts["gate-help-text"]
        XCTAssertTrue(element("gate-address", in: app).waitForExistence(timeout: 3))
        XCTAssertFalse(help.exists, "No help text under the address")
        app.buttons["gate-help"].tap()
        XCTAssertTrue(help.waitForExistence(timeout: 3))
    }

    @MainActor
    func testIrisToggleShowsClosed() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)

        element("gate-iris-toggle", in: app).tap()
        waitForLabel("Iris closed", of: element("gate-status", in: app))
        element("gate-iris-toggle", in: app).tap()
        waitForLabel("Waiting for a dial", of: element("gate-status", in: app))
    }

    @MainActor
    func testMicHintShownWhenDenied() throws {
        let app = try launch(gate: ["address": address, "name": ""])
        openStargate(app)

        XCTAssertTrue(element("gate-mic-hint", in: app).waitForExistence(timeout: 3))
    }

    @MainActor
    private func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval = 3,
                              file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == %@", value)
        let result = XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: timeout)
        XCTAssertEqual(result, .completed, "Expected value '\(value)', got '\(element.value ?? "nil")'",
                       file: file, line: line)
    }
}
