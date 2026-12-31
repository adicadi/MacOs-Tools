import Foundation

var failures = 0
func expect(_ condition: Bool, _ name: String) {
    print(condition ? "ok   \(name)" : "FAIL \(name)")
    if !condition { failures += 1 }
}
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }

expect(Volume.gain(at: 0) == 0 && Volume.gain(at: 1) == 1, "the ends are silent and unchanged")
expect(Volume.gain(at: 2) == 1 && Volume.gain(at: -1) == 0, "sound is never amplified")
expect(near(Volume.stepped(from: 0.5, up: true), 0.5625), "a key press moves one step up")
expect(near(Volume.stepped(from: 0.5, up: false), 0.4375), "a key press moves one step down")
expect(near(Volume.stepped(from: 0.52, up: true), 0.5625), "an uneven position goes to the next step up")
expect(near(Volume.stepped(from: 0.52, up: false), 0.5), "an uneven position goes to the next step down")
var position = 0.0
for _ in 0..<16 { position = Volume.stepped(from: position, up: true) }
expect(position == 1 && Volume.stepped(from: 1, up: true) == 1, "16 presses reach full and stay there")
for _ in 0..<16 { position = Volume.stepped(from: position, up: false) }
expect(position == 0, "16 presses return to silence")

let frames = 2000
let ones = [Float](repeating: 1, count: frames * 2)
var out = [Float](repeating: 9, count: frames * 2)
var ramp = GainRamp(current: 0, target: 1)
ramp.apply(input: ones, inputChannels: 2, output: &out, outputChannels: 2, frames: frames)
let jumps = (1..<frames).map { abs(out[$0 * 2] - out[$0 * 2 - 2]) }.max()!
expect(jumps <= GainRamp.slope * 1.01, "a gain change has no sudden jump")
expect(out[frames * 2 - 1] == 1, "the ramp reaches its target")

var split = GainRamp(current: 0, target: 1)
var parts = [Float](repeating: 0, count: 512)
split.apply(input: ones, inputChannels: 2, output: &parts, outputChannels: 2, frames: 256)
let last = parts[511]
split.advance(frames: 256)
split.apply(input: ones, inputChannels: 2, output: &parts, outputChannels: 2, frames: 256)
expect(abs(parts[0] - last) <= GainRamp.slope * 1.1, "the ramp continues smoothly into the next buffer")

var wide = [Float](repeating: 9, count: 8 * 4)
GainRamp(current: 1, target: 1).apply(input: ones, inputChannels: 2, output: &wide, outputChannels: 8, frames: 4)
expect(wide[1] == 1 && wide[2] == 0 && wide[7] == 0, "extra output channels are silent")

print(failures == 0 ? "all tests passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
