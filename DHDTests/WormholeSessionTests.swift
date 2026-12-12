import XCTest
@testable import DHD

@MainActor
final class WormholeSessionTests: XCTestCase {
    private var link: FakeLink!
    private var voice: FakeVoice!
    private var ends: [WormholeSession.EndReason] = []

    override func setUp() async throws {
        link = FakeLink()
        voice = FakeVoice()
        ends = []
    }

    private func makeSession(_ role: WormholeSession.Role, gateName: String? = nil) async -> WormholeSession {
        let session = WormholeSession(role: role, link: link, voice: voice, gateName: gateName)
        session.onEnd = { [unowned self] in ends.append($0) }
        await session.start()
        return session
    }

    func testStartForwardsOutgoingPackets() async {
        let session = await makeSession(.dhd)
        voice.capture(Data([1]))
        XCTAssertTrue(session.isOpen)
        XCTAssertTrue(session.canBeHeard)
        XCTAssertEqual(link.sentAudio, [Data([1])])
    }

    func testIncomingAudioPlays() async {
        let session = await makeSession(.dhd)
        link.emit(.audio(Data([7])))
        XCTAssertEqual(voice.received, [Data([7])])
        XCTAssertTrue(session.isOpen)
    }

    func testGateIrisPausesAudioBothWays() async {
        let session = await makeSession(.gate)
        session.setIris(closed: true)
        XCTAssertEqual(link.sentMessages, [.iris(closed: true)])
        XCTAssertTrue(session.isIrisClosed)
        voice.capture(Data([1]))
        link.emit(.audio(Data([2])))
        XCTAssertEqual(link.sentAudio, [])
        XCTAssertEqual(voice.received, [])

        session.setIris(closed: false)
        voice.capture(Data([3]))
        link.emit(.audio(Data([4])))
        XCTAssertEqual(link.sentMessages, [.iris(closed: true), .iris(closed: false)])
        XCTAssertEqual(link.sentAudio, [Data([3])])
        XCTAssertEqual(voice.received, [Data([4])])
    }

    func testDHDLearnsIrisFromGate() async {
        let session = await makeSession(.dhd)
        link.emit(.control(.iris(closed: true)))
        XCTAssertTrue(session.isIrisClosed)
        link.emit(.audio(Data([2])))
        XCTAssertEqual(voice.received, [])
        link.emit(.control(.iris(closed: false)))
        XCTAssertFalse(session.isIrisClosed)
    }

    func testMuteForwardsToVoice() async {
        let session = await makeSession(.dhd)
        session.isMuted = true
        XCTAssertTrue(voice.isMuted)
        session.isMuted = false
        XCTAssertFalse(voice.isMuted)
    }

    func testShutDownSendsShutdownAndEnds() async {
        let session = await makeSession(.dhd)
        session.shutDown()
        XCTAssertEqual(link.sentMessages.last, .shutdown)
        XCTAssertEqual(ends, [.shutdown])
        XCTAssertFalse(session.isOpen)
        XCTAssertTrue(voice.isStopped)
        XCTAssertTrue(link.isClosed)
    }

    func testGateEndsOnShutdownMessage() async {
        let session = await makeSession(.gate)
        link.emit(.control(.shutdown))
        XCTAssertEqual(ends, [.shutdown])
        XCTAssertFalse(session.isOpen)
        XCTAssertTrue(link.isClosed)
    }

    func testEndsOnlyOnce() async {
        let session = await makeSession(.gate)
        link.emit(.disconnected)
        session.collapse()
        session.shutDown()
        XCTAssertEqual(ends, [.disconnected])
        XCTAssertEqual(link.sentMessages, [], "Nothing is sent after the wormhole ended")
    }

    func testCollapseEndsWithoutSending() async {
        let session = await makeSession(.dhd)
        session.collapse()
        XCTAssertEqual(ends, [.disconnected])
        XCTAssertEqual(link.sentMessages, [])
        XCTAssertTrue(link.isClosed)
        XCTAssertTrue(voice.isStopped)
    }

    func testMicDeniedIsListenOnly() async {
        voice.startResult = .listenOnly
        let session = await makeSession(.dhd)
        XCTAssertFalse(session.canBeHeard)
        link.emit(.audio(Data([9])))
        XCTAssertEqual(voice.received, [Data([9])])
    }

    func testGateNameIsKept() async {
        let session = await makeSession(.dhd, gateName: "Abydos")
        XCTAssertEqual(session.gateName, "Abydos")
    }
}
