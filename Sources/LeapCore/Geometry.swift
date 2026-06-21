import Foundation

/// A 3D vector in Leap's right-handed coordinate system, in millimeters.
///
/// Origin is the center of the device. +x points to the device's right,
/// +y points up (away from the device top face), +z points toward the user.
public struct Vector3: Sendable, Hashable, Codable {
    public var x: Float
    public var y: Float
    public var z: Float

    public init(_ x: Float, _ y: Float, _ z: Float) {
        self.x = x; self.y = y; self.z = z
    }

    public static let zero = Vector3(0, 0, 0)

    public var magnitude: Float { (x * x + y * y + z * z).squareRoot() }

    public var normalized: Vector3 {
        let m = magnitude
        return m > 0 ? Vector3(x / m, y / m, z / m) : .zero
    }

    public func dot(_ o: Vector3) -> Float { x * o.x + y * o.y + z * o.z }

    public func distance(to o: Vector3) -> Float { (self - o).magnitude }

    public static func - (a: Vector3, b: Vector3) -> Vector3 {
        Vector3(a.x - b.x, a.y - b.y, a.z - b.z)
    }
    public static func + (a: Vector3, b: Vector3) -> Vector3 {
        Vector3(a.x + b.x, a.y + b.y, a.z + b.z)
    }
    public static func * (a: Vector3, s: Float) -> Vector3 {
        Vector3(a.x * s, a.y * s, a.z * s)
    }
}
