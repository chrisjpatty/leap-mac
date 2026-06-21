import XCTest
import LeapCore
import LeapGestures
@testable import LeapBindings

private func ev(_ kind: GestureEvent.Kind, _ hand: Chirality = .right) -> GestureEvent {
    GestureEvent(kind: kind, chirality: hand, position: .zero, time: 0)
}
private func step(_ g: String) -> GesturePattern { GesturePattern(gesture: g) }
private func seq(_ name: String, _ steps: [String], _ action: Action = .shell("true")) -> GestureSequence {
    GestureSequence(name: name, steps: steps.map(step), action: action)
}

final class SequenceTests: XCTestCase {
    func testSingleStepFiresImmediately() {
        let m = SequenceMatcher(sequences: [seq("A", ["swipe-left"])])
        let fired = m.process(ev(.swipe(.left)), now: 0)
        XCTAssertEqual(fired.map(\.name), ["A"])
    }

    func testTwoStepFiresOnlyAfterBothInOrder() {
        let m = SequenceMatcher(sequences: [seq("Chain", ["swipe-left", "pinch"])])
        XCTAssertTrue(m.process(ev(.swipe(.left)), now: 0).isEmpty)        // step 1, not done
        let fired = m.process(ev(.pinch(.began)), now: 0.3)               // step 2 → fire
        XCTAssertEqual(fired.map(\.name), ["Chain"])
    }

    func testWrongOrderDoesNotFire() {
        let m = SequenceMatcher(sequences: [seq("Chain", ["swipe-left", "pinch"])])
        XCTAssertTrue(m.process(ev(.pinch(.began)), now: 0).isEmpty)
        XCTAssertTrue(m.process(ev(.swipe(.right)), now: 0.2).isEmpty)
    }

    func testTimeoutResetsProgress() {
        let m = SequenceMatcher(sequences: [seq("Chain", ["swipe-left", "pinch"])], defaultStepTimeout: 1.0)
        XCTAssertTrue(m.process(ev(.swipe(.left)), now: 0).isEmpty)
        // pinch arrives too late → no fire
        XCTAssertTrue(m.process(ev(.pinch(.began)), now: 2.0).isEmpty)
        // doing it again in time works
        XCTAssertTrue(m.process(ev(.swipe(.left)), now: 3.0).isEmpty)
        XCTAssertEqual(m.process(ev(.pinch(.began)), now: 3.3).map(\.name), ["Chain"])
    }

    func testForeignGestureBreaksChain() {
        let m = SequenceMatcher(sequences: [seq("Chain", ["swipe-left", "pinch"])])
        XCTAssertTrue(m.process(ev(.swipe(.left)), now: 0).isEmpty)
        XCTAssertTrue(m.process(ev(.grab(.began)), now: 0.2).isEmpty)  // breaks it
        XCTAssertTrue(m.process(ev(.pinch(.began)), now: 0.3).isEmpty) // no longer in progress
    }

    func testPrefixConflictLongerChainWins() {
        let m = SequenceMatcher(sequences: [
            seq("Short", ["swipe-left"]),
            seq("Long", ["swipe-left", "pinch"]),
        ], defaultStepTimeout: 1.0)
        // swipe-left completes Short, but Long is in progress → defer (nothing fires yet)
        XCTAssertTrue(m.process(ev(.swipe(.left)), now: 0).isEmpty)
        // pinch completes Long → Long fires, Short is cancelled
        XCTAssertEqual(m.process(ev(.pinch(.began)), now: 0.3).map(\.name), ["Long"])
    }

    func testPrefixConflictShortFiresAfterTimeout() {
        let m = SequenceMatcher(sequences: [
            seq("Short", ["swipe-left"]),
            seq("Long", ["swipe-left", "pinch"]),
        ], defaultStepTimeout: 1.0)
        XCTAssertTrue(m.process(ev(.swipe(.left)), now: 0).isEmpty) // deferred
        XCTAssertTrue(m.flush(now: 0.5).isEmpty)                    // still within window
        XCTAssertEqual(m.flush(now: 1.1).map(\.name), ["Short"])    // window elapsed → Short fires
    }

    func testOnlyOneFiresAndListOrderSetsPrecedence() {
        func upSwipe(_ fingers: Int) -> GestureEvent {
            GestureEvent(kind: .swipe(.up), chirality: .right, position: .zero, time: 0, fingerCount: fingers)
        }
        let specific = GestureSequence(name: "two-finger",
                                       steps: [GesturePattern(gesture: "swipe-up", fingers: 2)], action: .shell("a"))
        let general = GestureSequence(name: "any",
                                      steps: [GesturePattern(gesture: "swipe-up")], action: .shell("b"))

        // specific listed first → it wins on a 2-finger swipe (exactly one fires)
        let fired = SequenceMatcher(sequences: [specific, general]).process(upSwipe(2), now: 0)
        XCTAssertEqual(fired.map(\.name), ["two-finger"])

        // a 3-finger swipe only matches the general rule
        XCTAssertEqual(SequenceMatcher(sequences: [specific, general]).process(upSwipe(3), now: 0).map(\.name), ["any"])

        // general listed first → list order makes it win even for 2 fingers
        XCTAssertEqual(SequenceMatcher(sequences: [general, specific]).process(upSwipe(2), now: 0).map(\.name), ["any"])
    }

    func testConfigRoundTrips() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("leapmac-seq-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try SequenceConfig.sample.save(to: url)
        let loaded = try SequenceConfig.load(from: url)
        XCTAssertEqual(loaded.sequences, SequenceConfig.sample.sequences)
    }
}
