import Foundation

/// Slider positions run from 0 to 1. Loudness is heard logarithmically, so the gain is a curve.
enum Volume {
    static let step = 1.0 / 16

    static func gain(at position: Double) -> Float {
        let position = clamp(position)
        return Float(position * position)
    }

    /// The next whole step up or down, so repeated key presses land on even positions.
    static func stepped(from position: Double, up: Bool) -> Double {
        let steps = position / step
        let next = up ? (steps + 0.001).rounded(.down) + 1 : (steps - 0.001).rounded(.up) - 1
        return clamp(next * step)
    }

    static func clamp(_ position: Double) -> Double { min(max(position, 0), 1) }
}
