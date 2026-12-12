import XCTest
@testable import DHD

@MainActor
private final class Feedback: DHDFeedback {
    enum Event: Equatable { case glyph, wormhole, failed, shutdown }
    private(set) var events: [Event] = []

    func glyphEncoded() { events.append(.glyph) }
    func wormholeEstablished() { events.append(.wormhole) }
    func dialFailed() { events.append(.failed) }
    func wormholeShutdown() { events.append(.shutdown) }
}

private actor Phone {
    private(set) var dialed: [String] = []
    func record(_ number: String) { dialed.append(number) }
}

@MainActor
final class DHDGateDialingTests: XCTestCase {
    private let address = Array(Glyph.all.prefix(7).map(\.slug))
    private var directory: TemporaryDirectory!
    private var storage: CartoucheStorage!
    private var localStorage: LocalCartoucheStorage!
    private var dialer: FakeGateDialer!
    private var voice: FakeVoice!
    private var feedback: Feedback!
    private var phone: Phone!
    private var link: FakeLink!

    override func setUp() async throws {
        directory = TemporaryDirectory()
        storage = CartoucheStorage(fileURL: directory.url.appending(path: "cartouche.json"))
        localStorage = LocalCartoucheStorage(fileURL: directory.url.appending(path: "local-cartouche.json"))
        dialer = FakeGateDialer()
        voice = FakeVoice()
        feedback = Feedback()
        phone = Phone()
        link = FakeLink()
    }

    override func tearDown() async throws {
        directory.remove()
    }

