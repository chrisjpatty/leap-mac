import XCTest
import LeapCore
import LeapGestures
@testable import LeapBindings

private func event(_ kind: GestureEvent.Kind, _ hand: Chirality = .right) -> GestureEvent {
    GestureEvent(kind: kind, chirality: hand, position: .zero, time: 0)
}

final class BindingTests: XCTestCase {
    func testGestureNameMatching() {
        let b = GestureBinding(gesture: "swipe-left", action: .keystroke("left"))
        XCTAssertTrue(b.matches(event(.swipe(.left))))
        XCTAssertFalse(b.matches(event(.swipe(.right))))
    }

    func testHandScoping() {
        let b = GestureBinding(gesture: "swipe-up", hand: "right", action: .keystroke("up"))
        XCTAssertTrue(b.matches(event(.swipe(.up), .right)))
        XCTAssertFalse(b.matches(event(.swipe(.up), .left)))
    }

    func testPinchPhaseDefaultsToBegan() {
        let b = GestureBinding(gesture: "pinch", action: .shortcut("X"))
        XCTAssertTrue(b.matches(event(.pinch(.began))))
        XCTAssertFalse(b.matches(event(.pinch(.ended))), "no phase → only 'began' fires")
    }

    func testExplicitEndedPhase() {
        let b = GestureBinding(gesture: "grab", phase: "ended", action: .shell("echo hi"))
        XCTAssertTrue(b.matches(event(.grab(.ended))))
        XCTAssertFalse(b.matches(event(.grab(.began))))
    }

    func testConfigRoundTrips() throws {
        let data = try BindingConfig.sample.jsonData()
        let decoded = try JSONDecoder().decode(BindingConfig.self, from: data)
        XCTAssertEqual(decoded.bindings, BindingConfig.sample.bindings)
    }

    func testBinderRunsMatchingActionInDryRun() {
        let binder = GestureBinder(
            bindings: [GestureBinding(gesture: "swipe-left", action: .keystroke("left", [.command]))],
            runner: ActionRunner(dryRun: true))
        let hit = binder.handle(event(.swipe(.left)))
        XCTAssertEqual(hit.count, 1)
        XCTAssertTrue(hit[0].ran)
        XCTAssertTrue(binder.handle(event(.swipe(.right))).isEmpty)
    }

    func testFingerCountConstraint() {
        func swipe(_ f: Int?) -> GestureEvent {
            GestureEvent(kind: .swipe(.left), chirality: .right, position: .zero, time: 0, fingerCount: f)
        }
        let two = GesturePattern(gesture: "swipe-left", fingers: 2)
        XCTAssertTrue(two.matches(swipe(2)))
        XCTAssertFalse(two.matches(swipe(3)))
        XCTAssertFalse(two.matches(swipe(nil)))
        XCTAssertTrue(GesturePattern(gesture: "swipe-left").matches(swipe(3))) // "any" matches
    }

    func testUnknownKeyIsReported() {
        let binder = GestureBinder(
            bindings: [GestureBinding(gesture: "pinch", action: .keystroke("nope-key"))],
            runner: ActionRunner(dryRun: true))
        let hit = binder.handle(event(.pinch(.began)))
        XCTAssertEqual(hit.count, 1)
        XCTAssertFalse(hit[0].ran, "unknown key should surface as an error, not run")
    }
}
