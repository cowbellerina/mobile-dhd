import XCTest
@testable import DHD

@MainActor
final class GateViewModelTests: XCTestCase {
    private let address = ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"]
    private let other = ["orion", "hydra", "gemini", "aries", "norma", "cra", "mic"]
    private var directory: TemporaryDirectory!
    private var store: GateSettingsStore!
    private var host: FakeGateHost!
    private var feedback: GateFeedbackSpy!
    private var voice: FakeVoice!
    private var sleeper: ManualSleeper!
    private var micAllowed = true

    override func setUp() async throws {
        directory = TemporaryDirectory()
        store = GateSettingsStore(fileURL: directory.url.appending(path: "gate.json"))
        host = FakeGateHost()
        feedback = GateFeedbackSpy()
        voice = FakeVoice()
        sleeper = ManualSleeper()
        micAllowed = true
    }

    override func tearDown() async throws {
        directory.remove()
    }

    private func makeModel() -> GateViewModel {
        let voice = voice!, sleeper = sleeper!
        return GateViewModel(store: store, host: host, feedback: feedback,
                             makeVoice: { voice },
                             checkMicrophone: { [unowned self] in self.micAllowed },
                             sleep: { _ in await sleeper.sleep() })
    }

    /// An appeared gate with `address`.
    private func appearedModel(name: String = "") async throws -> GateViewModel {
        try store.save(GateSettings(address: address, name: name))
        let model = makeModel()
        await model.appear()
        return model
    }

    /// Delivers an incoming wormhole and waits for the chevrons to lock.
    private func connect(_ model: GateViewModel) async -> FakeLink {
        let link = FakeLink()
        host.incoming(.connected(link))
        await model.pendingSequence?.value
        return link
    }

    // MARK: - Address

    func testAppearCreatesAddressOnceAndAdvertises() async {
        let model = makeModel()
        await model.appear()
        let saved = store.load()
        XCTAssertEqual(saved?.address, model.settings.address)
        XCTAssertEqual(model.settings.address.count, 7)
        XCTAssertEqual(host.starts.last?.address, model.settings.address)
        XCTAssertEqual(host.starts.last?.status, .available)

        let again = makeModel()
        await again.appear()
        XCTAssertEqual(again.settings.address, model.settings.address)
    }

    func testSetAddressValidates() async throws {
        let model = try await appearedModel()
        XCTAssertThrowsError(try model.setAddress(Array(other.prefix(6)))) {
            XCTAssertEqual($0 as? GateViewModel.AddressError, .invalid)
        }
        XCTAssertThrowsError(try model.setAddress(Array(other.prefix(6)) + ["orion"])) {
            XCTAssertEqual($0 as? GateViewModel.AddressError, .invalid)
        }
        XCTAssertThrowsError(try model.setAddress(Array(other.prefix(6)) + ["pluto"])) {
            XCTAssertEqual($0 as? GateViewModel.AddressError, .invalid)
        }
        XCTAssertEqual(model.settings.address, address)

        try model.setAddress(other)
        XCTAssertEqual(model.settings.address, other)
        XCTAssertEqual(store.load()?.address, other)
        XCTAssertEqual(host.starts.last?.address, other)
    }

    func testSetAddressRejectedWhileBusy() async throws {
        let model = try await appearedModel()
        sleeper.suspendAt = 2
        host.incoming(.connected(FakeLink()))
        await sleeper.waitUntilSuspended()
        XCTAssertEqual(model.phase, .incoming)
        XCTAssertThrowsError(try model.setAddress(other)) {
            XCTAssertEqual($0 as? GateViewModel.AddressError, .busy)
        }
        sleeper.release()
        await model.pendingSequence?.value
        XCTAssertEqual(model.phase, .open)
        XCTAssertThrowsError(try model.setAddress(other)) {
            XCTAssertEqual($0 as? GateViewModel.AddressError, .busy)
        }
        XCTAssertEqual(model.settings.address, address)
        XCTAssertEqual(store.load()?.address, address)
    }

