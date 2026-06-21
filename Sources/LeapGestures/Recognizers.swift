import Foundation
import LeapCore

/// Fast directional hand motion → `.swipe`, tagged with the extended non-thumb
/// finger count (0–4) so a 1-/2-/3-finger swipe is distinguishable from an open
/// hand. The pose is sampled while the hand is *not* mid-swipe (fingers blur
/// during the fast motion). To avoid "ping-pong" (a return stroke reading as the
/// opposite swipe), the hand must slow below `rearmSpeed` before it can fire again.
public final class SwipeRecognizer: GestureRecognizer {
    public var minSpeed: Float          // mm/s along the dominant axis to fire
    public var rearmSpeed: Float        // must drop below this to re-arm
    public var cooldown: TimeInterval   // hard floor between fires

    private struct State {
        var lastFire: TimeInterval = -.greatestFiniteMagnitude
        var armed = true
        var poseFingers = 0             // sampled just before the swipe
    }
    private var state: [Chirality: State] = [:]

    public init(minSpeed: Float = 600, rearmSpeed: Float = 250, cooldown: TimeInterval = 0.3) {
        self.minSpeed = minSpeed
        self.rearmSpeed = rearmSpeed
        self.cooldown = cooldown
    }

    public func reset() { state.removeAll() }

    public func process(_ frame: TrackingFrame) -> [GestureEvent] {
        var events: [GestureEvent] = []
        for hand in frame.hands {
            var st = state[hand.chirality] ?? State()
            defer { state[hand.chirality] = st }

            let v = hand.palmVelocity
            let ax = abs(v.x), ay = abs(v.y)
            let speed = max(ax, ay)

            // Capture the deliberate finger pose before the hand accelerates.
            if speed < minSpeed {
                st.poseFingers = hand.fingers.lazy.filter { $0.type != .thumb && $0.isExtended }.count
            }
            // Re-arm once the hand has clearly slowed (end of a stroke / at rest).
            if speed < rearmSpeed { st.armed = true }

            guard st.armed, frame.time - st.lastFire >= cooldown else { continue }

            let direction: SwipeDirection?
            if ax >= minSpeed && ax >= ay {
                direction = v.x > 0 ? .right : .left
            } else if ay >= minSpeed && ay > ax {
                direction = v.y > 0 ? .up : .down
            } else {
                direction = nil
            }
            if let direction {
                st.armed = false
                st.lastFire = frame.time
                events.append(GestureEvent(kind: .swipe(direction),
                                           chirality: hand.chirality,
                                           position: hand.palmPosition,
                                           time: frame.time,
                                           fingerCount: st.poseFingers))
            }
        }
        return events
    }
}

/// Hysteresis detector over a 0...1 strength signal — the shared core of pinch
/// and grab so they behave identically (begin high, end low, no chatter). An
/// optional `qualifies` predicate suppresses the gesture when the pose doesn't
/// count (e.g. ignore "pinch" while the hand is a fist).
public class StrengthGateRecognizer: GestureRecognizer {
    private let makeKind: (GesturePhase) -> GestureEvent.Kind
    private let strength: (Hand) -> Float
    private let qualifies: (Hand) -> Bool
    private let enter: Float
    private let exit: Float
    private var active: Set<Chirality> = []

    public init(enter: Float, exit: Float,
                strength: @escaping (Hand) -> Float,
                qualifies: @escaping (Hand) -> Bool = { _ in true },
                kind: @escaping (GesturePhase) -> GestureEvent.Kind) {
        precondition(exit < enter, "exit threshold must be below enter for hysteresis")
        self.enter = enter
        self.exit = exit
        self.strength = strength
        self.qualifies = qualifies
        self.makeKind = kind
    }

    public func reset() { active.removeAll() }

    /// Effective strength: zero when the pose is disqualified, forcing a clean end.
    private func value(_ hand: Hand) -> Float { qualifies(hand) ? strength(hand) : 0 }

    public func process(_ frame: TrackingFrame) -> [GestureEvent] {
        var events: [GestureEvent] = []
        var seen: Set<Chirality> = []
        for hand in frame.hands {
            seen.insert(hand.chirality)
            let s = value(hand)
            if !active.contains(hand.chirality), s >= enter {
                active.insert(hand.chirality)
                events.append(event(.began, hand, frame.time))
            } else if active.contains(hand.chirality), s <= exit {
                active.remove(hand.chirality)
                events.append(event(.ended, hand, frame.time))
            }
        }
        // A hand that left the frame mid-gesture should end cleanly.
        for chirality in active.subtracting(seen) {
            active.remove(chirality)
            events.append(GestureEvent(kind: makeKind(.ended), chirality: chirality,
                                       position: .zero, time: frame.time))
        }
        return events
    }

    private func event(_ phase: GesturePhase, _ hand: Hand, _ time: TimeInterval) -> GestureEvent {
        GestureEvent(kind: makeKind(phase), chirality: hand.chirality,
                     position: hand.palmPosition, time: time)
    }
}

/// Thumb-and-index pinch, with hysteresis. Suppressed while the hand is a fist,
/// so a deliberate pinch is distinct from a full grab (which also reads pinch).
public final class PinchRecognizer: StrengthGateRecognizer {
    public init(enter: Float = 0.85, exit: Float = 0.6, maxGrabStrength: Float = 0.6) {
        super.init(enter: enter, exit: exit,
                   strength: { $0.pinchStrength },
                   qualifies: { $0.grabStrength < maxGrabStrength },
                   kind: GestureEvent.Kind.pinch)
    }
}

/// Closing the hand into a fist, with hysteresis.
public final class GrabRecognizer: StrengthGateRecognizer {
    public init(enter: Float = 0.9, exit: Float = 0.6) {
        super.init(enter: enter, exit: exit, strength: { $0.grabStrength }, kind: GestureEvent.Kind.grab)
    }
}
