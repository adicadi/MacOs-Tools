import Foundation

/// The colour of the speaker's top light, as the speaker stores it.
struct LightColor: Codable, Hashable {
    var red, green, blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    init?(body: [UInt8]) {
        guard body.count == 3 else { return nil }
        self.init(red: body[0], green: body[1], blue: body[2])
    }

    /// A full-brightness colour from a position on the colour wheel. All values are 0...1.
    init(hue: Double, saturation: Double) {
        func channel(_ offset: Double) -> UInt8 {
            let k = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
            let value = 1 - saturation * max(0, min(k, 4 - k, 1))
            return UInt8((min(max(value, 0), 1) * 255).rounded())
        }
        self.init(red: channel(5), green: channel(3), blue: channel(1))
    }

    var bytes: [UInt8] { [red, green, blue] }

    var hueAndSaturation: (hue: Double, saturation: Double) {
        let r = Double(red), g = Double(green), b = Double(blue)
        let high = max(r, g, b), spread = high - min(r, g, b)
        guard spread > 0 else { return (0, 0) }
        let sector = switch high {
        case r: (g - b) / spread
        case g: (b - r) / spread + 2
        default: (r - g) / spread + 4
        }
        return ((sector < 0 ? sector + 6 : sector) / 6, spread / high)
    }
}