    private func makeModel(sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in }) -> DHDViewModel {
        let storage = storage!, phone = phone!, voice = voice!
        return DHDViewModel(
            dialingService: DialingService(loadCartouche: { storage.loadOrEmpty() },
                                           openPhone: { await phone.record($0) }),
            storage: storage,
            feedback: feedback,
            pickContact: { nil },
            sleep: sleep,
            gateDialer: dialer,
            localStorage: localStorage,
            makeVoice: { voice }
        )
    }

    /// A model with `address` dialed and a wormhole open to a gate named `gateName`.
    private func openModel(gateName: String? = "Abydos") async -> DHDViewModel {
        dialer.result = .connected(link, gateName: gateName)
        let model = makeModel()
        address.forEach(model.glyphTapped)
        await model.domeTapped()
        return model
    }

    func testNearbyGateOpensWormholeInsteadOfPhone() async throws {
        try storage.save([CartoucheEntry(id: "1", name: "Hammond", phoneNumber: "555-0100", dialingSequence: address)])
        let model = await openModel()
        let dialed = await phone.dialed
        XCTAssertEqual(dialed, [])
        XCTAssertEqual(dialer.dialed, [address])
        XCTAssertEqual(model.wormhole?.isOpen, true)
        XCTAssertEqual(model.wormhole?.gateName, "Abydos")
        XCTAssertEqual(model.wormholes, 1)
        XCTAssertEqual(feedback.events.last, .wormhole)
        XCTAssertTrue(model.isEngaged)
        XCTAssertEqual(model.sequence, address)
        XCTAssertTrue(voice.isStarted)
        XCTAssertNil(model.alert)
    }

    /// The kawoosh plays as soon as the wormhole opens; the voice waits until it's over, so starting it can't stall
    /// the effect and the microphone doesn't pick it up.
    func testVoiceStartsOnceTheKawooshIsOver() async {
        let sleeper = ManualSleeper()
        sleeper.suspendAt = 1
        dialer.result = .connected(link, gateName: "Abydos")
        let model = makeModel(sleep: { _ in await sleeper.sleep() })
        address.forEach(model.glyphTapped)
        let dial = Task { await model.domeTapped() }
        await sleeper.waitUntilSuspended()
        XCTAssertEqual(model.wormhole?.isOpen, true)
        XCTAssertEqual(model.wormholes, 1)
        XCTAssertEqual(feedback.events.last, .wormhole)
        XCTAssertFalse(voice.isStarted)
        sleeper.release()
        await dial.value
        XCTAssertTrue(voice.isStarted)
    }

    func testWormholeEndingDuringTheKawooshNeverStartsTheVoice() async {
        let sleeper = ManualSleeper()
        sleeper.suspendAt = 1
        dialer.result = .connected(link, gateName: "Abydos")
        let model = makeModel(sleep: { _ in await sleeper.sleep() })
        address.forEach(model.glyphTapped)
        let dial = Task { await model.domeTapped() }
        await sleeper.waitUntilSuspended()
        link.emit(.disconnected)
        XCTAssertNil(model.wormhole)
        sleeper.release()
        await dial.value
        XCTAssertFalse(voice.isStarted)
    }

    func testGateNotFoundFallsBackToPhone() async throws {
        try storage.save([CartoucheEntry(id: "1", name: "Hammond", phoneNumber: "555-0100", dialingSequence: address)])
        let model = makeModel()
        address.forEach(model.glyphTapped)
        await model.domeTapped()
        let dialed = await phone.dialed
        XCTAssertEqual(dialed, ["555-0100"])
        XCTAssertNil(model.wormhole)
        XCTAssertFalse(model.gatesUnreachable)
    }

    func testBusyGateFails() async {
        dialer.result = .busy
        let model = makeModel()
        address.forEach(model.glyphTapped)
        await model.domeTapped()
        XCTAssertEqual(model.alert, .gateBusy)
        XCTAssertEqual(model.failedDials, 1)
        XCTAssertEqual(feedback.events.last, .failed)
        XCTAssertFalse(model.isEngaged)
        XCTAssertEqual(model.sequence, address)
        let dialed = await phone.dialed
        XCTAssertEqual(dialed, [])
    }

    func testIrisClosedFails() async {
        dialer.result = .irisClosed
        let model = makeModel()
        address.forEach(model.glyphTapped)
        await model.domeTapped()
        XCTAssertEqual(model.alert, .irisClosed)
        XCTAssertEqual(model.failedDials, 1)
        XCTAssertFalse(model.isEngaged)
    }

    func testUnavailableFallsBackAndFlagsHint() async {
        dialer.result = .unavailable
        let model = makeModel()
        address.forEach(model.glyphTapped)
        await model.domeTapped()
        XCTAssertEqual(model.alert, .unknownAddress)
        XCTAssertTrue(model.gatesUnreachable)
    }

    func testEndWormholeShutsDownLikeTheDome() async {
        let model = await openModel()
        model.endWormhole()
        XCTAssertEqual(link.sentMessages.last, .shutdown)
        XCTAssertEqual(model.shutdowns, 1)
        XCTAssertNil(model.wormhole)
        XCTAssertEqual(model.alert, .saveGate(suggestedName: "Abydos"))
    }

    func testDialingWhileSearchingForGate() async {
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        XCTAssertFalse(model.isDialingGate)
        let dial = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        XCTAssertTrue(model.isDialingGate)
        dialer.release(.notFound)
        await dial.value
        XCTAssertFalse(model.isDialingGate)
    }

    func testAbortDuringSearchStopsDialing() async {
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        let dial = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        model.reset()
        XCTAssertFalse(model.isDialingGate, "Dialing ends as soon as the dial is dropped, not when the search winds down")
        dialer.release(.notFound)
        await dial.value
        XCTAssertFalse(model.isDialingGate)
    }

    func testDomeTapWhileOpenShutsDown() async {
        let model = await openModel()
        await model.domeTapped()
        XCTAssertEqual(link.sentMessages.last, .shutdown)
        XCTAssertEqual(feedback.events.last, .shutdown)
        XCTAssertEqual(model.shutdowns, 1)
        XCTAssertEqual(model.alert, .saveGate(suggestedName: "Abydos"))
        XCTAssertEqual(model.pendingSaveAddress, address)
        XCTAssertEqual(model.sequence, [])
        XCTAssertNil(model.wormhole)
        XCTAssertFalse(model.isEngaged)
        XCTAssertTrue(voice.isStopped)
        XCTAssertEqual(dialer.dialed.count, 1, "Shutting down doesn't dial again")
    }

    func testNoSavePromptForKnownLocalGate() async throws {
        try localStorage.save([LocalCartoucheEntry(id: "1", name: "Abydos", dialingSequence: address)])
        let model = await openModel()
        await model.domeTapped()
        XCTAssertNil(model.alert)
        XCTAssertNil(model.pendingSaveAddress)
    }

    func testSaveGateAddsToLocalCartouche() async throws {
        let model = await openModel(gateName: nil)
        await model.domeTapped()
        XCTAssertEqual(model.alert, .saveGate(suggestedName: ""))
        model.saveGate(name: " Abydos ")
        let saved = try localStorage.load()
        XCTAssertEqual(saved.map(\.name), ["Abydos"])
        XCTAssertEqual(saved.first?.dialingSequence, address)
        XCTAssertEqual(model.alert, .saved(name: "Abydos"))
        XCTAssertNil(model.pendingSaveAddress)
    }

    func testDiscardGateSave() async throws {
        let model = await openModel()
        await model.domeTapped()
        model.discardGateSave()
        XCTAssertNil(model.alert)
        XCTAssertNil(model.pendingSaveAddress)
        XCTAssertEqual(try localStorage.load(), [])
    }

    func testGlyphsAndAbortIgnoredWhileOpen() async {
        let model = await openModel()
        model.glyphTapped(Glyph.all[10].slug)
        model.reset()
        XCTAssertEqual(model.sequence, address)
        XCTAssertEqual(model.wormhole?.isOpen, true)
    }

    func testMuteForwardsToWormhole() async {
        let model = await openModel()
        model.isMuted = true
        XCTAssertTrue(voice.isMuted)
    }

    func testGateDisconnectEndsWormhole() async {
        let model = await openModel()
        link.emit(.disconnected)
        XCTAssertNil(model.wormhole)
        XCTAssertEqual(feedback.events.last, .shutdown)
        XCTAssertEqual(model.alert, .saveGate(suggestedName: "Abydos"))
        XCTAssertFalse(model.isEngaged)
    }

    func testCollapseWormholeSendsShutdown() async {
        let model = await openModel()
        model.collapseWormhole()
        XCTAssertEqual(link.sentMessages.last, .shutdown)
        XCTAssertNil(model.wormhole)
        XCTAssertTrue(link.isClosed)
    }

    func testCollapseWithoutGateKeepsPhoneFlow() async {
        let model = makeModel()
        address.forEach(model.glyphTapped)
        await model.domeTapped()
        XCTAssertEqual(model.alert, .unknownAddress)
        model.collapseWormhole()
        XCTAssertEqual(model.sequence, address, "Leaving the tab keeps an unknown address dialed, as before")
        XCTAssertEqual(model.alert, .unknownAddress)
    }

    func testDomeTapIgnoredWhileSearching() async {
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        let first = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        await model.domeTapped()
        XCTAssertEqual(dialer.dialed.count, 1)
        dialer.release(.notFound)
        await first.value
        XCTAssertEqual(model.alert, .unknownAddress)
    }

    func testRetapAfterLeavingWaitsForTheStaleDial() async {
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        let stale = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        model.collapseWormhole()
        XCTAssertTrue(dialer.wasCancelled, "Leaving the tab cancels the search")

        await model.domeTapped()
        XCTAssertEqual(dialer.dialed.count, 1, "No second dial while the stale one is still running")

        dialer.release(.connected(link, gateName: nil))
        await stale.value
        XCTAssertTrue(link.isClosed)
        XCTAssertNil(model.wormhole)

        dialer.suspends = false
        dialer.result = .notFound
        await model.domeTapped()
        XCTAssertEqual(dialer.dialed.count, 2, "Once it has finished, the dome dials again")
    }

    func testAbortDuringSearchDropsTheDial() async throws {
        try storage.save([CartoucheEntry(id: "1", name: "Hammond", phoneNumber: "555-0100", dialingSequence: address)])
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        let dial = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        model.reset()
        XCTAssertTrue(dialer.wasCancelled)
        model.glyphTapped("orion")
        dialer.release(.notFound)
        await dial.value
        let dialed = await phone.dialed
        XCTAssertEqual(dialed, [], "An aborted dial calls nobody")
        XCTAssertNil(model.alert)
        XCTAssertEqual(model.sequence, ["orion"], "Glyphs dialed after the abort stay")
    }

    func testAbortDuringSearchDropsLateConnection() async {
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        let dial = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        model.reset()
        dialer.release(.connected(link, gateName: nil))
        await dial.value
        XCTAssertTrue(link.isClosed)
        XCTAssertNil(model.wormhole)
    }

    func testLeavingDuringSearchDropsLateConnection() async {
        dialer.suspends = true
        let model = makeModel()
        address.forEach(model.glyphTapped)
        let dial = Task { await model.domeTapped() }
        await dialer.waitUntilSuspended()
        model.collapseWormhole()
        dialer.release(.connected(link, gateName: nil))
        await dial.value
        XCTAssertTrue(link.isClosed)
        XCTAssertNil(model.wormhole)
        XCTAssertFalse(model.isEngaged)
        XCTAssertEqual(model.wormholes, 0)
        XCTAssertFalse(voice.isStarted)
    }
}
