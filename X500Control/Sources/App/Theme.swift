import SwiftUI

/// The macOS 27 SDK turns `@State` into a macro whose plugin ships only with full Xcode.
/// This names the original property wrapper so the app builds with the Command Line Tools.
typealias ViewState = SwiftUI.State

enum Theme {
    /// Selected and filled controls. The speaker's light is the only colour in the panel.
    static let fill = Color(white: 0.95)
    static let warning = Color(red: 1.0, green: 0.74, blue: 0.35)
    static let background = LinearGradient(
        colors: [Color(red: 0.125, green: 0.125, blue: 0.135), Color(red: 0.07, green: 0.07, blue: 0.078)],
        startPoint: .top, endPoint: .bottom)
    static let secondaryText = Color.white.opacity(0.66)
    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.72)
}

struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(.white.opacity(0.055), in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.07)))
    }
}

struct PressableStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .foregroundStyle(isProminent ? Color.black : .white)
            .background(isProminent ? AnyShapeStyle(Theme.fill) : AnyShapeStyle(.white.opacity(0.07)), in: .capsule)
            .glassEffect(isProminent ? .identity : .regular.interactive(), in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(Theme.spring, value: configuration.isPressed)
    }
}

/// Reports whether the hosting window is actually on screen, so animations can stop when it isn't.
struct WindowVisibility: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> Probe {
        let view = Probe()
        view.onChange = { visible in isVisible = visible }
        return view
    }

    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        var onChange: (Bool) -> Void = { _ in }
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = window.map { window in
                NotificationCenter.default.addObserver(
                    forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
                ) { [weak self] _ in self?.report() }
            }
            report()
        }

        private func report() {
            let visible = window?.occlusionState.contains(.visible) ?? false
            DispatchQueue.main.async { [weak self] in self?.onChange(visible) }
        }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
}
