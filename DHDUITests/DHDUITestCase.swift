import XCTest

/// Base class for UI tests: launches the app against scratch storage files, with nearby gates and the microphone off,
/// and provides DHD helpers.
class DHDUITestCase: XCTestCase {
    /// An address not saved in the Cartouche unless a test seeds or saves it.
    let address = ["virgo", "triangulum", "taurus", "sextans", "scutum", "sculptor", "scorpio"]
    /// Scratch Cartouche file the app under test reads and writes (the runner and simulator share the filesystem).
    let cartoucheURL = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
    /// Scratch gate settings (address and name) for the Stargate tab.
    let gateURL = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)-gate.json")
    /// Scratch Local Cartouche.
    let localCartoucheURL = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)-local.json")

    override func tearDown() {
        for url in [cartoucheURL, gateURL, localCartoucheURL] {
            try? FileManager.default.removeItem(at: url)
        }
        super.tearDown()
    }

    /// Launches the app with `entries` (in the app's JSON format) as its Cartouche, `localEntries` as its Local
    /// Cartouche and `gate` (`address`, `name`) as its gate settings. Nearby gates are disabled (`DHD_DISABLE_NEARBY`):
    /// nothing advertises or browses, and the microphone counts as denied without a prompt. Sounds are muted
    /// (`DHD_MUTE_SOUNDS`). The app starts in `mode` (`dhd` or `stargate`); `nil` keeps the mode it was last in.
    @MainActor
    func launch(cartouche entries: [[String: Any]] = [], localCartouche localEntries: [[String: Any]] = [],
                gate: [String: Any]? = nil, mode: String? = "dhd") throws -> XCUIApplication {
        continueAfterFailure = false
        if !entries.isEmpty {
            try JSONSerialization.data(withJSONObject: entries).write(to: cartoucheURL)
        }
        if !localEntries.isEmpty {
            try JSONSerialization.data(withJSONObject: localEntries).write(to: localCartoucheURL)
        }
        if let gate {
            try JSONSerialization.data(withJSONObject: gate).write(to: gateURL)
        }
        let app = XCUIApplication()
        app.launchEnvironment["DHD_CARTOUCHE_FILE"] = cartoucheURL.path(percentEncoded: false)
        app.launchEnvironment["DHD_GATE_FILE"] = gateURL.path(percentEncoded: false)
        app.launchEnvironment["DHD_LOCAL_CARTOUCHE_FILE"] = localCartoucheURL.path(percentEncoded: false)
        app.launchEnvironment["DHD_DISABLE_NEARBY"] = "1"
        app.launchEnvironment["DHD_MUTE_SOUNDS"] = "1"  // no glyph hits or kawooshes through the Mac's speakers
        if let mode { app.launchEnvironment["DHD_MODE"] = mode }
        app.launch()
        return app
    }

    func savedLocalCartouche() throws -> [[String: Any]] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: localCartoucheURL)) as? [[String: Any]] ?? []
    }

    func savedGate() throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: gateURL)) as? [String: Any] ?? [:]
    }

    func entry(id: String, name: String, phoneNumber: String, sequence: [String]) -> [String: Any] {
        ["id": id, "name": name, "phoneNumber": phoneNumber, "dialingSequence": sequence]
    }

    func savedCartouche() throws -> [[String: Any]] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: cartoucheURL)) as? [[String: Any]] ?? []
    }

    @MainActor
    func dial(_ slugs: [String], in app: XCUIApplication) {
        for slug in slugs {
            app.buttons["glyph-\(slug)"].tap()
        }
    }

    /// Taps the corner button that switches between the DHD and the Stargate.
    @MainActor
    func switchMode(in app: XCUIApplication) {
        app.buttons["mode-switch"].firstMatch.tap()
    }

    @MainActor
    func chevron(_ number: Int, in app: XCUIApplication) -> XCUIElement {
        app.otherElements["chevron-\(number)"]
    }

    /// The unknown-address sheet's save button, once the sheet is up.
    @MainActor
    func saveAddressButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons["save-address-button"]
    }

    /// The banner confirming a saved address.
    @MainActor
    func savedBanner(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["saved-banner"].firstMatch
    }

    /// Waits for UI updates that happen after an animation (alert dismissal, auto-dial, reset after dialing).
    @MainActor
    func waitForLabel(_ label: String, of element: XCUIElement, timeout: TimeInterval = 3,
                      file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label == %@", label)
        let result = XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: timeout)
        XCTAssertEqual(result, .completed, "Expected label '\(label)', got '\(element.label)'", file: file, line: line)
    }
}
