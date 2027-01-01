import CoreBluetooth
import Foundation
import IOBluetooth

/// Owns the Bluetooth control channel to the X500. It never drops the speaker's audio connection.
///
/// Use it from the main thread. IOBluetooth may call back on other threads, notably for
/// connect notifications, so every callback hops to the main thread before touching state.
final class SpeakerLink: NSObject {
    enum Phase: Equatable {
        case starting, permissionDenied, bluetoothOff, notPaired, disconnected, connecting, connected, failed
    }

    var onPhase: (Phase) -> Void = { _ in }
    var onPacket: (Packet) -> Void = { _ in }
    var onDevice: (_ name: String, _ address: String) -> Void = { _, _ in }

    /// The X500's vendor control service. The last four digits are its model number, A3131.
    private static let serviceUUID: [UInt8] = [
        0x0C, 0xF1, 0x2D, 0x31, 0xFA, 0xC3, 0x45, 0x53, 0xBD, 0x80, 0xD6, 0x83, 0x2E, 0x7B, 0x31, 0x31,
    ]
    private static let settleDelay = 1.0
    private static let openTimeout = 6.0
    private static let firstRequestDelay = 0.3
    private static let replyTimeout = 0.8
    private static let sendGap = 0.12
    private static let retryDelays = [2.0, 5.0, 15.0]

    private(set) var phase = Phase.starting { didSet { if phase != oldValue { onPhase(phase) } } }
    private var central: CBCentralManager?
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotification: IOBluetoothUserNotification?
    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?
    private var decoder = PacketDecoder()
    private var pending: DispatchWorkItem?
    private var failedAttempts = 0
    private var queue: [(command: Command, body: [UInt8])] = []
    private var isDraining = false

