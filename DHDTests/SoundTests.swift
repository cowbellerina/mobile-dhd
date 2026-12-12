import XCTest
@testable import DHD

final class SoundTests: XCTestCase {
    func testEverySoundIsBundled() {
        for sound in DHDSound.allCases {
            XCTAssertNotNil(Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"), sound.rawValue)
        }
    }

    func testSoundsMutedOnlyByTheTestFlag() {
        XCTAssertTrue(DHDSound.areMuted(environment: ["DHD_MUTE_SOUNDS": "1"]))
        XCTAssertFalse(DHDSound.areMuted(environment: [:]))
        XCTAssertFalse(DHDSound.areMuted(environment: ["DHD_MUTE_SOUNDS": "0"]))
    }
}
