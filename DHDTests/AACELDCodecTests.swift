import AVFoundation
import XCTest
@testable import DHD

final class AACELDCodecTests: XCTestCase {
    /// One second of a 440 Hz sine at the codec's sample rate, in odd-sized chunks like a microphone tap delivers.
    private func sineChunks() -> [AVAudioPCMBuffer] {
        let format = AACELDCodec.pcmFormat
        var chunks: [AVAudioPCMBuffer] = []
        var sample = 0
        let total = Int(AACELDCodec.sampleRate)
        while sample < total {
            let count = min(700, total - sample)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
            buffer.frameLength = AVAudioFrameCount(count)
            for i in 0..<count {
                buffer.floatChannelData![0][i] = 0.5 * sinf(2 * .pi * 440 * Float(sample + i) / Float(AACELDCodec.sampleRate))
            }
            chunks.append(buffer)
            sample += count
        }
        return chunks
    }

    func testEncodesSineIntoSmallPackets() throws {
        let encoder = try AACELDCodec.Encoder()
        let packets = sineChunks().flatMap(encoder.encode)
        XCTAssertGreaterThanOrEqual(packets.count, 25)
        for packet in packets {
            XCTAssertTrue((1...400).contains(packet.count), "Packet of \(packet.count) bytes")
        }
    }

    func testDecodeRoundTripIsNotSilent() throws {
        let encoder = try AACELDCodec.Encoder()
        let decoder = try AACELDCodec.Decoder()
        let packets = sineChunks().flatMap(encoder.encode)
        let buffers = packets.compactMap(decoder.decode)
        XCTAssertFalse(buffers.isEmpty)
        let loudest = buffers.map { buffer -> Float in
            let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
            return sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
        }.max() ?? 0
        XCTAssertGreaterThan(loudest, 0.01)
    }
}
