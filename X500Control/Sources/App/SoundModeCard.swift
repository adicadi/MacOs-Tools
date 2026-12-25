import SwiftUI

struct SoundModeCard: View {
    let model: SpeakerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Sound mode").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(model.soundMode?.detail ?? "Unknown")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
                    .contentTransition(.opacity)
            }
            LiquidPicker(
                SoundMode.selectable, selection: model.soundMode?.id, columns: SoundMode.selectable.count,
                rowHeight: 28, radius: 14, tint: model.light?.swiftUI ?? .white, onSelect: { model.select($0) }
            ) { mode, _ in
                Text(mode.title)
                    .font(.system(size: 11, weight: .semibold))
                    .help(mode.detail)
                    .accessibilityLabel(mode.detail)
            }
        }
        .modifier(Card())
        .animation(reduceMotion ? nil : Theme.spring, value: model.soundMode)
    }
}
