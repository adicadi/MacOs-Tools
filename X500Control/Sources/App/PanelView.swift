import SwiftUI

struct PanelView: View {
    let model: SpeakerModel
    /// The colour wheel takes the equalizer's place, so the panel fits a MacBook Air's screen.
    @ViewState private var isLightOpen: Bool
    @ViewState private var isVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: SpeakerModel, isLightOpen: Bool = false) {
        self.model = model
        _isLightOpen = ViewState(initialValue: isLightOpen)
    }

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 5) {
                SpeakerHero(
                    mood: mood, color: model.light ?? LightColor(red: 255, green: 255, blue: 255),
                    isAnimating: isVisible)
                Text(model.name).font(.system(size: 17, weight: .semibold))
                StatusPill(phase: model.phase, isPlaying: model.audio.isPlaying)
            }
            if model.phase == .connected {
                VStack(spacing: 10) {
                    StatsRow(model: model)
                    if model.audio.isCallMode { callModeNotice }
                    if model.audio.isAvailable { VolumeCard(model: model) }
                    SoundModeCard(model: model)
                    if model.light != nil { LightCard(model: model, isOpen: $isLightOpen) }
                    if model.equalizer != nil, !isLightOpen {
                        EqualizerCard(model: model).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                HelpCard(model: model).transition(.opacity)
            }
            footer
        }
        .padding(14)
        .frame(width: 340)
        .foregroundStyle(.white)
        .background(Theme.background)
        .background(WindowVisibility(isVisible: $isVisible))
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : Theme.spring, value: model.phase)
        .animation(reduceMotion ? nil : Theme.spring, value: model.isEqualizerActive)
        .onChange(of: isVisible) { if isVisible { model.refresh() } }
    }

    private var mood: SpeakerHero.Mood {
        switch model.phase {
        case .starting, .connecting: .searching
        case .connected: model.audio.isPlaying ? .playing : .ready
        default: .idle
        }
    }

    private var callModeNotice: some View {
        Label("Call-quality audio: an app is using the speaker's microphone.", systemImage: "mic.fill")
            .font(.system(size: 11))
            .foregroundStyle(Theme.warning)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Card())
    }

    private var footer: some View {
        HStack {
            if let firmware = model.status?.firmware {
                Text("Firmware \(firmware)").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(PressableStyle())
                .keyboardShortcut("q")
        }
    }
}

private struct StatusPill: View {
    let phase: SpeakerLink.Phase
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).contentTransition(.opacity)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.secondaryText)
        .animation(.easeInOut(duration: 0.3), value: text)
        .accessibilityElement(children: .combine)
    }

    private var text: String {
        switch phase {
        case .starting, .connecting: "Connecting…"
        case .permissionDenied: "Bluetooth access needed"
        case .bluetoothOff: "Bluetooth is off"
        case .notPaired: "Not paired"
        case .disconnected: "Not connected"
        case .failed: "Couldn't connect"
        case .connected: isPlaying ? "Connected · Playing" : "Connected"
        }
    }

    private var color: Color {
        switch phase {
        case .connected: .green
        case .starting, .connecting: Color.white
        case .permissionDenied, .failed: Theme.warning
        default: .gray
        }
    }
}

private struct StatsRow: View {
    let model: SpeakerModel

    var body: some View {
        HStack(spacing: 10) {
            BatteryGauge(level: model.batteryLevel, isCharging: model.isCharging)
            VStack(alignment: .leading, spacing: 3) {
                Text("Sound output").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                if !model.audio.isAvailable {
                    Text("Not available").font(.system(size: 13, weight: .semibold))
                } else if model.audio.isDefault {
                    Text("This speaker").font(.system(size: 13, weight: .semibold))
                } else {
                    Button("Play here") { model.makeDefaultOutput() }.buttonStyle(PressableStyle(isProminent: true))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 40)
            .modifier(Card())
        }
    }
}

private struct BatteryGauge: View {
    let level: Int?
    let isCharging: Bool
    @ViewState private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var target: Double { Double(level ?? 0) / Double(SpeakerStatus.batterySteps) }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(target <= 0.2 ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(Theme.fill),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: isCharging ? "bolt.fill" : "battery.100percent")
                    .font(.system(size: 11, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(isCharging ? "Charging" : "Battery").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                Text(level == nil ? "–" : "\(Int(target * 100))%")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .contentTransition(.numericText())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 40)
        .modifier(Card())
        .onAppear { fill() }
        .onChange(of: level) { fill() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isCharging ? "Battery, charging" : "Battery")
        .accessibilityValue(level == nil ? "Unknown" : "\(Int(target * 100)) percent")
    }

    private func fill() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.75)) { shown = target }
    }
}

private struct VolumeCard: View {
    let model: SpeakerModel

    var body: some View {
        let volume = model.audio.volume ?? 0
        HStack(spacing: 10) {
            Image(systemName: "speaker.wave.3.fill", variableValue: volume)
                .font(.system(size: 13))
                .frame(width: 22)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(Theme.fill).frame(width: max(14, proxy.size.width * volume))
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    model.setVolume(min(max(value.location.x / proxy.size.width, 0), 1))
                })
            }
            .frame(height: 14)
            Text("\(Int((volume * 100).rounded()))%")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .contentTransition(.numericText())
                .frame(width: 34, alignment: .trailing)
        }
        .animation(.interactiveSpring, value: volume)
        .modifier(Card())
        .disabled(model.audio.volume == nil)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { volume }, set: { model.setVolume($0) }), in: 0...1) { Text("Volume") }
        }
    }
}

private struct HelpCard: View {
    let model: SpeakerModel

    var body: some View {
        VStack(spacing: 10) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            switch model.phase {
            case .permissionDenied:
                Button("Open Privacy Settings") { open("com.apple.preference.security?Privacy_Bluetooth") }
                    .buttonStyle(PressableStyle(isProminent: true))
            case .bluetoothOff, .notPaired:
                Button("Open Bluetooth Settings") { open("com.apple.BluetoothSettings") }
                    .buttonStyle(PressableStyle(isProminent: true))
            case .disconnected, .failed:
                Button(model.phase == .failed ? "Try Again" : "Connect") { model.connect() }
                    .buttonStyle(PressableStyle(isProminent: true))
            case .starting, .connecting, .connected:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(Card())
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
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }
}
