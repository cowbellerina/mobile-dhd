import XCTest
@testable import DHD

final class GateArtworkTests: XCTestCase {
    func testNineChevronsAtTheirAngles() {
        let angles = Dictionary(uniqueKeysWithValues: GateArtwork.chevrons.map { ($0.number, $0.angle) })
        XCTAssertEqual(angles, [1: 40, 2: 80, 3: 120, 4: 240, 5: 280, 6: 320, 7: 0, 8: 160, 9: 200])
    }

    func testCellAngles() throws {
        XCTAssertEqual(GateArtwork.cellCount, 39)
        // The community gate's ring, in the show's order, turned so its one glyph that isn't on the DHD is last.
        XCTAssertEqual(try XCTUnwrap(GateArtwork.cellAngle(of: "mic")), 0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(GateArtwork.cellAngle(of: "capricorn")), 360.0 / 39, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(GateArtwork.cellAngle(of: "earth")), 26 * 360.0 / 39, accuracy: 0.001)
        let angles = Glyph.all.compactMap { GateArtwork.cellAngle(of: $0.slug) }
        XCTAssertEqual(angles.count, Glyph.all.count)
        XCTAssertEqual(Set(angles).count, angles.count)
        XCTAssertTrue(angles.allSatisfy { $0 < 38 * 360.0 / 39 + 0.001 })
        XCTAssertNil(GateArtwork.cellAngle(of: "nope"))
    }

    func testChevronOutlinesAreInsideTheArtwork() {
        for chevron in GateArtwork.chevrons {
            let bounds = chevron.outline.boundingRect
            XCTAssertFalse(bounds.isEmpty, "chevron \(chevron.number)")
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 900, height: 900).contains(bounds), "chevron \(chevron.number)")
        }
    }

    func testRingsAreOrderedOutward() {
        XCTAssertLessThan(GateArtwork.innerRadius, GateArtwork.glyphRingInnerRadius)
        XCTAssertLessThan(GateArtwork.glyphRingInnerRadius, GateArtwork.glyphRingOuterRadius)
        XCTAssertLessThan(GateArtwork.glyphRingOuterRadius, 450)
    }
}
