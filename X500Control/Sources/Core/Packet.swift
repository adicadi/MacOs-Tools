import Foundation

/// A two-byte soundcore command identifier.
struct Command: Hashable {
    let group: UInt8
    let id: UInt8

    static let status = Command(group: 0x01, id: 0x01)
    static let battery = Command(group: 0x01, id: 0x03)
    static let charging = Command(group: 0x01, id: 0x04)
    static let volume = Command(group: 0x01, id: 0x09)
    /// Sent by the speaker when its spatial button is pressed.
    static let soundModeChanged = Command(group: 0x02, id: 0x8F)
    static let setSoundMode = Command(group: 0x02, id: 0x8B)
    static let setEqualizer = Command(group: 0x02, id: 0x88)
    static let light = Command(group: 0x0E, id: 0x0E)
    static let setLight = Command(group: 0x0E, id: 0x0D)
}

/// Wire format: 5-byte direction marker, 2-byte command, little-endian total length, body, checksum.
///
struct Packet: Equatable {
    static let outboundMarker: [UInt8] = [0x08, 0xEE, 0x00, 0x00, 0x00]
    static let inboundMarker: [UInt8] = [0x09, 0xFF, 0x00, 0x00, 0x01]
    static let headerLength = 9

    let command: Command
    let body: [UInt8]

    static func outbound(_ command: Command, body: [UInt8] = []) -> [UInt8] {
        let length = headerLength + body.count + 1
        let bytes = outboundMarker + [command.group, command.id, UInt8(length & 0xFF), UInt8(length >> 8)] + body
        return bytes + [checksum(bytes)]
    }

    static func checksum(_ bytes: some Sequence<UInt8>) -> UInt8 {
        bytes.reduce(0, &+)
    }
}

/// Reassembles packets from a byte stream that may split, merge or corrupt them.
struct PacketDecoder {
    private static let maximumLength = 1024
    private var buffer: [UInt8] = []

    mutating func append(_ bytes: [UInt8]) -> [Packet] {
        buffer += bytes
        var packets: [Packet] = []
        while true {
            skipToMarker()
            guard buffer.count >= Packet.headerLength else { return packets }
            let length = Int(buffer[7]) | Int(buffer[8]) << 8
            guard (Packet.headerLength + 1...Self.maximumLength).contains(length) else {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= length else { return packets }
            guard Packet.checksum(buffer[..<(length - 1)]) == buffer[length - 1] else {
                buffer.removeFirst()
                continue
            }
            packets.append(Packet(
                command: Command(group: buffer[5], id: buffer[6]),
                body: Array(buffer[Packet.headerLength..<(length - 1)])
            ))
            buffer.removeFirst(length)
        }
    }

    mutating func reset() { buffer = [] }

    /// Drops bytes until the buffer starts with a full or partial inbound marker.
    private mutating func skipToMarker() {
        let marker = Packet.inboundMarker
        let start = buffer.indices.first { index in
            zip(buffer[index...], marker).allSatisfy(==)
        }
        buffer.removeFirst(start ?? buffer.count)
    }
}
