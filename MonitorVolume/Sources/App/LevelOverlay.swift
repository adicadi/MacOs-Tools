import SwiftUI

/// Shows the level briefly after a shortcut, like macOS does for outputs it controls.
@MainActor
final class LevelOverlay {
    private let model: VolumeModel
    private var panel: NSPanel?
    private var hideTimer: Timer?

    init(model: VolumeModel) { self.model = model }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: area.maxX - panel.frame.width - 12, y: area.maxY - 8))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hideTimer?.invalidate()
        hideTimer = .scheduledTimer(withTimeInterval: 1.4, repeats: false) { [weak panel] _ in
            MainActor.assumeIsolated { panel?.orderOut(nil) }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 290, height: 64), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: LevelView(model: model))
        return panel
    }
}

struct LevelView: View {
    let model: VolumeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(model.current?.name ?? "").font(.system(size: 12, weight: .semibold)).lineLimit(1)
            HStack(spacing: 10) {
                Image(systemName: model.symbol).font(.system(size: 13)).frame(width: 20)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.primary).frame(width: proxy.size.width * (model.isMuted ? 0 : model.volume))
                    }
                }
                .frame(height: 5)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 282, height: 56)
        .liquidGlass(.regular, solid: Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 20, style: .continuous))
        .frame(width: 290, height: 64)
    }
}
