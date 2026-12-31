import AppKit
import Observation
import ServiceManagement

@MainActor @Observable
final class VolumeModel {
    private(set) var outputs: [OutputDevice] = []
    private(set) var current: OutputDevice?
    private(set) var volume = 0.5
    private(set) var isMuted = false
    private(set) var permission = CapturePermission.Status.undecided
    private(set) var hasShortcuts = false
    private(set) var problem: String?
    private(set) var opensAtLogin = false

    /// Called when a shortcut changes the level.
    @ObservationIgnored var onKeyPress: () -> Void = {}
    @ObservationIgnored private let source = Outputs()
    @ObservationIgnored private let shortcuts = Shortcuts()
    @ObservationIgnored private let volumeKeys = VolumeKeyRemap()
    /// Without an engine macOS handles the volume keys itself.
    @ObservationIgnored private(set) var engine: VolumeEngine? { didSet { volumeKeys.setActive(engine != nil) } }
    @ObservationIgnored private var engineRate = 0.0

    /// Whether the slider does anything right now.
    var isControllable: Bool { current.map { $0.hasVolume || ($0.needsEngine && permission == .granted && problem == nil) } ?? false }
    var needsPermission: Bool { current?.needsEngine == true && permission != .granted }
    var symbol: String { Self.symbol(volume: volume, isMuted: isMuted) }

    static func symbol(volume: Double, isMuted: Bool) -> String {
        if isMuted || volume == 0 { return "speaker.slash.fill" }
        return volume < 0.34 ? "speaker.wave.1.fill" : volume < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }

    func start() {
        source.onChange = { [weak self] in MainActor.assumeIsolated { self?.update() } }
        source.start()
        shortcuts.onPress = { [weak self] action in MainActor.assumeIsolated { self?.perform(action) } }
        hasShortcuts = shortcuts.start()
        volumeKeys.start()
        refresh()
        if permission == .undecided, current?.needsEngine == true { requestPermission() }
    }

    func stop() {
        shortcuts.stop()
        engine = nil
        volumeKeys.stop()
    }

    /// Picks up changes macOS doesn't announce, such as access given in System Settings.
    func refresh() {
        permission = CapturePermission.status
        opensAtLogin = SMAppService.mainApp.status == .enabled
        problem = nil
        source.refresh()
    }

    func requestPermission() {
        CapturePermission.request { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
    }

    func setOpensAtLogin(_ on: Bool) {
        try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func select(_ device: OutputDevice) { source.select(device) }

    func setVolume(_ value: Double) {
        guard let current else { return }
        volume = Volume.clamp(value)
        if isMuted, volume > 0 { setMuted(false) }
        if current.hasVolume {
            source.setVolume(volume, of: current)
        } else {
            UserDefaults.standard.set(volume, forKey: Self.volumeKey(current))
            applyGain()
        }
    }

    func setMuted(_ muted: Bool) {
        guard let current else { return }
        isMuted = muted
        if current.hasVolume {
            source.setMuted(muted, of: current)
        } else {
            UserDefaults.standard.set(muted, forKey: Self.muteKey(current))
            applyGain()
        }
    }

    private static func volumeKey(_ device: OutputDevice) -> String { "volume.\(device.uid)" }
    private static func muteKey(_ device: OutputDevice) -> String { "muted.\(device.uid)" }
    private var gain: Float { isMuted ? 0 : Volume.gain(at: volume) }

    private func applyGain() { engine?.gain = gain }

    private func perform(_ action: Shortcuts.Action) {
        guard isControllable else { return }
        switch action {
        case .mute: setMuted(!isMuted)
        case .up, .down: setVolume(Volume.stepped(from: volume, up: action == .up))
        }
        onKeyPress()
    }

    private func update() {
        outputs = source.all.filter { $0.hasVolume || $0.needsEngine || $0.id == source.current?.id }
        let changed = current?.uid != source.current?.uid
        current = source.current
        if changed { problem = nil }
        guard let current else { engine = nil; return }
        if current.hasVolume {
            volume = source.volume(of: current)
            isMuted = source.isMuted(current)
        } else {
            volume = UserDefaults.standard.object(forKey: Self.volumeKey(current)) as? Double ?? 0.5
            isMuted = UserDefaults.standard.bool(forKey: Self.muteKey(current))
        }
        updateEngine(for: current)
    }

    private func updateEngine(for device: OutputDevice) {
        guard device.needsEngine, permission == .granted else { engine = nil; return }
        let rate = source.sampleRate(of: device)
        if let engine, engine.device == device.id, engineRate == rate { return applyGain() }
        guard problem == nil else { return }
        engine = nil
        do {
            engine = try VolumeEngine(device: device.id, uid: device.uid, gain: gain)
            engineRate = rate
            engine?.onFailure = { [weak self] failure in
                MainActor.assumeIsolated {
                    self?.engine = nil
                    self?.problem = "\(failure)"
                }
            }
        } catch {
            problem = "\(error)"
        }
    }
}
