import AVFoundation
import UIKit
import XCTest
@testable import DHD

final class IrisTests: XCTestCase {
    /// scripts/import_sounds.sh writes them; the blades move for as long as they play.
    func testTheIrisTimingsAreTheSoundsLengths() throws {
        for (sound, duration) in [(DHDSound.irisClose, Iris.closeDuration), (.irisOpen, Iris.openDuration)] {
            let url = try XCTUnwrap(Bundle(for: GateViewModel.self).url(forResource: sound.rawValue,
                                                                        withExtension: "wav"), sound.rawValue)
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertEqual(player.duration, duration, accuracy: 0.05, sound.rawValue)
        }
    }

    /// scripts/render_iris.sh writes them; they must keep pace with the iris sounds (`Iris`'s durations).
    func testTheRendersAreInTheAppWithAlphaAndTheIrisTimings() async throws {
        for (name, duration) in [("IrisClose", Iris.closeDuration), ("IrisOpen", Iris.openDuration)] {
            let url = try XCTUnwrap(Bundle(for: GateViewModel.self).url(forResource: name, withExtension: "mov"), name)
            let asset = AVURLAsset(url: url)
            let tracks = try await asset.loadTracks(withMediaType: .video)
            let track = try XCTUnwrap(tracks.first, name)
            let characteristics = try await track.load(.mediaCharacteristics)
            XCTAssertTrue(characteristics.contains(.containsAlphaChannel), name)
            let length = try await asset.load(.duration).seconds
            XCTAssertEqual(length, duration, accuracy: 0.05, name)
        }
        XCTAssertNotNil(UIImage(named: "IrisClosed", in: Bundle(for: GateViewModel.self), with: nil))
    }
}
