import XCTest
import LeapCore
@testable import LeapGestures

/// Build a single-hand frame for tests.
private func frame(
    id: Int64 = 0,
    time: TimeInterval = 0,
    chirality: Chirality = .right,
    velocity: Vector3 = .zero,
    grab: Float = 0,
    pinch: Float = 0,
    extendedFingers: Int = 0
) -> TrackingFrame {
    let hand = Hand(
        id: 1, chirality: chirality,
        palmPosition: Vector3(0, 150, 0), palmNormal: Vector3(0, -1, 0),
        palmVelocity: velocity, direction: Vector3(0, 0, -1),
        grabStrength: grab, pinchStrength: pinch, confidence: 1,
        fingers: [FingerType.index, .middle, .ring, .pinky].enumerated().map {
            Finger(type: $1, tipPosition: .zero, direction: .zero, isExtended: $0 < extendedFingers)
        }
    )
    return TrackingFrame(id: id, timestamp: Int64(time * 1_000_000), hands: [hand])
}

final class GestureTests: XCTestCase {
    func testRightwardMotionIsSwipeRight() async {
        let engine = GestureEngine(recognizers: [SwipeRecognizer()])
        let events = await engine.process(frame(velocity: Vector3(800, 0, 0)))
        XCTAssertEqual(events.map(\.kind), [.swipe(.right)])
    }

    func testSlowMotionIsNotASwipe() async {
        let engine = GestureEngine(recognizers: [SwipeRecognizer()])
        let events = await engine.process(frame(velocity: Vector3(100, 0, 0)))
        XCTAssertTrue(events.isEmpty)
    }

    func testSwipeCapturesFingerPoseFromRest() async {
        let engine = GestureEngine(recognizers: [SwipeRecognizer()])
        _ = await engine.process(frame(time: 0, velocity: .zero, extendedFingers: 2))    // rest pose
        let fired = await engine.process(frame(time: 0.1, velocity: Vector3(800, 0, 0), extendedFingers: 2))
        XCTAssertEqual(fired.map(\.kind), [.swipe(.right)])
        XCTAssertEqual(fired.first?.fingerCount, 2)
    }

    func testPinchBeginsThenEndsWithHysteresis() async {
        let engine = GestureEngine(recognizers: [PinchRecognizer()])
        let began = await engine.process(frame(time: 0, pinch: 0.9))
        let stillHeld = await engine.process(frame(time: 0.1, pinch: 0.7)) // between exit & enter
        let ended = await engine.process(frame(time: 0.2, pinch: 0.2))
        XCTAssertEqual(began.map(\.kind), [.pinch(.began)])
        XCTAssertTrue(stillHeld.isEmpty)
        XCTAssertEqual(ended.map(\.kind), [.pinch(.ended)])
    }

    func testSwipeNeedsRearmBeforeRefiring() async {
        // Without slowing down, a sustained fast motion fires only once...
        let engine = GestureEngine(recognizers: [SwipeRecognizer()])
        let first = await engine.process(frame(time: 0.0, velocity: Vector3(800, 0, 0)))
        let stillMoving = await engine.process(frame(time: 0.5, velocity: Vector3(800, 0, 0)))
        XCTAssertEqual(first.count, 1)
        XCTAssertTrue(stillMoving.isEmpty, "no refire until the hand slows (no ping-pong)")

        // ...until the hand slows below rearm speed, then a new flick fires.
        _ = await engine.process(frame(time: 0.7, velocity: Vector3(50, 0, 0)))
        let again = await engine.process(frame(time: 0.9, velocity: Vector3(800, 0, 0)))
        XCTAssertEqual(again.map(\.kind), [.swipe(.right)])
    }

    func testFistDoesNotFirePinch() async {
        // A closed fist reads high grab AND ~half pinch; it must not fire pinch.
        let engine = GestureEngine(recognizers: [PinchRecognizer()])
        let events = await engine.process(frame(grab: 1.0, pinch: 0.9))
        XCTAssertTrue(events.isEmpty)
    }

    func testStreamingFromMockSource() async {
        let source = MockTrackingSource()
        let engine = GestureEngine(recognizers: [SwipeRecognizer()])
        let stream = await engine.events(from: source)
        try? await source.start()
        source.emit(frame(velocity: Vector3(800, 0, 0)))

        var iterator = stream.makeAsyncIterator()
        let event = await iterator.next()
        XCTAssertEqual(event?.kind, .swipe(.right))
    }
}
