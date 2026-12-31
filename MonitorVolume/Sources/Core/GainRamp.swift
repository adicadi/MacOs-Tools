/// Scales audio, moving to a new gain gradually because a sudden jump is heard as a click.
/// Runs on the audio thread: no allocation, locks or reference counting.
struct GainRamp {
    /// Change per frame. At 48 kHz a full sweep takes 20 ms.
    static let slope: Float = 1.0 / 960

    var current: Float
    var target: Float

    /// Writes scaled interleaved input to interleaved output. Output channels without a source stay silent.
    func apply(
        input: UnsafePointer<Float>, inputChannels: Int, output: UnsafeMutablePointer<Float>, outputChannels: Int, frames: Int
    ) {
        var gain = current
        for frame in 0..<frames {
            gain = Self.next(gain, toward: target)
            for channel in 0..<outputChannels {
                output[frame * outputChannels + channel] =
                    channel < inputChannels ? input[frame * inputChannels + channel] * gain : 0
            }
        }
    }

    mutating func advance(frames: Int) {
        let distance = Self.slope * Float(frames)
        current = abs(target - current) <= distance ? target : current + (target > current ? distance : -distance)
    }

    private static func next(_ gain: Float, toward target: Float) -> Float {
        abs(target - gain) <= slope ? target : gain + (target > gain ? slope : -slope)
    }
}
