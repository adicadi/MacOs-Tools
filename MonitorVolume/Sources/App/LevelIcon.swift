import AppKit

/// The menu bar icon: a speaker inside a ring that fills clockwise with the volume.
enum LevelIcon {
    private static let size: CGFloat = 19
    private static let line: CGFloat = 2

    static func image(volume: Double, isMuted: Bool) -> NSImage {
        let level = isMuted ? 0 : Volume.clamp(volume)
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { bounds in
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            let radius = (size - line) / 2 - 0.25
            func arc(_ fraction: Double, alpha: CGFloat) {
                let path = NSBezierPath()
                path.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * fraction, clockwise: true)
                path.lineWidth = line
                path.lineCapStyle = fraction < 1 ? .round : .butt
                NSColor.black.withAlphaComponent(alpha).setStroke()
                path.stroke()
            }
            arc(0.9999, alpha: 0.28)
            if level > 0 { arc(min(level, 0.9999), alpha: 1) }
            let name = level == 0 ? "speaker.slash.fill" : "speaker.fill"
            let style = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
            if let speaker = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(style) {
                speaker.draw(at: NSPoint(x: center.x - speaker.size.width / 2, y: center.y - speaker.size.height / 2),
                             from: .zero, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        // macOS colours template images to suit the menu bar.
        image.isTemplate = true
        return image
    }
}
