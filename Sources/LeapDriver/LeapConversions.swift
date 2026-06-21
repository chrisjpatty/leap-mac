import CLeapC
import LeapCore

extension Vector3 {
    init(_ v: LEAP_VECTOR) { self.init(v.x, v.y, v.z) }
}

/// Maps LeapC's C structs into LeapCore's Swift value types.
enum LeapConvert {
    static func frame(_ e: LEAP_TRACKING_EVENT) -> TrackingFrame {
        var hands: [Hand] = []
        hands.reserveCapacity(Int(e.nHands))
        if let p = e.pHands {
            for i in 0..<Int(e.nHands) {
                hands.append(hand(p[i]))
            }
        }
        return TrackingFrame(id: e.tracking_frame_id, timestamp: e.info.timestamp, hands: hands)
    }

    static func hand(_ h: LEAP_HAND) -> Hand {
        Hand(
            id: Int32(bitPattern: h.id),
            chirality: h.type == eLeapHandType_Left ? .left : .right,
            palmPosition: Vector3(h.palm.position),
            palmNormal: Vector3(h.palm.normal),
            palmVelocity: Vector3(h.palm.velocity),
            direction: Vector3(h.palm.direction),
            grabStrength: h.grab_strength,
            pinchStrength: h.pinch_strength,
            confidence: h.confidence,
            fingers: [
                finger(.thumb,  h.thumb),
                finger(.index,  h.index),
                finger(.middle, h.middle),
                finger(.ring,   h.ring),
                finger(.pinky,  h.pinky),
            ]
        )
    }

    static func finger(_ type: FingerType, _ d: LEAP_DIGIT) -> Finger {
        let tip = Vector3(d.distal.next_joint)
        let base = Vector3(d.distal.prev_joint)
        return Finger(
            type: type,
            tipPosition: tip,
            direction: (tip - base).normalized,
            isExtended: d.is_extended != 0
        )
    }
}