    func testSetNameTrimsAndSaves() async throws {
        let model = try await appearedModel()
        model.setName("  Abydos ")
        XCTAssertEqual(model.settings.name, "Abydos")
        XCTAssertEqual(store.load()?.name, "Abydos")
    }

    // MARK: - Incoming

    func testIncomingLocksSevenChevronsThenOpens() async throws {
        let model = try await appearedModel()
        let link = await connect(model)
        XCTAssertEqual(feedback.events, Array(repeating: .chevron, count: 7) + [.wormhole])
        XCTAssertEqual(model.lockedChevrons, 7)
        XCTAssertEqual(link.sentMessages, [.hello(gateName: nil)])
        XCTAssertEqual(model.phase, .open)
        XCTAssertEqual(model.session?.isOpen, true)
        XCTAssertEqual(host.starts.last?.status, .busy)
        XCTAssertEqual(model.status, .busy)
        XCTAssertEqual(model.kawooshes, 1)
        XCTAssertTrue(voice.isStarted)
    }

    /// The voice starts once the kawoosh is over (`Kawoosh.effectDuration`).
    func testVoiceStartsAfterTheKawoosh() async throws {
        let model = try await appearedModel()
        sleeper.suspendAt = 15 // 7 spins and 7 locks, then the kawoosh
        host.incoming(.connected(FakeLink()))
        await sleeper.waitUntilSuspended()
        XCTAssertEqual(model.phase, .open)
        XCTAssertEqual(model.kawooshes, 1)
        XCTAssertEqual(feedback.events.last, .wormhole)
        XCTAssertEqual(model.session?.isOpen, true)
        XCTAssertFalse(voice.isStarted)
        sleeper.release()
        await model.pendingSequence?.value
        XCTAssertTrue(voice.isStarted)
    }

    func testWormholeEndingDuringTheKawooshNeverStartsTheVoice() async throws {
        let model = try await appearedModel()
        sleeper.suspendAt = 15
        let link = FakeLink()
        host.incoming(.connected(link))
        await sleeper.waitUntilSuspended()
        let sequence = model.pendingSequence
        link.emit(.disconnected)
        XCTAssertNil(model.session)
        sleeper.release()
        await sequence?.value
        XCTAssertFalse(voice.isStarted)
    }

    func testHelloCarriesName() async throws {
        let model = try await appearedModel(name: "Abydos")
        let link = await connect(model)
        XCTAssertEqual(link.sentMessages, [.hello(gateName: "Abydos")])
    }

    func testIrisClosedBlocksIncoming() async throws {
        let model = try await appearedModel()
        model.toggleIris()
        XCTAssertEqual(host.starts.last?.status, .irisClosed)
        XCTAssertEqual(feedback.events, [.irisClosed])

        host.incoming(.blocked)
        await model.pendingSequence?.value
        XCTAssertEqual(feedback.events, [.irisClosed] + Array(repeating: .chevron, count: 7) + [.blocked])
        XCTAssertEqual(model.phase, .idle)
        XCTAssertEqual(model.lockedChevrons, 0)
        XCTAssertEqual(host.starts.last?.status, .irisClosed)
    }

    func testIrisDuringWormholePausesAudio() async throws {
        let model = try await appearedModel()
        let link = await connect(model)
        model.toggleIris()
        XCTAssertEqual(model.session?.isIrisClosed, true)
        XCTAssertEqual(link.sentMessages.last, .iris(closed: true))
        model.toggleIris()
        XCTAssertEqual(link.sentMessages.last, .iris(closed: false))
        XCTAssertEqual(feedback.events.suffix(2), [.irisClosed, .irisOpened])
    }

    func testIrisClosedBeforeWormholeStillAppliesAfterOpening() async throws {
        let model = try await appearedModel()
        model.toggleIris()
        // A DHD that connects anyway (the gate host would normally block it) finds the iris closed.
        let link = await connect(model)
        XCTAssertEqual(model.session?.isIrisClosed, true)
        XCTAssertEqual(link.sentMessages, [.hello(gateName: nil), .iris(closed: true)])
    }

