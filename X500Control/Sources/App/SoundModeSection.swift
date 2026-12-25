import SwiftUI

struct SoundModeSection: View {
    let model: SpeakerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Sound mode") {
                Text(model.soundMode?.detail ?? "Unknown").detailStyle().contentTransition(.opacity)
            }
            LiquidPicker(
                SoundMode.selectable, selection: model.soundMode?.id, columns: SoundMode.selectable.count,
                rowHeight: 30, radius: 15, tint: model.light?.swiftUI ?? .white, onSelect: { model.select($0) }
            ) { mode in
                Text(mode.title)
                    .font(.system(size: 12, weight: .medium))
                    .help(mode.detail)
                    .accessibilityLabel(mode.detail)
            }
        }
        .animation(reduceMotion ? nil : Theme.spring, value: model.soundMode)
    }
}
