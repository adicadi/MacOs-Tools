import Foundation
import Observation

@MainActor @Observable
final class SpeakerModel {
    private(set) var phase = SpeakerLink.Phase.starting
    private(set) var name = "Motion X500"
    private(set) var status: SpeakerStatus?
    private(set) var batteryLevel: Int?
    private(set) var isCharging = false
    private(set) var soundMode: SoundMode?
    private(set) var audio = AudioOutput.State()

    /// The speaker's equalizer gains, or nil when its layout isn't one we can safely write.
    private(set) var equalizer: SpeakerEqualizer?
    /// The light the speaker reports. It belongs to the equalizer, whatever mode is on.
    private var equalizerLight: LightColor?
    /// Each sound mode has its own light, which the speaker never reports. These are the ones set
    /// here, by mode. A change made in the soundcore app can't be seen.
    private var modeLights: [String: LightColor] {
        didSet { if savesChanges { UserDefaults.standard.set(try? JSONEncoder().encode(modeLights), forKey: Self.modeLightsKey) } }
    }

    /// The light for what is on now, or nil when it isn't known.
    var light: LightColor? {
        guard let soundMode else { return nil }
        return soundMode == .custom ? equalizerLight : modeLights["\(soundMode)"]
    }
    var hasLight: Bool { equalizerLight != nil }
    var gains: [Double] { equalizer?.gains ?? Equalizer.flat }