    func testShutdownMessageReturnsToIdleAndReadvertises() async throws {
        let model = try await appearedModel()
        let link = await connect(model)
        link.emit(.control(.shutdown))
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.session)
        XCTAssertEqual(model.lockedChevrons, 0)
        XCTAssertEqual(feedback.events.last, .shutdown)
        XCTAssertEqual(model.shutdowns, 1)
        XCTAssertEqual(host.starts.last?.status, .available)
        XCTAssertTrue(voice.isStopped)
    }

    func testSecondIncomingWhileBusyIsClosed() async throws {
        let model = try await appearedModel()
        _ = await connect(model)
        let second = FakeLink()
        host.incoming(.connected(second))
        XCTAssertTrue(second.isClosed)
        XCTAssertEqual(model.kawooshes, 1)
    }

    func testDisappearCollapsesAndStops() async throws {
        let model = try await appearedModel()
        let link = await connect(model)
        let startsBefore = host.starts.count
        model.disappear()
        XCTAssertTrue(link.isClosed)
        XCTAssertTrue(host.stopped)
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.session)
        XCTAssertEqual(host.starts.count, startsBefore, "A gate that left doesn't advertise again")
    }

    func testDisconnectDuringLockingAborts() async throws {
        let model = try await appearedModel()
        sleeper.suspendAt = 7 // the spin before the fourth chevron (two sleeps per chevron: spin, lock)
        let link = FakeLink()
        host.incoming(.connected(link))
        await sleeper.waitUntilSuspended()
        XCTAssertEqual(model.lockedChevrons, 3)
        link.emit(.disconnected)
        sleeper.release()
        await model.pendingSequence?.value
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.session)
        XCTAssertEqual(model.lockedChevrons, 0)
        XCTAssertTrue(link.isClosed)
        XCTAssertFalse(voice.isStarted)
        XCTAssertEqual(host.starts.last?.status, .available)
    }

    func testBlockedDialAfterReappearLocksAndReturnsToIdle() async throws {
        let model = try await appearedModel()
        model.disappear()
        await model.appear()
        model.toggleIris()
        host.incoming(.blocked)
        await model.pendingSequence?.value
        XCTAssertEqual(feedback.events.suffix(8), Array(repeating: .chevron, count: 7) + [.blocked])
        XCTAssertEqual(model.phase, .idle)
        XCTAssertEqual(host.starts.last?.status, .irisClosed)
    }

    func testLocalNetworkDeniedShowsUp() async throws {
        let model = try await appearedModel()
        XCTAssertFalse(model.localNetworkDenied)
        host.reportLocalNetwork(denied: true)
        XCTAssertTrue(model.localNetworkDenied)
        host.reportLocalNetwork(denied: false)
        XCTAssertFalse(model.localNetworkDenied)
    }

    func testBlankNameClearsIt() async throws {
        let model = try await appearedModel()
        model.setName("Abydos")
        model.setName("   ")
        XCTAssertEqual(model.settings.name, "")
        XCTAssertEqual(store.load()?.name, "")
    }

    // MARK: - Spin and lock

    /// Records each sleep with the model's state at that moment.
    @MainActor
    private final class Recorder {
        struct Entry { let duration: Duration; let ringAngle: Double; let isEngaging: Bool; let locked: Int }
        weak var model: GateViewModel?
        private(set) var entries: [Entry] = []

        func record(_ duration: Duration) {
            guard let model else { return }
            entries.append(Entry(duration: duration, ringAngle: model.ringAngle, isEngaging: model.isEngaging,
                                 locked: model.lockedChevrons))
        }
    }

    private func recordingModel(address: [String]? = nil) async throws -> (GateViewModel, Recorder) {
        try store.save(GateSettings(address: address ?? self.address, name: ""))
        let recorder = Recorder()
        let voice = voice!
        let model = GateViewModel(store: store, host: host, feedback: feedback, makeVoice: { voice },
                                  checkMicrophone: { true }, sleep: { await recorder.record($0) })
        recorder.model = model
        await model.appear()
        return (model, recorder)
    }

    private func normalized(_ angle: Double) -> Double {
        let value = angle.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    func testRingSpinsToEachGlyphBeforeItsChevronLocks() async throws {
        let (model, recorder) = try await recordingModel()
        _ = await connect(model)
        let entries = recorder.entries
        XCTAssertEqual(entries.count, 15)
        XCTAssertEqual(entries.last?.duration, .seconds(Kawoosh.effectDuration), "the kawoosh, before the voice starts")
        for (i, slug) in address.enumerated() {
            let spin = entries[2 * i], lock = entries[2 * i + 1]
            XCTAssertEqual(spin.duration, WormholeConfig.chevronSpin, "glyph \(i)")
            XCTAssertEqual(lock.duration, WormholeConfig.chevronLockInterval, "glyph \(i)")
            let cell = try XCTUnwrap(GateArtwork.cellAngle(of: slug))
            XCTAssertEqual(normalized(spin.ringAngle), normalized(-cell), accuracy: 0.001, "\(slug) under the top")
            XCTAssertFalse(spin.isEngaging, "glyph \(i)")
            XCTAssertTrue(lock.isEngaging, "glyph \(i)")
            XCTAssertEqual(spin.locked, i)
        }
        XCTAssertEqual(model.lockedChevrons, 7)
        XCTAssertFalse(model.isEngaging)
    }

    /// A DHD dialing a closed iris waits `chevronLocking` before it reports the iris, so it must match the gate.
    func testChevronLockingIsHowLongTheGateTakesToLockTheChevrons() async throws {
        let (model, recorder) = try await recordingModel()
        _ = await connect(model)
        let locking = recorder.entries.prefix(14).reduce(Duration.zero) { $0 + $1.duration }
        XCTAssertEqual(WormholeConfig.chevronLocking(glyphs: address.count), locking)
        XCTAssertEqual(WormholeConfig.chevronLocking(glyphs: 9), locking, "the gate locks seven chevrons at most")
    }

    func testSpinsAlternateDirection() async throws {
        let (model, recorder) = try await recordingModel()
        _ = await connect(model)
        var previous = 0.0
        let dialling = recorder.entries.prefix(14) // then the kawoosh
        for (i, spin) in dialling.enumerated().filter({ $0.offset % 2 == 0 }).map(\.element).enumerated() {
            let delta = spin.ringAngle - previous
            if i % 2 == 0 { XCTAssertGreaterThanOrEqual(delta, 30, "spin \(i) clockwise") }
            else { XCTAssertLessThanOrEqual(delta, -30, "spin \(i) anticlockwise") }
            previous = spin.ringAngle
        }
    }

    func testUnknownGlyphStillLocks() async throws {
        var address = self.address
        address[1] = "nope"
        let (model, recorder) = try await recordingModel(address: address)
        _ = await connect(model)
        XCTAssertEqual(model.lockedChevrons, 7)
        XCTAssertEqual(recorder.entries.count, 14, "no spin for the unknown glyph (and then the kawoosh)")
    }

    func testDroppedDialStopsEngaging() async throws {
        let model = try await appearedModel()
        sleeper.suspendAt = 4 // the second chevron's lock: the top chevron is engaging
        host.incoming(.connected(FakeLink()))
        await sleeper.waitUntilSuspended()
        XCTAssertTrue(model.isEngaging)
        let sequence = model.pendingSequence
        model.disappear()
        XCTAssertFalse(model.isEngaging)
        sleeper.release()
        await sequence?.value
        XCTAssertFalse(model.isEngaging)
        XCTAssertEqual(model.lockedChevrons, 0)
    }

    /// A dial turned away by the iris still locks its chevrons (about 8 s); meanwhile other DHDs must keep seeing the
    /// iris, not "busy".
    func testBlockedDialStillAdvertisesIrisClosed() async throws {
        let model = try await appearedModel()
        model.toggleIris()
        sleeper.suspendAt = 1
        host.incoming(.blocked)
        await sleeper.waitUntilSuspended()
        XCTAssertEqual(model.phase, .blocked)
        XCTAssertEqual(model.status, .irisClosed)
        XCTAssertEqual(host.starts.last?.status, .irisClosed)
        sleeper.release()
        await model.pendingSequence?.value
    }

    func testHelloTimeoutCoversSevenChevrons() {
        let cycle = WormholeConfig.chevronSpin + WormholeConfig.chevronLockInterval
        XCTAssertGreaterThan(WormholeConfig.helloTimeout, cycle * DialingConfig.maxSequenceLength + .seconds(2))
    }

    // MARK: - Address editing

    func testEditingAddressStopsAdvertising() async throws {
        let model = try await appearedModel()
        _ = model.beginAddressEdit()
        XCTAssertTrue(model.isEditingAddress)
        XCTAssertTrue(host.stopped)
    }

    func testSavedAddressAdvertisesAfterEdit() async throws {
        let model = try await appearedModel()
        let picker = model.beginAddressEdit()
        other.forEach(picker.glyphTapped)
        XCTAssertTrue(picker.save())
        XCTAssertTrue(host.stopped, "Still editing until the picker closes")
        model.endAddressEdit()
        XCTAssertFalse(model.isEditingAddress)
        XCTAssertEqual(host.starts.last?.address, other)
        XCTAssertFalse(host.stopped)
        XCTAssertEqual(store.load()?.address, other)
    }

    func testCancelledEditAdvertisesOldAddress() async throws {
        let model = try await appearedModel()
        _ = model.beginAddressEdit()
        model.endAddressEdit()
        XCTAssertEqual(host.starts.last?.address, address)
        XCTAssertFalse(host.stopped)
    }

    func testDialArrivingWhileEditingIsTurnedAway() async throws {
        let model = try await appearedModel()
        _ = model.beginAddressEdit()
        // An invitation already on its way when advertising stopped.
        let link = FakeLink()
        host.incoming(.connected(link))
        host.incoming(.blocked)
        XCTAssertTrue(link.isClosed)
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.pendingSequence)
    }

    func testDialArrivingAfterDisappearIsTurnedAway() async throws {
        let model = try await appearedModel()
        model.disappear()
        let link = FakeLink()
        host.incoming(.connected(link))
        XCTAssertTrue(link.isClosed)
        XCTAssertEqual(model.phase, .idle)
    }

    func testReappearWhileEditingDoesNotAdvertise() async throws {
        let model = try await appearedModel()
        _ = model.beginAddressEdit()
        model.disappear()
        let starts = host.starts.count
        // The app came back from the background with the picker still open.
        await model.appear()
        XCTAssertEqual(host.starts.count, starts)
        model.endAddressEdit()
        XCTAssertEqual(host.starts.count, starts + 1)
    }

    func testMicDeniedRecorded() async {
        micAllowed = false
        let model = makeModel()
        await model.appear()
        XCTAssertFalse(model.microphoneAllowed)
    }

    func testMicCheckedAgainWhenWormholeOpens() async throws {
        let model = try await appearedModel()
        XCTAssertTrue(model.microphoneAllowed)
        // Denied in the prompt the voice channel shows when the wormhole starts.
        micAllowed = false
        _ = await connect(model)
        XCTAssertFalse(model.microphoneAllowed)
    }

    func testMicCheckedAgainOnReappear() async {
        micAllowed = false
        let model = makeModel()
        await model.appear()
        // Turned on in Settings, then back in the app.
        micAllowed = true
        await model.appear()
        XCTAssertTrue(model.microphoneAllowed)
    }

    func testIrisKeptAcrossLaunches() async throws {
        let model = try await appearedModel(name: "Abydos")
        model.toggleIris()
        model.disappear()

        let relaunched = makeModel()
        await relaunched.appear()
        XCTAssertTrue(relaunched.isIrisClosed)
        XCTAssertEqual(relaunched.status, .irisClosed)
        XCTAssertEqual(relaunched.settings.name, "Abydos")
        XCTAssertEqual(relaunched.settings.address, address)
    }
}
