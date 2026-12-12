import XCTest
@testable import DHD

final class GateSettingsTests: XCTestCase {
    func testRandomIsSevenDistinctKnownGlyphs() {
        let settings = GateSettings.random()
        XCTAssertEqual(settings.address.count, 7)
        XCTAssertEqual(Set(settings.address).count, 7)
        XCTAssertTrue(settings.address.allSatisfy { Glyph.named($0) != nil })
        XCTAssertEqual(settings.name, "")
    }

    func testStoreRoundTripAndMissingIsNil() throws {
        let directory = TemporaryDirectory()
        defer { directory.remove() }
        let store = GateSettingsStore(fileURL: directory.url.appending(path: "gate.json"))
        XCTAssertNil(store.load())
        let settings = GateSettings(address: ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"], name: "Abydos")
        try store.save(settings)
        XCTAssertEqual(store.load(), settings)
    }

    func testIrisRoundTrips() throws {
        let directory = TemporaryDirectory()
        defer { directory.remove() }
        let store = GateSettingsStore(fileURL: directory.url.appending(path: "gate.json"))
        var settings = GateSettings.random()
        settings.isIrisClosed = true
        try store.save(settings)
        XCTAssertEqual(store.load()?.isIrisClosed, true)
    }

    func testSettingsSavedBeforeTheIrisLoadWithItOpen() throws {
        let json = #"{"address":["earth","taurus","cetus","virgo","leo","lynx","libra"],"name":"Abydos"}"#
        let settings = try JSONDecoder().decode(GateSettings.self, from: Data(json.utf8))
        XCTAssertEqual(settings.name, "Abydos")
        XCTAssertFalse(settings.isIrisClosed)
    }
}
