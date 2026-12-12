import XCTest
@testable import DHD

@MainActor
final class GateAddressPickerModelTests: XCTestCase {
    private struct SaveFailed: Error {}

    private let address = ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"]
    private var feedback: GateFeedbackSpy!
    private var saved: [DialingSequence] = []

    override func setUp() async throws {
        feedback = GateFeedbackSpy()
        saved = []
    }

    private func makeModel(failing: Bool = false) -> GateAddressPickerModel {
        GateAddressPickerModel(feedback: feedback) { [unowned self] address in
            if failing { throw SaveFailed() }
            saved.append(address)
        }
    }

    func testGlyphsDialLikeTheDHD() {
        let model = makeModel()
        model.glyphTapped("earth")
        model.glyphTapped("earth")
        model.glyphTapped("taurus")
        XCTAssertEqual(model.sequence, ["earth", "taurus"])
        XCTAssertEqual(feedback.events, [.glyph, .glyph])
    }

    func testSaveNeedsSevenGlyphs() {
        let model = makeModel()
        address.prefix(6).forEach(model.glyphTapped)
        XCTAssertFalse(model.isComplete)
        XCTAssertFalse(model.save())
        XCTAssertEqual(saved, [])
    }

    func testSaveHandsOverTheAddress() {
        let model = makeModel()
        address.forEach(model.glyphTapped)
        XCTAssertTrue(model.isComplete)
        XCTAssertTrue(model.save())
        XCTAssertEqual(saved, [address])
        XCTAssertEqual(model.saves, 1)
    }

    func testSaveFailureKeepsThePicker() {
        let model = makeModel(failing: true)
        address.forEach(model.glyphTapped)
        XCTAssertFalse(model.save())
        XCTAssertEqual(model.sequence, address)
        XCTAssertEqual(model.saves, 0)
    }

    func testClear() {
        let model = makeModel()
        address.forEach(model.glyphTapped)
        model.clear()
        XCTAssertEqual(model.sequence, [])
        XCTAssertFalse(model.isComplete)
    }
}