    /// Lights chosen for the built-in presets, by name.
    private var builtInLights: [String: LightColor] {
        didSet { if savesChanges { UserDefaults.standard.set(try? JSONEncoder().encode(builtInLights), forKey: Self.lightsKey) } }
    }
    private(set) var customPresets: [EqualizerPreset] {
        didSet {
            guard savesChanges else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(customPresets), forKey: Self.presetsKey)
        }
    }

    private static let lightsKey = "equalizer.lights"
    private static let modeLightsKey = "mode.lights"
    private static let presetsKey = "equalizer.presets"
    @ObservationIgnored private var savesChanges = true
    @ObservationIgnored private let link = SpeakerLink()
    @ObservationIgnored private let output = AudioOutput()
    @ObservationIgnored private var refreshTimer: Timer?
    @ObservationIgnored private var settle: DispatchWorkItem?
    /// True while edits are on their way, so older replies don't make controls jump back.
    @ObservationIgnored private var isWriting = false

    init() {
        let lights = UserDefaults.standard.data(forKey: Self.lightsKey)
        builtInLights = lights.flatMap { try? JSONDecoder().decode([String: LightColor].self, from: $0) } ?? [:]
        let modes = UserDefaults.standard.data(forKey: Self.modeLightsKey)
        modeLights = modes.flatMap { try? JSONDecoder().decode([String: LightColor].self, from: $0) } ?? [:]
        let presets = UserDefaults.standard.data(forKey: Self.presetsKey)
        customPresets = presets.flatMap { try? JSONDecoder().decode([EqualizerPreset].self, from: $0) } ?? []
    }

    func start() {
        link.onPhase = { [weak self] phase in MainActor.assumeIsolated { self?.phaseChanged(phase) } }
        link.onPacket = { [weak self] packet in MainActor.assumeIsolated { self?.received(packet) } }
        link.onDevice = { [weak self] name, address in
            MainActor.assumeIsolated {
                self?.name = name
                self?.output.follow(bluetoothAddress: address)
            }
        }
        output.onChange = { [weak self] state in MainActor.assumeIsolated { self?.audio = state } }
        link.start()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stop() { link.stop() }
    func connect() { link.connect() }
    func makeDefaultOutput() { output.makeDefault() }

    func refresh() {
        link.request(.status)
        link.request(.charging)
        link.request(.light)
    }

    func setVolume(_ value: Double) {
        audio.volume = value
        output.setVolume(value)
    }

    func select(_ mode: SoundMode) {
        guard phase == .connected else { return }
        soundMode = mode
        write(.setSoundMode, [mode.rawValue])
    }

    func setLight(_ color: LightColor) {
        guard phase == .connected else { return }
        remember(color, for: activePreset)
        show(color)
    }

    /// The speaker gives a new colour to whatever is on: the equalizer or the current sound mode.
    private func show(_ color: LightColor) {
        guard let soundMode else { return }
        if soundMode == .custom { equalizerLight = color } else { modeLights["\(soundMode)"] = color }
        write(.setLight, color.bytes)
    }

    var presets: [EqualizerPreset] {
        Equalizer.builtIn.map { preset in
            var preset = preset
            preset.light = builtInLights[preset.name] ?? preset.light
            return preset
        } + customPresets
    }

    /// False while one of the speaker's own sound modes is in charge.
    var isEqualizerActive: Bool { soundMode == .custom }

    /// The preset the speaker is using now, if its equalizer matches one.
    var activePreset: EqualizerPreset? {
        isEqualizerActive ? presets.first { $0.gains == gains } : nil
    }

    /// Applies a preset's equalizer together with its light.
    func apply(_ preset: EqualizerPreset) {
        guard phase == .connected, equalizer != nil else { return }
        setGains(preset.gains)
        if let color = preset.light { show(color) }
    }

    /// Ties a light to a preset, so both come back together.
    private func remember(_ color: LightColor, for preset: EqualizerPreset?) {
        guard let preset else { return }
        if let index = customPresets.firstIndex(where: { $0.id == preset.id }) {
            customPresets[index].light = color
        } else {
            builtInLights[preset.name] = color
        }
    }

    func setGains(_ gains: [Double]) {
        guard phase == .connected, var edited = equalizer, gains.count == edited.gains.count else { return }
        edited.gains = gains
        equalizer = edited
        soundMode = .custom
        write(.setEqualizer, edited.writeBody)
    }

    /// Sends a change, then reads everything back once edits pause, so the controls always end
    /// on what the speaker really has.
    private func write(_ command: Command, _ body: [UInt8]) {
        isWriting = true
        link.request(command, body: body)
        settle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.isWriting = false
                self?.refresh()
            }
        }
        settle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func saveCurrentPreset() {
        let used = Set(customPresets.map(\.name))
        let number = (1...).first { !used.contains("Custom \($0)") }!
        customPresets.append(EqualizerPreset(name: "Custom \(number)", gains: gains, light: light))
    }

    func delete(_ preset: EqualizerPreset) { customPresets.removeAll { $0.id == preset.id } }

    private func phaseChanged(_ phase: SpeakerLink.Phase) {
        self.phase = phase
        if phase != .connected {
            status = nil
            batteryLevel = nil
            isCharging = false
            soundMode = nil
            equalizer = nil
            equalizerLight = nil
            settle?.cancel()
            isWriting = false
        }
    }

    private func received(_ packet: Packet) {
        switch packet.command {
        case .status:
            guard let status = SpeakerStatus(body: packet.body) else { return }
            self.status = status
            batteryLevel = status.batteryLevel
            guard !isWriting else { return }
            soundMode = status.soundMode
            equalizer = status.equalizer
        case .battery:
            if let level = packet.body.first { batteryLevel = min(Int(level), SpeakerStatus.batterySteps) }
        case .soundModeChanged:
            if let mode = packet.body.first.flatMap(SoundMode.init), !isWriting { soundMode = mode }
        case .light:
            if let color = LightColor(body: packet.body), !isWriting { equalizerLight = color }
        case .charging:
            if let flag = packet.body.first { isCharging = flag == 1 }
        default:
            break
        }
    }

    /// A model with fixed values for rendering previews. It never touches Bluetooth or audio.
    static func preview(
        phase: SpeakerLink.Phase, playing: Bool = true, battery: Int = 4, mode: SoundMode = .custom,
        light: LightColor = LightColor(red: 0x77, green: 0xFF, blue: 0),
        gains: [Double] = Equalizer.flat
    ) -> SpeakerModel {
        let model = SpeakerModel()
        model.savesChanges = false
        model.phase = phase
        model.builtInLights = [:]
        model.customPresets = []
        if phase == .connected {
            let bands = gains.flatMap { [UInt8(120 + $0 * 10), 7, 20] }
            let head = [9, 4, 0, 0, 1, 1, 1] + Array("4.0.7".utf8) + Array("TESTSERIAL000001".utf8)
            model.status = SpeakerStatus(body: head + [0, 0x31, 0, 0, 0, mode.rawValue] + bands + [0x7E, 0x0C, 1])
            model.batteryLevel = battery
            model.soundMode = mode
            model.equalizer = model.status?.equalizer
            model.equalizerLight = light
            model.modeLights = ["signature": light, "dynamic": light]
            model.audio = .init(isAvailable: true, isDefault: true, isPlaying: playing, volume: 0.42, sampleRate: 44100)
        }
        return model
    }
}
