import AppKit

/// Trackpad taps for every control. Macs without a Force Touch trackpad ignore them.
@MainActor
enum Haptics {
    /// A button or option was chosen.
    static func tap() { play(.generic) }
    /// A dragged control moved by one step.
    static func step() { play(.levelChange) }
    /// A dragged control lined up with an option or a natural stop.
    static func snap() { play(.alignment) }

    private static func play(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
