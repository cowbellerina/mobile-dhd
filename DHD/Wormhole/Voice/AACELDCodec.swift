import AVFoundation

/// Voice compression for the wormhole: 16 kHz mono PCM ↔ AAC-ELD packets of 512 frames (32 ms) each.
///
/// The encoder and decoder are separate objects because they run on different threads (the microphone tap and the
/// main actor). Each must stay on one thread.
enum AACELDCodec {
    static let sampleRate: Double = 16_000
    static let framesPerPacket: AVAudioFrameCount = 512
    static let bitRate = 24_000

    /// Mono Float32 at `sampleRate`: what the encoder takes and the decoder returns.
    static let pcmFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!

    static let compressedFormat: AVAudioFormat = {
        var description = AudioStreamBasicDescription(
            mSampleRate: sampleRate, mFormatID: kAudioFormatMPEG4AAC_ELD, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: framesPerPacket, mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0,
            mReserved: 0)
        return AVAudioFormat(streamDescription: &description)!
    }()

    enum CodecError: Error { case unavailable }

    final class Encoder {
        private let converter: AVAudioConverter
        /// Samples waiting for a whole packet.
        private var pending: [Float] = []

        init() throws {
            guard let converter = AVAudioConverter(from: pcmFormat, to: compressedFormat) else {
                throw CodecError.unavailable
            }
            converter.bitRate = bitRate
            self.converter = converter
        }

        /// The encoder's codec configuration. Both phones use the same settings, so a decoder can use a local
        /// encoder's cookie.
        var magicCookie: Data? { converter.magicCookie }

        /// Encodes mono Float32 PCM at `sampleRate`, of any length. Returns the whole packets it completes.
        func encode(_ buffer: AVAudioPCMBuffer) -> [Data] {
            guard let channel = buffer.floatChannelData?[0] else { return [] }
            pending.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))

            var packets: [Data] = []
            let size = Int(framesPerPacket)
            while pending.count >= size {
                let chunk = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: framesPerPacket)!
                chunk.frameLength = framesPerPacket
                pending.withUnsafeBufferPointer { chunk.floatChannelData![0].update(from: $0.baseAddress!, count: size) }
                pending.removeFirst(size)
                packets += encodeChunk(chunk)
            }
            return packets
        }

        private func encodeChunk(_ chunk: AVAudioPCMBuffer) -> [Data] {
            let output = AVAudioCompressedBuffer(format: compressedFormat, packetCapacity: 8,
                                                 maximumPacketSize: max(converter.maximumOutputPacketSize, 1))
            var supplied = false
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                if supplied {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return chunk
            }
            guard status != .error else {
                Log.audio.error("Encoding failed: \(error?.localizedDescription ?? "?", privacy: .public)")
                return []
            }
            guard let descriptions = output.packetDescriptions else { return [] }
            return (0..<Int(output.packetCount)).map { index in
                let description = descriptions[index]
                return Data(bytes: output.data.advanced(by: Int(description.mStartOffset)),
                            count: Int(description.mDataByteSize))
            }
        }
    }

    final class Decoder {
        private let converter: AVAudioConverter

        init() throws {
            guard let converter = AVAudioConverter(from: compressedFormat, to: pcmFormat) else {
                throw CodecError.unavailable
            }
            converter.magicCookie = try Encoder().magicCookie
            self.converter = converter
        }

        /// One packet's PCM, or `nil` if it doesn't decode.
        func decode(_ packet: Data) -> AVAudioPCMBuffer? {
            guard !packet.isEmpty else { return nil }
            let input = AVAudioCompressedBuffer(format: compressedFormat, packetCapacity: 1,
                                                maximumPacketSize: packet.count)
            packet.withUnsafeBytes { input.data.copyMemory(from: $0.baseAddress!, byteCount: packet.count) }
            input.byteLength = UInt32(packet.count)
            input.packetCount = 1
            input.packetDescriptions?[0] = AudioStreamPacketDescription(
                mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(packet.count))

            let output = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: framesPerPacket * 2)!
            var supplied = false
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                if supplied {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return input
            }
            guard status != .error, output.frameLength > 0 else {
                if status == .error {
                    Log.audio.error("Decoding failed: \(error?.localizedDescription ?? "?", privacy: .public)")
                }
                return nil
            }
            return output
        }
    }
}
