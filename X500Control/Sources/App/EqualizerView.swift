import SwiftUI

/// Nine gains that SwiftUI can interpolate, so the curve morphs between presets.
struct AnimatableGains: VectorArithmetic {
    var values: [Double]

    static var zero: AnimatableGains { AnimatableGains(values: Equalizer.flat) }
    static func + (a: Self, b: Self) -> Self { Self(values: zip(a.values, b.values).map(+)) }
    static func - (a: Self, b: Self) -> Self { Self(values: zip(a.values, b.values).map(-)) }
    mutating func scale(by factor: Double) { values = values.map { $0 * factor } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}

enum CurveLayout {
    static let inset = 12.0

    static func point(_ index: Int, _ gain: Double, in size: CGSize) -> CGPoint {
        let span = size.width - inset * 2
        let half = size.height / 2 - inset
        return CGPoint(
            x: inset + span * Double(index) / Double(Equalizer.bands.count - 1),
            y: size.height / 2 - half * gain / Equalizer.range.upperBound)
    }

    static func gain(atY y: Double, in size: CGSize) -> Double {
        Equalizer.snap((size.height / 2 - y) / (size.height / 2 - inset) * Equalizer.range.upperBound)
    }

    static func band(atX x: Double, in size: CGSize) -> Int {
        let position = (x - inset) / (size.width - inset * 2) * Double(Equalizer.bands.count - 1)
        return min(max(Int(position.rounded()), 0), Equalizer.bands.count - 1)
    }
}

struct CurveShape: Shape {
    var gains: AnimatableGains
    var isFilled = false

    var animatableData: AnimatableGains {
        get { gains }
        set { gains = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let points = gains.values.enumerated().map { CurveLayout.point($0.offset, $0.element, in: rect.size) }
        guard let first = points.first, let last = points.last else { return Path() }
        var path = Path()
        path.move(to: first)
        for (from, to) in zip(points, points.dropFirst()) {
            // Horizontal control points keep the curve from overshooting the bands.
            let middle = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
        }
        if isFilled {
            path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
            path.addLine(to: CGPoint(x: first.x, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// The curve shows only while the speaker uses it. A sound mode replaces it, so the section folds
/// down to the presets, which bring it back.
struct EqualizerSection: View {
    let model: SpeakerModel
    @ViewState private var activeBand: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var motion: Animation? { reduceMotion ? nil : Theme.spring }

    var body: some View {
        let accent = model.light?.swiftUI ?? .white
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Equalizer") {
                if let activeBand {
                    Text("\(Equalizer.label(for: Equalizer.bands[activeBand])) Hz  \(model.gains[activeBand], format: .number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))) dB")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .contentTransition(.numericText())
                        .transition(.opacity)
                } else {
                    if !model.isEqualizerActive { Text("Off").detailStyle().transition(.opacity) }
                    unsavedAction
                }
            }
            if model.isEqualizerActive {
                editor(accent)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: accent)
                    .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            }
            presets
        }
    }

    private func editor(_ accent: Color) -> some View {
        VStack(spacing: 2) {
            GeometryReader { proxy in
                let size = proxy.size
                let gains = AnimatableGains(values: model.gains)
                ZStack {
                    grid(size)
                    CurveShape(gains: gains, isFilled: true)
                        .fill(LinearGradient(colors: [accent.opacity(0.22), accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                    CurveShape(gains: gains)
                        .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    GlassEffectContainer(spacing: 0) {
                        ZStack {
                            ForEach(Equalizer.bands.indices, id: \.self) { index in
                                let isActive = activeBand == index
                                // White at rest and glass while held, like the system's slider.
                                Circle()
                                    .fill(.white.opacity(isActive ? 0 : 1))
                                    .frame(width: isActive ? 26 : 11, height: isActive ? 26 : 11)
                                    .liquidGlass(isActive ? .clear : .identity, solid: .white, in: .circle)
                                    .position(CurveLayout.point(index, model.gains[index], in: size))
                            }
                        }
                    }
                }
                .contentShape(.rect)
                .gesture(drag(in: size))
            }
            .frame(height: 96)
            GeometryReader { proxy in
                ForEach(Equalizer.bands.indices, id: \.self) { index in
                    Text(Equalizer.label(for: Equalizer.bands[index]))
                        .fixedSize()
                        .position(x: CurveLayout.point(index, 0, in: proxy.size).x, y: proxy.size.height / 2)
                }
            }
            .frame(height: 12)
            .font(.system(size: 9).monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .accessibilityRepresentation {
            VStack {
                ForEach(Equalizer.bands.indices, id: \.self) { index in
                    Slider(value: Binding(get: { model.gains[index] }, set: { set($0, band: index) }), in: Equalizer.range, step: Equalizer.step) {
                        Text("\(Equalizer.label(for: Equalizer.bands[index])) hertz")
                    }
                }
            }
        }
    }

    private func grid(_ size: CGSize) -> some View {
        Path { path in
            for gain in [-6.0, -3, 0, 3, 6] {
                let y = CurveLayout.point(0, gain, in: size).y
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
        }
        .stroke(.quaternary, lineWidth: 1)
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let band = activeBand ?? CurveLayout.band(atX: value.startLocation.x, in: size)
                let gain = CurveLayout.gain(atY: value.location.y, in: size)
                withAnimation(motion) {
                    activeBand = band
                    set(gain, band: band)
                }
            }
            .onEnded { _ in withAnimation(motion) { activeBand = nil } }
    }

    private func set(_ gain: Double, band: Int) {
        guard model.gains[band] != gain else { return }
        var gains = model.gains
        gains[band] = gain
        if gain == 0 { Haptics.snap() } else { Haptics.step() }
        model.setGains(gains)
    }

    private var presets: some View {
        LiquidPicker(
            model.presets, selection: model.activePreset?.id, columns: 5, rowHeight: 36, radius: 12,
            tint: model.light?.swiftUI ?? .white,
            onSelect: { preset in withAnimation(motion) { model.apply(preset) } }
        ) { preset in
            VStack(spacing: 4) {
                Circle().fill((preset.light?.swiftUI ?? .gray)).frame(width: 8, height: 8)
                Text(preset.name)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 3)
            }
            .contextMenu {
                if model.customPresets.contains(preset) {
                    Button("Delete", role: .destructive) { Haptics.tap(); withAnimation(motion) { model.delete(preset) } }
                }
            }
        }
    }

    /// Edits that match no preset can be saved, or picked up again after a sound mode.
    @ViewBuilder private var unsavedAction: some View {
        if !model.presets.contains(where: { $0.gains == model.gains }) {
            Group {
                if model.isEqualizerActive {
                    Button { Haptics.tap(); withAnimation(motion) { model.saveCurrentPreset() } } label: {
                        Label("Save", systemImage: "plus")
                    }
                } else {
                    Button("Last used") { Haptics.tap(); withAnimation(motion) { model.setGains(model.gains) } }
                }
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .transition(.scale.combined(with: .opacity))
        }
    }
}
