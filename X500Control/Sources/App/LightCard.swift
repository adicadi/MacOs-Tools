import SwiftUI

/// Sets the colour of the speaker's light, and ties it to the equalizer preset in use.
struct LightCard: View {
    let model: SpeakerModel
    @Binding var isOpen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = model.light ?? LightColor(red: 255, green: 255, blue: 255)
        VStack(spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : Theme.spring) { isOpen.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text("Light").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Circle().fill(color.swiftUI).frame(width: 14, height: 14)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.secondaryText)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Light color")
            .accessibilityHint(isOpen ? "Hides the color wheel" : "Shows the color wheel")
            if isOpen {
                HStack(spacing: 16) {
                    ColorWheel(color: color) { model.setLight($0) }.frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(caption).fixedSize(horizontal: false, vertical: true)
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 10), count: 4), spacing: 10) {
                            ForEach(Self.swatches, id: \.name) { swatch in
                                Button { model.setLight(swatch.color) } label: {
                                    Circle().fill(swatch.color.swiftUI)
                                        .frame(width: 20, height: 20)
                                        .overlay(Circle().inset(by: -3).strokeBorder(.white.opacity(color == swatch.color ? 1 : 0), lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                                .help(swatch.name)
                                .accessibilityLabel(swatch.name)
                            }
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.scale(scale: 0.9, anchor: .top).combined(with: .opacity))
            }
        }
        .modifier(Card())
    }

    private var caption: String {
        if let preset = model.activePreset { return "Saved with your \(preset.name) equalizer. They switch together." }
        return "Changes the light on your speaker."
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
                Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                Circle()
                    .fill(color.swiftUI)
                    .strokeBorder(.white, lineWidth: 2.5)
                    .frame(width: 20, height: 20)
                    .shadow(color: .black.opacity(0.5), radius: 3)
                    .scaleEffect(isDragging ? 1.25 : 1)
                    .offset(x: cos(angle) * position.saturation * radius, y: sin(angle) * position.saturation * radius)
            }
            .animation(.interactiveSpring, value: color)
            .animation(Theme.spring, value: isDragging)
            .contentShape(.circle)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    isDragging = true
                    let x = value.location.x - radius, y = value.location.y - radius
                    let turn = atan2(y, x) / (2 * .pi)
                    onPick(LightColor(hue: turn < 0 ? turn + 1 : turn, saturation: min(1, hypot(x, y) / radius)))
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
    var swiftUI: Color { Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }
}
