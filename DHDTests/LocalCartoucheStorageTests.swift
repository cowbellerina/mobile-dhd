import XCTest
@testable import DHD

final class LocalCartoucheStorageTests: XCTestCase {
    private var directory: TemporaryDirectory!
    private var storage: LocalCartoucheStorage!

    private let abydos = LocalCartoucheEntry(id: "1", name: "Abydos",
                                             dialingSequence: ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"])
    private let chulak = LocalCartoucheEntry(id: "2", name: "Chulak",
                                             dialingSequence: ["orion", "hydra", "gemini", "aries", "norma", "cra", "mic"])

    override func setUp() {
        directory = TemporaryDirectory()
        storage = LocalCartoucheStorage(fileURL: directory.url.appending(path: "nested/local-cartouche.json"))
    }

    override func tearDown() {
        directory.remove()
    }

    func testRoundTrip() throws {
        try storage.add(abydos)
        try storage.add(chulak)
        XCTAssertEqual(try storage.load(), [abydos, chulak])
    }

    func testDeleteRemovesOnlyMatching() throws {
        try storage.save([abydos, chulak])
        try storage.delete(id: "1")
        XCTAssertEqual(try storage.load(), [chulak])
    }

    func testLiveFilesAreSeparate() throws {
        try XCTSkipIf(LocalCartoucheStorage.overridePath != nil, "Live path is overridden")
        XCTAssertNotEqual(CartoucheStorage.live.fileURL, LocalCartoucheStorage.live.fileURL)
        XCTAssertEqual(LocalCartoucheStorage.live.fileURL.lastPathComponent, "local-cartouche.json")
    }
}
