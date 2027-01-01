import SwiftUI

/// Sets the colour of the speaker's light, and ties it to the equalizer preset in use.
struct LightSection: View {
    let model: SpeakerModel

    var body: some View {
        let color = model.light ?? .white
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Light") { EmptyView() }
            HStack(spacing: 20) {
                ColorWheel(color: color) { model.setLight($0) }.frame(width: 132, height: 132)
                VStack(alignment: .leading, spacing: 16) {
                    Text(caption).detailStyle().fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 10), count: 4), spacing: 10) {
                        ForEach(Self.swatches, id: \.name) { swatch in
                            Button {
                                Haptics.tap()
                                model.setLight(swatch.color)
                            } label: {
                                // Solid, because glass would shift the colour being chosen.
                                Circle()
                                    .fill(swatch.color.swiftUI)
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.black.opacity(color == swatch.color ? 0.75 : 0))
                                    }
                            }
                            .buttonStyle(.plain)
                            .help(swatch.name)
                            .accessibilityLabel(swatch.name)
                            .accessibilityAddTraits(color == swatch.color ? .isSelected : [])
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var caption: String {
        if let preset = model.activePreset { return "Saved with your \(preset.name) equalizer. They switch together." }
        guard let mode = model.soundMode, mode != .custom else { return "Changes the light on your speaker." }
        if model.light == nil { return "The speaker doesn't share this color. Pick one for \(mode.title)." }
        return "\(mode.title) has its own light."
    }

    private static let swatches: [(name: String, color: LightColor)] = [
        ("White", LightColor(red: 255, green: 255, blue: 255)), ("Amber", LightColor(red: 255, green: 120, blue: 20)),
        ("Red", LightColor(red: 255, green: 0, blue: 0)), ("Pink", LightColor(red: 255, green: 40, blue: 130)),
        ("Lime", LightColor(red: 0x77, green: 0xFF, blue: 0)), ("Cyan", LightColor(red: 0, green: 230, blue: 230)),
        ("Blue", LightColor(red: 0, green: 80, blue: 255)), ("Violet", LightColor(red: 90, green: 40, blue: 255)),
    ]
}

private struct ColorWheel: View {
    let color: LightColor
    let onPick: (LightColor) -> Void
    @ViewState private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            let radius = min(proxy.size.width, proxy.size.height) / 2
            let position = color.hueAndSaturation
            let angle = position.hue * 2 * .pi
            ZStack {
                Circle().fill(AngularGradient(
                    colors: (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }, center: .center))
                Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: radius))
                Circle()
                    .fill(color.swiftUI)
                    .strokeBorder(.white, lineWidth: 3)
                    .frame(width: isDragging ? 34 : 26, height: isDragging ? 34 : 26)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                    .offset(x: cos(angle) * position.saturation * radius, y: sin(angle) * position.saturation * radius)
            }
            .animation(.interactiveSpring, value: color)
            .animation(Theme.spring, value: isDragging)
            .contentShape(.circle)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isDragging { Haptics.tap() }
                    isDragging = true
                    let x = value.location.x - radius, y = value.location.y - radius
                    let turn = atan2(y, x) / (2 * .pi)
                    let picked = LightColor(hue: turn < 0 ? turn + 1 : turn, saturation: min(1, hypot(x, y) / radius))
                    // A tick for each twelfth of the wheel.
                    if Int(picked.hueAndSaturation.hue * 12) != Int(color.hueAndSaturation.hue * 12) { Haptics.step() }
                    onPick(picked)
                }
                .onEnded { _ in isDragging = false })
        }
        .accessibilityElement()
        .accessibilityLabel("Light color")
        .accessibilityValue("Hue \(Int(color.hueAndSaturation.hue * 360)) degrees")
        .accessibilityAdjustableAction { direction in
            let current = color.hueAndSaturation
            let step = direction == .increment ? 1.0 / 24 : -1.0 / 24
            let hue = current.hue + step
            onPick(LightColor(hue: hue - hue.rounded(.down), saturation: max(current.saturation, 0.5)))
        }
    }
}

extension LightColor {
    static let white = LightColor(red: 255, green: 255, blue: 255)
    var swiftUI: Color { Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }
}
