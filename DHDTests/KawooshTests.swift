import AVFoundation
import Metal
import XCTest
@testable import DHD

final class KawooshTests: XCTestCase {
    func testSurgeHoldsWhileThePlumeIsOutThenSettles() {
        XCTAssertEqual(Kawoosh.surge(after: 0), 1)
        XCTAssertEqual(Kawoosh.surge(after: Kawoosh.surgeHold), 1)
        XCTAssertEqual(Kawoosh.surge(after: Kawoosh.surgeHold + Kawoosh.surgeFade), 0)
        XCTAssertEqual(Kawoosh.surge(after: 60), 0)
        let samples = stride(from: 0.0, through: 6, by: 0.1).map(Kawoosh.surge(after:))
        XCTAssertEqual(samples, samples.sorted(by: >), "the surge only ever dies down")
    }

    /// SwiftUI looks shaders up by name at draw time and draws nothing if one is missing.
    /// Kawoosh-1.wav (scripts/import_sounds.sh) lasts `soundDuration`, and the kawoosh isn't over until its sound,
    /// the plume and the pool's surge all are: the voice waits for that.
    func testTheKawooshIsOverOnceItsSoundPlumeAndSurgeAre() throws {
        let url = try XCTUnwrap(Bundle(for: GateViewModel.self).url(forResource: DHDSound.kawoosh.rawValue,
                                                                    withExtension: "wav"))
        XCTAssertEqual(try AVAudioPlayer(contentsOf: url).duration, Kawoosh.soundDuration, accuracy: 0.05)
        XCTAssertGreaterThanOrEqual(Kawoosh.effectDuration, Kawoosh.soundDuration)
        XCTAssertGreaterThanOrEqual(Kawoosh.effectDuration, Kawoosh.duration)
        XCTAssertGreaterThanOrEqual(Kawoosh.effectDuration, Kawoosh.surgeHold + Kawoosh.surgeFade)
        XCTAssertEqual(Kawoosh.surge(after: Kawoosh.effectDuration), 0)
    }

    func testShadersAreInTheAppsMetalLibrary() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let library = try device.makeDefaultLibrary(bundle: Bundle(for: GateViewModel.self))
        XCTAssertTrue(library.functionNames.contains("eventHorizon"))
        XCTAssertTrue(library.functionNames.contains("gateLight"))
    }
}

final class KawooshVideoTests: XCTestCase {
    /// scripts/render_kawoosh.sh writes it; it must keep pace with the pool forming under it (`Kawoosh.surge`).
    func testTheRenderIsInTheAppWithAlphaAndTheKawooshsLength() async throws {
        let url = try XCTUnwrap(Bundle(for: GateViewModel.self).url(forResource: "Kawoosh", withExtension: "mov"))
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let characteristics = try await track.load(.mediaCharacteristics)
        XCTAssertTrue(characteristics.contains(.containsAlphaChannel))
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, Kawoosh.duration, accuracy: 0.05)
    }
}