    /// IOBluetooth blocks the calling thread while macOS shows its permission prompt, so
    /// permission is settled through CoreBluetooth, which is asynchronous, before touching it.
    func start() {
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func connect() {
        failedAttempts = 0
        guard let device = device ?? Self.findSpeaker() else { phase = .notPaired; return }
        self.device = device
        if device.isConnected() {
            openChannel()
        } else {
            phase = .connecting
            schedule(after: 15) { [weak self] in self?.phase = .disconnected }
            if device.openConnection(self) != kIOReturnSuccess { cancelPending(); phase = .disconnected }
        }
    }

    /// Queues a message. A newer message replaces a waiting one with the same command, so
    /// dragging a control sends only its latest value.
    func request(_ command: Command, body: [UInt8] = []) {
        guard phase == .connected else { return }
        queue.removeAll { $0.command == command }
        queue.append((command, body))
        if !isDraining { drainQueue() }
    }

    /// Sends queued messages with a gap, because the speaker ignores ones that arrive back to back.
    private func drainQueue() {
        guard phase == .connected, !queue.isEmpty else { isDraining = false; return }
        isDraining = true
        let next = queue.removeFirst()
        guard send(next.command, body: next.body) else { isDraining = false; channelLost(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.sendGap) { [weak self] in self?.drainQueue() }
    }

    func stop() {
        cancelPending()
        connectNotification?.unregister()
        disconnectNotification?.unregister()
        closeChannel()
    }

    // MARK: - Finding the speaker

    private static func findSpeaker() -> IOBluetoothDevice? {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let speakers = paired.filter { controlRecord(of: $0) != nil }
        return speakers.first { $0.isConnected() } ?? speakers.first
    }

    private static func controlRecord(of device: IOBluetoothDevice) -> IOBluetoothSDPServiceRecord? {
        device.getServiceRecord(for: IOBluetoothSDPUUID(bytes: serviceUUID, length: serviceUUID.count))
    }

    /// Re-evaluates which speaker to use whenever Bluetooth connections change.
    private func evaluate() {
        guard phase != .connected, phase != .connecting else { return }
        guard let found = Self.findSpeaker() else { device = nil; phase = .notPaired; return }
        device = found
        onDevice(found.name ?? "Motion X500", found.addressString ?? "")
        if found.isConnected() { openChannel() } else { phase = .disconnected }
    }

    // MARK: - Channel

    private func openChannel() {
        guard let device else { return }
        phase = .connecting
        onDevice(device.name ?? "Motion X500", device.addressString ?? "")
        disconnectNotification?.unregister()
        disconnectNotification = device.register(
            forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))

        // Attaching to the existing link first is required: without it the channel never opens.
        guard device.openConnection() == kIOReturnSuccess else { attemptFailed(); return }
        schedule(after: Self.settleDelay) { [weak self] in
            guard let self, let record = Self.controlRecord(of: device) else { self?.attemptFailed(); return }
            var id: BluetoothRFCOMMChannelID = 0
            guard record.getRFCOMMChannelID(&id) == kIOReturnSuccess,
                  device.openRFCOMMChannelAsync(&self.channel, withChannelID: id, delegate: self) == kIOReturnSuccess
            else { self.attemptFailed(); return }
            self.schedule(after: Self.openTimeout) { [weak self] in self?.attemptFailed() }
        }
    }

    /// Asks for the status until the speaker answers. It can ignore requests that arrive
    /// right after the channel opens, so an open channel alone doesn't count as connected.
    private func shakeHands(attemptsLeft: Int) {
        guard attemptsLeft > 0, send(.status) else { attemptFailed(); return }
        schedule(after: Self.replyTimeout) { [weak self] in self?.shakeHands(attemptsLeft: attemptsLeft - 1) }
    }

    private func send(_ command: Command, body: [UInt8] = []) -> Bool {
        guard let channel else { return false }
        var bytes = Packet.outbound(command, body: body)
        return channel.writeSync(&bytes, length: UInt16(bytes.count)) == kIOReturnSuccess
    }

    private func received(_ packet: Packet) {
        if phase == .connecting, channel != nil {
            cancelPending()
            failedAttempts = 0
            phase = .connected
            request(.charging)
            request(.light)
        }
        onPacket(packet)
    }

    private func attemptFailed() {
        closeChannel()
        guard device?.isConnected() == true else { cancelPending(); phase = .disconnected; return }
        guard failedAttempts < Self.retryDelays.count else { cancelPending(); phase = .failed; return }
        let delay = Self.retryDelays[failedAttempts]
        failedAttempts += 1
        phase = .connecting
        schedule(after: delay) { [weak self] in self?.openChannel() }
    }

    private func channelLost() {
        guard phase == .connected || phase == .connecting else { return }
        attemptFailed()
    }

    private func closeChannel() {
        channel?.setDelegate(nil)
        channel?.close()
        channel = nil
        decoder.reset()
        queue = []
    }

    private func schedule(after delay: Double, _ work: @escaping () -> Void) {
        pending?.cancel()
        let item = DispatchWorkItem(block: work)
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
    }

    // MARK: - Device notifications

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        onMain { self.evaluate() }
    }

    @objc private func deviceDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        onMain {
            self.cancelPending()
            self.closeChannel()
            self.failedAttempts = 0
            self.phase = .disconnected
        }
    }

    /// Called by IOBluetooth when `openConnection(_:)` finishes.
    @objc func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        onMain {
            self.cancelPending()
            if status == kIOReturnSuccess { self.openChannel() } else { self.phase = .disconnected }
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
}

extension SpeakerLink: IOBluetoothRFCOMMChannelDelegate {
    func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        onMain {
            guard status == kIOReturnSuccess else { self.attemptFailed(); return }
            self.schedule(after: Self.firstRequestDelay) { [self] in shakeHands(attemptsLeft: 4) }
        }
    }

    func rfcommChannelData(_ channel: IOBluetoothRFCOMMChannel!, data: UnsafeMutableRawPointer!, length: Int) {
        let bytes = [UInt8](UnsafeRawBufferPointer(start: data, count: length))
        onMain { self.decoder.append(bytes).forEach(self.received) }
    }

    func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
        onMain { self.channelLost() }
    }
}

extension SpeakerLink: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if connectNotification == nil {
                connectNotification = IOBluetoothDevice.register(
                    forConnectNotifications: self, selector: #selector(deviceConnected(_:device:)))
            }
            evaluate()
        case .unauthorized:
            phase = .permissionDenied
        case .poweredOff:
            cancelPending()
            closeChannel()
            phase = .bluetoothOff
        default:
            break
        }
    }
}
