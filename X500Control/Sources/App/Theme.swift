import SwiftUI

/// The macOS 27 SDK turns `@State` into a macro whose plugin ships only with full Xcode.
/// This names the original property wrapper so the app builds with the Command Line Tools.
typealias ViewState = SwiftUI.State

enum Theme {
    static let warning = Color.orange
    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.72)
}

/// A section's title, with its current value or action on the right.
struct SectionHeader<Trailing: View>: View {
    private let title: String
    private let trailing: Trailing

    init(_ title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Spacer()
            trailing
        }
        .frame(height: 22)
    }
}

/// Native Liquid Glass, or a plain solid shape when Reduce Transparency is on. The system would
/// otherwise draw dark opaque glass, which hides what is under it.
private struct LiquidGlass<Outline: InsettableShape>: ViewModifier {
    let glass: Glass
    let solid: Color
    let outline: Outline
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(solid, in: outline)
        } else {
            content.glassEffect(glass, in: outline)
        }
    }
}

extension View {
    func liquidGlass(_ glass: Glass, solid: Color, in outline: some InsettableShape) -> some View {
        modifier(LiquidGlass(glass: glass, solid: solid, outline: outline))
    }

    func detailStyle() -> some View { font(.system(size: 11)).foregroundStyle(.secondary) }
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
            // The speaker is dark and its light needs a dark room, so the panel's glass stays dark too.
            window?.appearance = NSAppearance(named: .darkAqua)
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
