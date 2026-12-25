import Foundation

/// The parts of the X500's status reply whose meaning has been confirmed on a real speaker.
struct SpeakerStatus: Equatable {
    static let batterySteps = 5

    let volumeStep: Int
    let batteryLevel: Int
    let firmware: String
    let serial: String
    let soundMode: SoundMode?
    let equalizer: SpeakerEqualizer?

    init?(body: [UInt8]) {
        guard body.count >= 28,
              let firmware = Self.ascii(body[7..<12]),
              let serial = Self.ascii(body[12..<28])
        else { return nil }
        volumeStep = Int(body[0])
        batteryLevel = min(Int(body[1]), Self.batterySteps)
        self.firmware = firmware
        self.serial = serial
        soundMode = body.count > 33 ? SoundMode(rawValue: body[33]) : nil
        equalizer = SpeakerEqualizer(statusBody: body)
    }

    private static func ascii(_ bytes: ArraySlice<UInt8>) -> String? {
        guard bytes.allSatisfy({ (0x20...0x7E).contains($0) }) else { return nil }
        return String(decoding: bytes, as: UTF8.self)
    }
}
