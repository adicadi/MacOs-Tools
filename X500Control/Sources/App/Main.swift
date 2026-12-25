import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--render"), arguments.count > index + 1 {
            Previews.render(to: URL(fileURLWithPath: arguments[index + 1]))
        } else if arguments.contains("--check") {
            SelfCheck.run()
        } else {
            X500ControlApp.main()
        }
    }
}

struct X500ControlApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: delegate.model)
        } label: {
            Image(systemName: delegate.model.phase == .connected ? "hifispeaker.fill" : "hifispeaker")
                .accessibilityLabel("X500 Control")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = SpeakerModel()

    func applicationDidFinishLaunching(_ notification: Notification) { model.start() }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
}
