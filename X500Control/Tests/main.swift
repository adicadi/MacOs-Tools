import Foundation

// A plain test runner: XCTest is not part of the Command Line Tools.
var failures = 0
func check(_ condition: Bool, _ name: String) {
    print(condition ? "  ok    \(name)" : "  FAIL  \(name)")
    if !condition { failures += 1 }
}
func bytes(_ hex: String) -> [UInt8] { hex.split(separator: " ").map { UInt8($0, radix: 16)! } }
func frame(_ group: UInt8, _ id: UInt8, _ body: [UInt8]) -> [UInt8] {
    let length = Packet.headerLength + body.count + 1
    let head = Packet.inboundMarker + [group, id, UInt8(length & 0xFF), UInt8(length >> 8)] + body
    return head + [Packet.checksum(head)]
}

// Layout captured from a real X500 on firmware 4.0.7, with the serial number replaced.
let serial = Array("TESTSERIAL000001".utf8)
let statusBody = bytes("09 05 00 00 01 01 01 34 2e 30 2e 37") + serial
    + bytes("00 31 00 00 00 00") + (0..<9).flatMap { _ in bytes("78 07 14") } + bytes("7e 0c 01")
let status = frame(1, 1, statusBody)
let volume = bytes("09 ff 00 00 01 01 09 0b 00 06 24")

check(Packet.outbound(.status) == bytes("08 ee 00 00 00 01 01 0a 00 02"), "status request matches the bytes the speaker accepted")
check(status.count == 74, "status frame has the captured length")

var decoder = PacketDecoder()
check(decoder.append(volume) == [Packet(command: .volume, body: [6])], "decodes a captured volume event")
check(decoder.append(status + volume).map(\.command) == [.status, .volume], "decodes merged packets")
check(status.flatMap { decoder.append([$0]) }.map(\.command) == [.status], "decodes a packet split into single bytes")
check(decoder.append([0x00, 0x09, 0x12] + volume).count == 1, "skips leading noise")
var corrupt = volume; corrupt[9] = 7
check(decoder.append(corrupt).isEmpty, "rejects a bad checksum")
check(decoder.append(volume).count == 1, "recovers after a bad checksum")
check(decoder.append(Packet.inboundMarker + [1, 1, 0xFF, 0xFF]).isEmpty, "rejects an impossible length")
check(decoder.append(volume).count == 1, "recovers after an impossible length")

let parsed = SpeakerStatus(body: statusBody)
check(parsed?.volumeStep == 9 && parsed?.batteryLevel == 5, "parses volume and battery")
check(parsed?.firmware == "4.0.7" && parsed?.serial == "TESTSERIAL000001", "parses firmware and serial")
check(parsed?.soundMode == .anker, "parses the sound mode")
var spatialBody = statusBody; spatialBody[28] = 1; spatialBody[33] = 2
check(SpeakerStatus(body: spatialBody)?.soundMode == .dynamic, "parses a spatial sound mode")
spatialBody[33] = 9
check(SpeakerStatus(body: spatialBody).map { $0.soundMode == nil } == true, "tolerates an unknown sound mode")
check(decoder.append(frame(2, 0x8F, [1])) == [Packet(command: .soundModeChanged, body: [1])], "decodes a mode button event")
check(SpeakerStatus(body: Array(statusBody.prefix(27))) == nil, "rejects a short status")
check(SpeakerStatus(body: [UInt8](repeating: 0, count: 64)) == nil, "rejects a non-text firmware")

let flatBands = [UInt8]((0..<9).flatMap { _ in bytes("78 07 14") })
check(parsed?.equalizer?.gains == Equalizer.flat, "parses a flat equalizer")
check(parsed?.equalizer?.writeBody == bytes("fe 01 ff") + flatBands, "equalizer message matches the bytes the speaker accepted")
var edited = parsed!.equalizer!; edited.gains[0] = 6; edited.gains[8] = -20
check(edited.writeBody[3] == 180 && edited.writeBody[27] == 60 && edited.writeBody[28] == 0x07, "encodes and limits gains, keeping filter bytes")
var shifted = statusBody; shifted[34] = 0x14
check(SpeakerStatus(body: shifted).map { $0.equalizer == nil } == true, "refuses an unexpected equalizer layout")

check(LightColor(body: bytes("77 ff 00"))?.bytes == bytes("77 ff 00"), "round-trips a light color")
check(LightColor(hue: 0, saturation: 1).bytes == [255, 0, 0] && LightColor(hue: 1 / 3, saturation: 1).bytes == [0, 255, 0]
    && LightColor(hue: 2 / 3, saturation: 1).bytes == [0, 0, 255] && LightColor(hue: 0.4, saturation: 0).bytes == [255, 255, 255], "wheel gives red, green, blue and white")
check(stride(from: 0.0, to: 1, by: 0.05).allSatisfy {
    let wheel = LightColor(hue: $0, saturation: 0.8).hueAndSaturation
    return abs(wheel.hue - $0) < 0.01 && abs(wheel.saturation - 0.8) < 0.01
}, "wheel position survives conversion")

check(Equalizer.snap(1.3) == 1.5 && Equalizer.snap(99) == 6 && Equalizer.snap(-99) == -6, "snaps and clamps gains")
check(Equalizer.builtIn.allSatisfy { $0.gains.count == Equalizer.bands.count && $0.gains.allSatisfy { Equalizer.snap($0) == $0 } }, "built-in presets are valid")
let saved = try! JSONEncoder().encode(Equalizer.builtIn)
check(try! JSONDecoder().decode([EqualizerPreset].self, from: saved) == Equalizer.builtIn, "presets survive saving")

print(failures == 0 ? "All tests passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
