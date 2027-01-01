import SwiftUI

struct PanelView: View {
    let model: SpeakerModel
    /// The colour wheel takes the equalizer's place, which keeps the panel short.
    @ViewState private var isLightOpen: Bool
    @ViewState private var isVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: SpeakerModel, isLightOpen: Bool = false) {
        self.model = model
        _isLightOpen = ViewState(initialValue: isLightOpen)
    }

    private var motion: Animation? { reduceMotion ? nil : Theme.spring }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                SpeakerHero(mood: mood, color: model.light ?? .white, isAnimating: isVisible)
                Text(model.name).font(.system(size: 20, weight: .semibold))
                StatusLine(model: model)
            }
            if model.phase == .connected {
                Group {
                    if model.audio.isAvailable { OutputSection(model: model) }
                    SoundModeSection(model: model)
                    if isLightOpen, model.hasLight {
                        LightSection(model: model).transition(.opacity)
                    } else if model.equalizer != nil {
                        EqualizerSection(model: model).transition(.opacity)
                    }
                }
                .transition(.opacity)
            } else {
                HelpSection(model: model).transition(.opacity)
            }
        }
        .padding(18)
        .overlay(alignment: .top) { floatingControls.padding(14) }
        .frame(width: 340)
        .background { if model.phase == .connected, let light = model.light { Spill(color: light.swiftUI) } }
        .background(WindowVisibility(isVisible: $isVisible))
        .environment(\.colorScheme, .dark)
        .animation(motion, value: model.phase)
        .animation(motion, value: model.isEqualizerActive)
        .onChange(of: isVisible) { if isVisible { model.refresh() } }
    }

    private var mood: SpeakerHero.Mood {
        switch model.phase {
        case .starting, .connecting: .searching
        case .connected: model.audio.isPlaying ? .playing : .ready
        default: .idle
        }
    }

    private var floatingControls: some View {
        HStack {
            Menu {
                if let firmware = model.status?.firmware { Section("Firmware \(firmware)") {} }
                Button("Refresh") { Haptics.tap(); model.refresh() }.disabled(model.phase != .connected)
                Button("Quit X500 Control") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis").frame(width: 18, height: 18)
            }
            .menuIndicator(.hidden)
            .accessibilityLabel("More")
            Spacer()
            if model.phase == .connected, model.hasLight {
                Button {
                    Haptics.tap()
                    withAnimation(motion) { isLightOpen.toggle() }
                } label: {
                    Image(systemName: isLightOpen ? "slider.vertical.3" : "lightbulb.fill")
                        .foregroundStyle(isLightOpen ? .white : model.light?.swiftUI ?? .white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 18, height: 18)
                }
                .help(isLightOpen ? "Back to the equalizer" : "Light color")
                .accessibilityLabel(isLightOpen ? "Equalizer" : "Light color")
            }
        }
        .menuStyle(.button)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
    }
}

/// The speaker's light falling on the panel, which gives the glass something real to bend.
private struct Spill: View {
    let color: Color

    var body: some View {
        RadialGradient(
            colors: [color.opacity(0.14), color.opacity(0.05), color.opacity(0)],
            center: UnitPoint(x: 0.5, y: 0.12), startRadius: 0, endRadius: 430)
            .animation(.easeInOut(duration: 0.6), value: color)
            .accessibilityHidden(true)
    }
}

private struct StatusLine: View {
    let model: SpeakerModel

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).contentTransition(.opacity)
            if let battery {
                Text("·")
                Image(systemName: symbol(battery)).foregroundStyle(battery <= 20 && !model.isCharging ? Theme.warning : .secondary)
                Text("\(battery)%").monospacedDigit().contentTransition(.numericText())
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .animation(.easeInOut(duration: 0.3), value: text)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(battery.map { "\(text), battery \($0) percent\(model.isCharging ? ", charging" : "")" } ?? text)
    }

    private var battery: Int? {
        model.phase == .connected ? model.batteryLevel.map { $0 * 100 / SpeakerStatus.batterySteps } : nil
    }

    private func symbol(_ battery: Int) -> String {
        if model.isCharging { return "battery.100percent.bolt" }
        return switch battery {
        case ..<10: "battery.0percent"
        case ..<35: "battery.25percent"
        case ..<65: "battery.50percent"
        case ..<90: "battery.75percent"
        default: "battery.100percent"
        }
    }

    private var text: String {
        switch model.phase {
        case .starting, .connecting: "Connecting…"
        case .permissionDenied: "Bluetooth access needed"
        case .bluetoothOff: "Bluetooth is off"
        case .notPaired: "Not paired"
        case .disconnected: "Not connected"
        case .failed: "Couldn't connect"
        case .connected: model.audio.isPlaying ? "Playing" : "Connected"
        }
    }

    private var color: Color {
        switch model.phase {
        case .connected: .green
        case .starting, .connecting: .white
        case .permissionDenied, .failed: Theme.warning
        default: .gray
        }
    }
}

/// Volume, and a way to bring the Mac's sound here when it plays somewhere else.
private struct OutputSection: View {
    let model: SpeakerModel

    var body: some View {
        VStack(spacing: 12) {
            if !model.audio.isDefault {
                Button {
                    Haptics.tap()
                    model.makeDefaultOutput()
                } label: {
                    Label("Play sound here", systemImage: "hifispeaker.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
            if model.audio.isCallMode {
                Label("Call-quality audio: an app is using the speaker's microphone.", systemImage: "mic.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Slider(value: Binding(get: { model.audio.volume ?? 0 }, set: setVolume), in: 0...1) {
                Text("Volume")
            } minimumValueLabel: {
                Image(systemName: "speaker.fill")
            } maximumValueLabel: {
                Image(systemName: "speaker.wave.3.fill")
            }
            .labelsHidden()
            .tint(.white)
            .foregroundStyle(.secondary)
            .disabled(model.audio.volume == nil)
            .help("Volume \(Int(((model.audio.volume ?? 0) * 100).rounded()))%")
        }
    }

    private func setVolume(_ value: Double) {
        if Int(value * 10) != Int((model.audio.volume ?? 0) * 10) { Haptics.step() }
        model.setVolume(value)
    }
}

private struct HelpSection: View {
    let model: SpeakerModel

    var body: some View {
        VStack(spacing: 10) {
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            switch model.phase {
            case .permissionDenied:
                Button("Open Privacy Settings") { open("com.apple.preference.security?Privacy_Bluetooth") }
            case .bluetoothOff, .notPaired:
                Button("Open Bluetooth Settings") { open("com.apple.BluetoothSettings") }
            case .disconnected, .failed:
                Button(model.phase == .failed ? "Try Again" : "Connect") { Haptics.tap(); model.connect() }
            case .starting, .connecting, .connected:
                EmptyView()
            }
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
    }

    private var message: String {
        switch model.phase {
        case .starting, .connecting, .connected: "Looking for your speaker."
        case .permissionDenied: "Allow X500 Control to use Bluetooth so it can talk to your speaker."
        case .bluetoothOff: "Turn on Bluetooth to reach your speaker."
        case .notPaired: "Pair your Motion X500 with this Mac first."
        case .disconnected: "Turn on the speaker, then connect."
        case .failed: "The speaker is on but its controls didn't respond. The soundcore app on a phone may be using them."
        }
    }

    private func open(_ pane: String) {
        Haptics.tap()
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }
}
