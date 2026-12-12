import XCTest
@testable import DHD

@MainActor
final class LocalCartoucheViewModelTests: XCTestCase {
    private var directory: TemporaryDirectory!
    private var storage: LocalCartoucheStorage!
    private let abydos = LocalCartoucheEntry(id: "1", name: "Abydos",
                                             dialingSequence: ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"])
    private let chulak = LocalCartoucheEntry(id: "2", name: "Chulak",
                                             dialingSequence: ["orion", "hydra", "gemini", "aries", "norma", "cra", "mic"])

    override func setUp() async throws {
        directory = TemporaryDirectory()
        storage = LocalCartoucheStorage(fileURL: directory.url.appending(path: "local-cartouche.json"))
        try storage.save([abydos, chulak])
    }

    override func tearDown() async throws {
        directory.remove()
    }

    func testSearchByNameAndGlyph() {
        let model = LocalCartoucheViewModel(storage: storage)
        model.load()
        XCTAssertEqual(model.entries(matching: ""), [abydos, chulak])
        XCTAssertEqual(model.entries(matching: " aby "), [abydos])
        XCTAssertEqual(model.entries(matching: "Orion"), [chulak])
        XCTAssertEqual(model.entries(matching: "corona"), [chulak], "Matches glyph names, not slugs")
        XCTAssertEqual(model.entries(matching: "ABYDÓS"), [abydos], "Ignores case and diacritics")
        XCTAssertEqual(model.entries(matching: "zzz"), [])
    }

    func testDeleteReloads() throws {
        let model = LocalCartoucheViewModel(storage: storage)
        model.load()
        model.delete(abydos)
        XCTAssertEqual(model.entries, [chulak])
        XCTAssertEqual(try storage.load(), [chulak])
    }
}
