import SwiftUI

struct PanelView: View {
    let model: VolumeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if model.needsPermission {
                SetupCard(
                    text: model.permission == .denied
                        ? "Turn on Monitor Volume under System Audio Recording, then open this panel again."
                        : "macOS needs your permission to pass the monitor's sound through this app. Nothing is recorded or saved.",
                    button: model.permission == .denied ? "Open Privacy Settings" : "Allow"
                ) {
                    if model.permission == .denied { openPrivacy("Privacy_ScreenCapture") } else { model.requestPermission() }
                }
            } else if let problem = model.problem {
                SetupCard(text: "The monitor's sound was left unchanged. \(problem).", button: "Try Again") { model.refresh() }
            } else {
                VolumeSlider(model: model)
            }
            if model.outputs.count > 1 { outputs }
            if model.hasShortcuts, model.isControllable {
                Text(Shortcuts.summary).font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }
        .padding(18)
        .frame(width: 320)
        .onAppear { model.refresh() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: model.current?.symbol ?? "speaker.slash").font(.system(size: 18)).frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.current?.name ?? "No sound output").font(.system(size: 15, weight: .semibold)).lineLimit(1)
                if model.isControllable {
                    Text(model.isMuted ? "Muted" : "\(Int((model.volume * 100).rounded()))%")
                        .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Spacer()
            Menu {
                Toggle("Open at Login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
                Button("Quit Monitor Volume") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis").frame(width: 16, height: 16)
            }
            .menuIndicator(.hidden)
            .menuStyle(.button)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("More")
        }
    }

    private var outputs: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Play sound on").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            LiquidPicker(
                model.outputs, selection: model.current?.id, columns: 1, rowHeight: 34, radius: 10, tint: .accentColor,
                onSelect: model.select
            ) { device in
                HStack(spacing: 10) {
                    Image(systemName: device.symbol).frame(width: 20)
                    Text(device.name).lineLimit(1)
                    Spacer()
                }
                .font(.system(size: 13))
                .padding(.horizontal, 10)
            }
        }
    }

    private func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }
}

private struct VolumeSlider: View {
    let model: VolumeModel

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                model.setMuted(!model.isMuted)
            } label: {
                Image(systemName: model.symbol).contentTransition(.symbolEffect(.replace)).frame(width: 22, height: 22)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .help(model.isMuted ? "Unmute" : "Mute")
            .accessibilityLabel(model.isMuted ? "Unmute" : "Mute")
            Slider(value: Binding(get: { model.volume }, set: setVolume), in: 0...1) { Text("Volume") }
                .labelsHidden()
                .opacity(model.isMuted ? 0.5 : 1)
        }
        .disabled(!model.isControllable)
    }

    private func setVolume(_ value: Double) {
        if Int(value * 10) != Int(model.volume * 10) { Haptics.step() }
        model.setVolume(value)
    }
}

private struct SetupCard: View {
    let text: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button { Haptics.tap(); action() } label: { Text(button).frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
        }
    }
}
