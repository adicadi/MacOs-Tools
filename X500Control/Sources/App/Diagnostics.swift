import SwiftUI

/// `X500Control --check`: connects through the app's real code path, prints what it read, and exits.
@MainActor
enum SelfCheck {
    static func run() {
        let model = SpeakerModel()
        let started = Date()
        model.start()
        while Date().timeIntervalSince(started) < 25 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            if let status = model.status, model.light != nil, model.audio.isAvailable {
                RunLoop.main.run(until: Date().addingTimeInterval(0.5))
                print("connected in \(String(format: "%.1f", Date().timeIntervalSince(started)))s to \(model.name)")
                print("battery \(model.batteryLevel ?? -1)/\(SpeakerStatus.batterySteps), charging \(model.isCharging), firmware \(status.firmware), volume step \(status.volumeStep), sound mode \(model.soundMode.map { "\($0)" } ?? "unknown")")
                print("light \(model.light.map { "\($0.bytes)" } ?? "unknown"), equalizer \(model.equalizer.map { "\($0.gains)" } ?? "unknown")")
                print("audio \(model.audio)")
                model.stop()
                exit(0)
            }
        }
        print("no status received, phase \(model.phase)")
        model.stop()
        exit(1)
    }
}

/// `X500Control --render <folder>`: draws each state to a PNG, plus the app icon.
@MainActor
enum Previews {
    static func render(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for preset in Equalizer.builtIn where ["Warm", "Clear"].contains(preset.name) {
            save(PanelView(model: .preview(phase: .connected, light: preset.light!, gains: preset.gains)), preset.name.lowercased(), folder)
        }
        save(PanelView(model: .preview(phase: .connected), isLightOpen: true), "light-open", folder)
        save(PanelView(model: .preview(phase: .connected, playing: false, battery: 1, mode: .dynamic, gains: [6, 3, -6, 6, 0.5, -3, 2, -1, 4])), "low-battery", folder)
        save(PanelView(model: .preview(phase: .connected, mode: .signature, gains: Equalizer.builtIn[2].gains)), "signature", folder)
        save(PanelView(model: .preview(phase: .connecting)), "connecting", folder)
        save(PanelView(model: .preview(phase: .failed)), "failed", folder)
        save(AppIcon(), "icon", folder, scale: 1)
    }

    private static func save(_ view: some View, _ name: String, _ folder: URL, scale: CGFloat = 2) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { print("could not render \(name)"); return }
        try? data.write(to: folder.appendingPathComponent("\(name).png"))
    }
}

private struct AppIcon: View {
    var body: some View {
        SpeakerHero(mood: .playing, color: LightColor(red: 0, green: 170, blue: 255), isAnimating: false)
            .scaleEffect(2.6)
            .frame(width: 824, height: 824)
            .background(Theme.background)
            .clipShape(.rect(cornerRadius: 186, style: .continuous))
            .frame(width: 1024, height: 1024)
    }
}
