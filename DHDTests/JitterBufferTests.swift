import XCTest
@testable import DHD

final class JitterBufferTests: XCTestCase {
    private func packet(_ n: UInt16) -> Data { Data([UInt8(n & 0xFF), UInt8(n >> 8)]) }

    func testWaitsForDepth() {
        var buffer = JitterBuffer(depth: 3)
        buffer.push(packet(0), sequence: 0)
        buffer.push(packet(1), sequence: 1)
        XCTAssertNil(buffer.pop())
        buffer.push(packet(2), sequence: 2)
        XCTAssertEqual(buffer.pop(), packet(0))
    }

    func testReordersOutOfOrder() {
        var buffer = JitterBuffer(depth: 3)
        for n: UInt16 in [1, 0, 2] { buffer.push(packet(n), sequence: n) }
        XCTAssertEqual(buffer.pop(), packet(0))
        XCTAssertEqual(buffer.pop(), packet(1))
        XCTAssertEqual(buffer.pop(), packet(2))
    }

    func testSkipsLostPacket() {
        var buffer = JitterBuffer(depth: 3)
        for n: UInt16 in [0, 2, 3] { buffer.push(packet(n), sequence: n) }
        XCTAssertEqual(buffer.pop(), packet(0))
        XCTAssertNil(buffer.pop(), "Packet 1 is lost: one packet of silence")
        XCTAssertEqual(buffer.pop(), packet(2))
        XCTAssertEqual(buffer.pop(), packet(3))
    }

    func testWaitsOnUnderrunWithoutSkipping() {
        var buffer = JitterBuffer(depth: 1)
        buffer.push(packet(0), sequence: 0)
        XCTAssertEqual(buffer.pop(), packet(0))
        XCTAssertNil(buffer.pop())
        buffer.push(packet(1), sequence: 1)
        XCTAssertEqual(buffer.pop(), packet(1), "An empty buffer waits for the next packet instead of skipping it")
    }

    func testDropsLatePacket() {
        var buffer = JitterBuffer(depth: 3)
        for n: UInt16 in [0, 1, 2] { buffer.push(packet(n), sequence: n) }
        XCTAssertEqual(buffer.pop(), packet(0))
        XCTAssertEqual(buffer.pop(), packet(1))
        buffer.push(packet(0), sequence: 0)
        XCTAssertEqual(buffer.pop(), packet(2))
        XCTAssertNil(buffer.pop())
    }

    func testJumpsOverLongGap() {
        var buffer = JitterBuffer(depth: 2)
        for n: UInt16 in [0, 1] { buffer.push(packet(n), sequence: n) }
        XCTAssertEqual(buffer.pop(), packet(0))
        XCTAssertEqual(buffer.pop(), packet(1))
        // Nothing was sent for 300 packets (the iris was closed).
        for n: UInt16 in [302, 303] { buffer.push(packet(n), sequence: n) }
        XCTAssertNil(buffer.pop(), "One packet of silence, then straight to the newest audio")
        XCTAssertEqual(buffer.pop(), packet(302))
        XCTAssertEqual(buffer.pop(), packet(303))
    }

    func testTrimsBacklogSoDelayStaysLow() {
        var buffer = JitterBuffer(depth: 3)
        for n: UInt16 in 0..<20 { buffer.push(packet(n), sequence: n) }
        var popped: [Data] = []
        while let packet = buffer.pop() { popped.append(packet) }
        XCTAssertLessThanOrEqual(popped.count, buffer.maxBacklog)
        XCTAssertEqual(popped.last, packet(19))
    }

    func testSequenceWrapsAround() {
        var buffer = JitterBuffer(depth: 2)
        for n: UInt16 in [65534, 65535, 0, 1] { buffer.push(packet(n), sequence: n) }
        XCTAssertEqual(buffer.pop(), packet(65534))
        XCTAssertEqual(buffer.pop(), packet(65535))
        XCTAssertEqual(buffer.pop(), packet(0))
        XCTAssertEqual(buffer.pop(), packet(1))
    }
}
