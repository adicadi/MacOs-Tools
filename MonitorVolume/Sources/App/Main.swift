import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        func value(after flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        if let path = value(after: "--icon") {
            AppIcon.render(to: URL(fileURLWithPath: path))
        } else if let path = value(after: "--check") {
            DelayCheck.run(device: value(after: "--device"), report: URL(fileURLWithPath: path))
        } else if let path = value(after: "--snapshot") {
            Snapshot.run(folder: URL(fileURLWithPath: path))
        } else {
            MonitorVolumeApp.main()
        }
    }
}

struct MonitorVolumeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: delegate.model)
        } label: {
            Image(nsImage: LevelIcon.image(volume: delegate.model.volume, isMuted: delegate.model.isMuted))
                .accessibilityLabel(delegate.model.isMuted ? "Volume muted" : "Volume \(Int((delegate.model.volume * 100).rounded())) percent")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = VolumeModel()
    private lazy var overlay = LevelOverlay(model: model)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would each capture and mute the other's sound.
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if copies.contains(where: { $0 != .current }) { exit(0) }
        model.onKeyPress = { [weak self] in self?.overlay.show() }
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }
}
