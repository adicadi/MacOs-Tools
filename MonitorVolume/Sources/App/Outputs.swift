import AudioToolbox
import CoreAudio
import Foundation

struct OutputDevice: Identifiable, Equatable {
    let id: AudioObjectID
    let uid: String
    let name: String
    let transport: UInt32
    /// Whether macOS can change the volume itself.
    let hasVolume: Bool

    /// Aggregate and virtual outputs are other apps' plumbing, so they are left alone.
    var needsEngine: Bool {
        !hasVolume && ![
            kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAirPlay,
        ].contains(transport)
    }

    var symbol: String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "display"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "hifispeaker.fill"
        case kAudioDeviceTransportTypeAirPlay: "airplay.audio"
        default: "speaker.wave.2.fill"
        }
    }
}

/// The Mac's sound outputs, and the volume of those that have one.
final class Outputs {
    var onChange: () -> Void = {}

    private static let devices = HAL.address(kAudioHardwarePropertyDevices)
    private static let selected = HAL.address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let rate = HAL.address(kAudioDevicePropertyNominalSampleRate)
    private static let volume = HAL.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
    private static let mute = HAL.address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)

    private(set) var all: [OutputDevice] = []
    private(set) var current: OutputDevice?
    private var systemListeners: [HALListener] = []
    private var deviceListeners: [HALListener] = []

    func start() {
        systemListeners = [Self.devices, Self.selected].compactMap { address in
            HALListener(HAL.system, address) { [weak self] in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        let streams = HAL.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
        all = HAL.objects(HAL.system, Self.devices).compactMap { id in
            guard !HAL.objects(id, streams).isEmpty,
                  let uid = HAL.string(id, kAudioDevicePropertyDeviceUID), !uid.hasPrefix(VolumeEngine.uidPrefix)
            else { return nil }
            return OutputDevice(
                id: id, uid: uid, name: HAL.string(id, kAudioObjectPropertyName) ?? "Unknown",
                transport: HAL.read(id, HAL.address(kAudioDevicePropertyTransportType), UInt32(0)) ?? 0,
                hasVolume: HAL.isSettable(id, Self.volume))
        }
        let selected = HAL.read(HAL.system, Self.selected, AudioObjectID(0))
        let previous = current?.id
        current = all.first { $0.id == selected }
        if current?.id != previous {
            deviceListeners = current.map { device in
                [Self.volume, Self.mute, Self.rate].compactMap { address in
                    HALListener(device.id, address) { [weak self] in self?.onChange() }
                }
            } ?? []
        }
        onChange()
    }

    func select(_ device: OutputDevice) { HAL.write(HAL.system, Self.selected, device.id) }

    func sampleRate(of device: OutputDevice) -> Double { HAL.read(device.id, Self.rate, Float64(0)) ?? 0 }
    func volume(of device: OutputDevice) -> Double { Double(HAL.read(device.id, Self.volume, Float32(0)) ?? 0) }
    func setVolume(_ value: Double, of device: OutputDevice) { HAL.write(device.id, Self.volume, Float32(value)) }
    func isMuted(_ device: OutputDevice) -> Bool { HAL.read(device.id, Self.mute, UInt32(0)) == 1 }
    func setMuted(_ muted: Bool, of device: OutputDevice) { HAL.write(device.id, Self.mute, UInt32(muted ? 1 : 0)) }
}
