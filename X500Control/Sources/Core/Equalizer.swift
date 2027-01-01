import Foundation

struct EqualizerPreset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var gains: [Double]
    /// The light that comes on with this preset.
    var light: LightColor?
}

enum Equalizer {
    /// Band centres documented for the related Motion+. The band order is confirmed on the X500,
    /// but these frequencies are not. They are labels only and are never sent.
    static let bands: [Double] = [80, 150, 300, 500, 700, 1000, 5000, 8000, 12000]
    static let range: ClosedRange<Double> = -6...6
    static let step = 0.5
    static let flat = [Double](repeating: 0, count: bands.count)

    static let builtIn: [EqualizerPreset] = [
        EqualizerPreset(name: "Flat", gains: flat, light: LightColor(red: 255, green: 255, blue: 255)),
        EqualizerPreset(name: "Clear", gains: [0, -2, -2, 0, 0, 0, 1.5, 1.5, 1], light: LightColor(red: 0, green: 170, blue: 255)),
        EqualizerPreset(name: "Warm", gains: [2, 1.5, 1, 0, 0, 0, -1, -1.5, -2], light: LightColor(red: 255, green: 120, blue: 20)),
        EqualizerPreset(name: "Vocal", gains: [-3, -2, -1, 1, 2, 2.5, 1.5, 0, 0], light: LightColor(red: 255, green: 40, blue: 130)),
        EqualizerPreset(name: "Night", gains: [-5, -3, -1, 0, 1, 1, 0, -1, -2], light: LightColor(red: 90, green: 40, blue: 255)),
    ]

    static func snap(_ gain: Double) -> Double {
        let snapped = (gain / step).rounded() * step
        return min(max(snapped, range.lowerBound), range.upperBound)
    }

    static func label(for frequency: Double) -> String {
        frequency >= 1000 ? "\(Int(frequency / 1000))k" : "\(Int(frequency))"
    }
}

/// The nine equalizer bands as the speaker stores them: a gain and two bytes describing the filter.
struct SpeakerEqualizer: Equatable {
    private static let zeroGain = 120.0
    private static let unitsPerDecibel = 10.0
    private static let statusOffset = 34

    var gains: [Double]
    /// Filter bytes, kept exactly as read so that only gains ever change.
    let filters: [[UInt8]]

    init?(statusBody: [UInt8]) {
        let count = Equalizer.bands.count
        guard statusBody.count >= Self.statusOffset + count * 3 else { return nil }
        let bands = (0..<count).map { Array(statusBody[(Self.statusOffset + $0 * 3)...].prefix(3)) }
        gains = bands.map { (Double($0[0]) - Self.zeroGain) / Self.unitsPerDecibel }
        filters = bands.map { Array($0.dropFirst()) }
        // A gain outside the editor's range means the layout isn't what we expect: don't write to it.
        guard gains.allSatisfy(Equalizer.range.contains) else { return nil }
    }

    /// Preset number, a big-endian mask with one bit for each band being changed, then the bands.
    var writeBody: [UInt8] {
        let mask = UInt16(1) << gains.count - 1
        let bands = zip(gains, filters).flatMap { gain, filter -> [UInt8] in
            let limited = min(max(gain, Equalizer.range.lowerBound), Equalizer.range.upperBound)
            return [UInt8((limited * Self.unitsPerDecibel + Self.zeroGain).rounded())] + filter
        }
        return [SoundMode.custom.rawValue, UInt8(mask >> 8), UInt8(mask & 0xFF)] + bands
    }
}
