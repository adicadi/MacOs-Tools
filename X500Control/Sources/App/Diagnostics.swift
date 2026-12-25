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

/// `X500Control --icon <file>`: draws the app icon to a PNG.
@MainActor
enum AppIcon {
    static func render(to file: URL) {
        let renderer = ImageRenderer(content: artwork)
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? data.write(to: file)) != nil
        else {
            print("could not draw the icon")
            exit(1)
        }
    }

    private static var artwork: some View {
        SpeakerHero(mood: .playing, color: LightColor(red: 0, green: 170, blue: 255), isAnimating: false)
            .scaleEffect(2.6)
            .frame(width: 824, height: 824)
            .background(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
            .clipShape(.rect(cornerRadius: 186, style: .continuous))
            .frame(width: 1024, height: 1024)
    }
}
