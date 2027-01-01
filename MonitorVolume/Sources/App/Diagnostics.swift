import CoreAudio
import SwiftUI

/// `MonitorVolume --check <report> [--device <uid>]`: runs the real engine on an output for 8 seconds
/// at a gain of 0.25 and writes what it measured. Another app must play sound to that output meanwhile.
@MainActor
enum DelayCheck {
    static func run(device wanted: String?, report: URL) {
        var lines: [String] = []
        func finish(_ line: String, _ code: Int32) -> Never {
            lines.append(line)
            try? lines.joined(separator: "\n").appending("\n").write(to: report, atomically: true, encoding: .utf8)
            exit(code)
        }
        if CapturePermission.status == .undecided {
            var answered = false
            CapturePermission.request { answered = true }
            let deadline = Date().addingTimeInterval(45)
            while !answered, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        }
        guard CapturePermission.status == .granted else { finish("permission: \(CapturePermission.status)", 2) }
        let outputs = Outputs()
        outputs.start()
        guard let device = outputs.all.first(where: { $0.uid == wanted }) ?? (wanted == nil ? outputs.current : nil)
        else { finish("output not found", 3) }
        lines.append("output: \(device.name), needs engine: \(device.needsEngine), \(outputs.sampleRate(of: device)) Hz")
        do {
            let engine = try VolumeEngine(device: device.id, uid: device.uid, gain: 0.25)
            RunLoop.main.run(until: Date().addingTimeInterval(8))
            let result = engine.measurements
            lines.append("buffers: \(result.buffers), input peak: \(result.inputPeak), output peak: \(result.outputPeak)")
            finish(String(format: "delay: %.1f ms average, %.1f ms longest", result.delay, result.longestDelay), result.buffers > 0 ? 0 : 4)
        } catch {
            finish("\(error)", 5)
        }
    }
}

/// `MonitorVolume --snapshot <folder>`: draws the panel and the level overlay, with live values, to PNGs.
@MainActor
enum Snapshot {
    static func run(folder: URL) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let model = VolumeModel()
        model.start()
        save(PanelView(model: model).background(Color(nsColor: .windowBackgroundColor)), to: folder.appending(path: "panel.png"))
        save(LevelView(model: model).padding(12).background(.gray), to: folder.appending(path: "level.png"))
        save(icons, to: folder.appending(path: "icons.png"))
        model.stop()
        exit(0)
    }

    private static var icons: some View {
        VStack(spacing: 0) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                HStack(spacing: 14) {
                    ForEach([0, 0.06, 0.25, 0.5, 0.75, 1], id: \.self) { Image(nsImage: LevelIcon.image(volume: $0, isMuted: false)) }
                    Image(nsImage: LevelIcon.image(volume: 0.5, isMuted: true))
                }
                .foregroundStyle(scheme == .dark ? .white : .black)
                .padding(8)
                .background(scheme == .dark ? .black : .white)
            }
        }
    }

    private static func save(_ view: some View, to file: URL) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        if let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: file)
        }
        window.close()
    }
}

/// `MonitorVolume --icon <file>`: draws the app icon to a PNG.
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
        ZStack {
            LinearGradient(colors: [Color(red: 0.25, green: 0.55, blue: 1), Color(red: 0.1, green: 0.25, blue: 0.8)], startPoint: .top, endPoint: .bottom)
            Image(systemName: "display").font(.system(size: 520, weight: .light)).foregroundStyle(.white)
            Image(systemName: "speaker.wave.2.fill").font(.system(size: 190)).foregroundStyle(.white).offset(y: -50)
        }
        .frame(width: 824, height: 824)
        .clipShape(.rect(cornerRadius: 186, style: .continuous))
        .frame(width: 1024, height: 1024)
    }
}
