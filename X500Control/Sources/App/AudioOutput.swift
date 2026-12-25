import AudioToolbox
import CoreAudio
import Foundation

/// Follows the speaker as a macOS sound output: volume, playback and audio format.
final class AudioOutput {
    struct State: Equatable {
        var isAvailable = false
        var isDefault = false
        var isPlaying = false
        var volume: Double?
        var sampleRate = 0.0

        /// Bluetooth falls back to low-quality call audio while an app uses the speaker's mic.
        var isCallMode: Bool { isAvailable && sampleRate > 0 && sampleRate < 32000 }
    }

    var onChange: (State) -> Void = { _ in }

    private typealias Listener = (object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let devices = address(kAudioHardwarePropertyDevices)
    private static let defaultOutput = address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let running = address(kAudioDevicePropertyDeviceIsRunningSomewhere)
    private static let rate = address(kAudioDevicePropertyNominalSampleRate)
    private static let volume = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)

    private var bluetoothAddress = ""
    private var device: AudioObjectID?
    private var systemListeners: [Listener] = []
    private var deviceListeners: [Listener] = []

    func follow(bluetoothAddress: String) {
        self.bluetoothAddress = bluetoothAddress.uppercased().replacingOccurrences(of: ":", with: "-")
        if systemListeners.isEmpty {
            systemListeners = [Self.devices, Self.defaultOutput].compactMap { listen(Self.system, $0) }
        }
        refresh()
    }

    func setVolume(_ value: Double) {
        guard let device else { return }
        var address = Self.volume
        var scalar = Float32(min(max(value, 0), 1))
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &scalar)
    }

    func makeDefault() {
        guard var device else { return }
        var address = Self.defaultOutput
        AudioObjectSetPropertyData(Self.system, &address, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &device)
    }

    private func refresh() {
        let found = findDevice()
        if found != device {
            deviceListeners.forEach(stopListening)
            device = found
            deviceListeners = found.map { id in [Self.running, Self.rate, Self.volume].compactMap { listen(id, $0) } } ?? []
        }
        guard let device else { onChange(State()); return }
        onChange(State(
            isAvailable: true,
            isDefault: Self.read(Self.system, Self.defaultOutput, AudioObjectID(0)) == device,
            isPlaying: Self.read(device, Self.running, UInt32(0)) == 1,
            volume: Self.read(device, Self.volume, Float32(0)).map(Double.init),
            sampleRate: Self.read(device, Self.rate, Float64(0)) ?? 0
        ))
    }

    private func findDevice() -> AudioObjectID? {
        guard !bluetoothAddress.isEmpty else { return nil }
        var address = Self.devices
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Self.system, &address, 0, nil, &size) == noErr else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(Self.system, &address, 0, nil, &size, &ids) == noErr else { return nil }
        return ids.first { id in
            guard let uid = Self.uid(of: id)?.uppercased() else { return false }
            return uid.hasPrefix(bluetoothAddress) && uid.hasSuffix(":OUTPUT")
        }
    }

    private static func uid(of id: AudioObjectID) -> String? {
        var address = address(kAudioDevicePropertyDeviceUID)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func read<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var address = address
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(object, &address),
              AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr
        else { return nil }
        return value
    }

    private func listen(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Listener? {
        var address = address
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return nil }
        return (object, address, block)
    }

    private func stopListening(_ listener: Listener) {
        var address = listener.address
        AudioObjectRemovePropertyListenerBlock(listener.object, &address, .main, listener.block)
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
