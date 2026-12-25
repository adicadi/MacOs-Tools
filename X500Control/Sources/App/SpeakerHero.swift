import SwiftUI

/// The Motion X500, lit through its own light cover in the speaker's real colour.
struct SpeakerHero: View {
    enum Mood { case idle, searching, ready, playing }

    static let size = CGSize(width: 312, height: 226)

    let mood: Mood
    let color: LightColor
    let isAnimating: Bool

    @ViewState private var tilt = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Stage().equatable()
            speaker
                .rotation3DEffect(.degrees(tilt.width * 7), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .rotation3DEffect(.degrees(-tilt.height * 5), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(.rect)
        .onContinuousHover { phase in
            guard !reduceMotion else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                switch phase {
                case .active(let point):
                    tilt = CGSize(width: point.x / Self.size.width * 2 - 1, height: point.y / Self.size.height * 2 - 1)
                case .ended:
                    tilt = .zero
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var speaker: some View {
        let breathes = isAnimating && !reduceMotion && (mood == .playing || mood == .searching)
        return Photo.image
            .resizable()
            .interpolation(.high)
            .overlay {
                TimelineView(.animation(minimumInterval: 1 / 24, paused: !breathes)) { timeline in
                    LightCover(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
                        .equatable()
                        .opacity(breathes ? Self.breath(timeline.date.timeIntervalSinceReferenceDate) : 1)
                }
                .opacity(level)
            }
            .frame(width: Photo.size.width * Photo.scale, height: Photo.size.height * Photo.scale)
            .brightness(mood == .idle ? -0.08 : 0)
            .saturation(mood == .idle ? 0 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: color)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: mood)
    }

    private var level: Double {
        switch mood {
        case .idle: 0
        case .searching: 0.6
        case .ready: 0.7
        case .playing: 1
        }
    }

    /// The whole light swells and settles together, like slow breathing.
    private static func breath(_ time: Double) -> Double {
        0.84 + 0.16 * sin(time * 2 * .pi / 3.4)
    }
}

/// The product photo, and where its light cover sits, in photo pixels.
private enum Photo {
    static let size = CGSize(width: 620, height: 680)
    static let scale = 0.312
    static let cover = CGRect(x: 215, y: 103, width: 186, height: 136)

    static let image: Image = {
        guard let url = Bundle.main.url(forResource: "speaker", withExtension: "png"), let photo = NSImage(contentsOf: url)
        else { return Image(systemName: "hifispeaker.fill") }
        return Image(nsImage: photo)
    }()
}

/// A plain studio backdrop: a soft pool of light behind the speaker and its shadow on the floor.
private struct Stage: View, Equatable {
    var body: some View {
        Canvas { context, size in
            func pool(_ center: CGPoint, _ width: Double, _ height: Double, _ colors: [Color]) {
                var layer = context
                layer.translateBy(x: center.x, y: center.y)
                layer.scaleBy(x: width, y: height)
                layer.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(
                    Gradient(colors: colors), center: .zero, startRadius: 0, endRadius: 1))
            }
            pool(CGPoint(x: size.width / 2, y: size.height * 0.5), size.width * 0.5, size.height * 0.5,
                 [.white.opacity(0.17), .white.opacity(0.07), .clear])
            let floor = size.height / 2 + Photo.size.height * Photo.scale / 2 - 3
            pool(CGPoint(x: size.width / 2, y: floor), 108, 11, [.black.opacity(0.55), .black.opacity(0.3), .clear])
            pool(CGPoint(x: size.width / 2, y: floor - 1), 86, 5, [.black.opacity(0.85), .black.opacity(0.5), .clear])
        }
    }
}

/// Light shining through the perforated cover. Animatable, so colours cross-fade.
private struct LightCover: View, Animatable, Equatable {
    var red, green, blue: Double

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(red, .init(green, blue)) }
        set { (red, green, blue) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    /// Holes in rings on a unit disc. The photo's perspective squashes the disc into an ellipse.
    private static let holes: Path = {
        var path = Path()
        for (index, radius) in stride(from: 0.36, through: 0.84, by: 0.08).enumerated() {
            let count = Int(2 * .pi * radius / 0.088)
            for hole in 0..<count {
                let angle = 2 * .pi * (Double(hole) + (index.isMultiple(of: 2) ? 0 : 0.5)) / Double(count)
                path.addEllipse(in: CGRect(x: cos(angle) * radius - 0.027, y: sin(angle) * radius - 0.027, width: 0.054, height: 0.054))
            }
        }
        return path
    }()

    var body: some View {
        let disc = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
        let color = Color(red: red, green: green, blue: blue)
        let hot = Color(red: red + (1 - red) * 0.6, green: green + (1 - green) * 0.6, blue: blue + (1 - blue) * 0.6)
        ZStack {
            // Tint the metal, keeping the photo's own shading and holes.
            cover { $0.fill(disc, with: ring(color, [0, 0.55, 0.95, 0.9, 0.5, 0.12])) }.blendMode(.multiply)
            cover { $0.fill(disc, with: ring(color, [0, 0.2, 0.5, 0.45, 0.2, 0])) }.blendMode(.plusLighter)
            cover { $0.fill(Self.holes, with: ring(hot, [0, 0.5, 0.95, 0.85, 0.35, 0.1])) }
        }
    }

    /// Opacities from the centre of the cover to its rim.
    private func ring(_ color: Color, _ opacities: [Double]) -> GraphicsContext.Shading {
        let locations = [0.24, 0.36, 0.54, 0.7, 0.86, 1]
        return .radialGradient(
            Gradient(stops: zip(opacities, locations).map { .init(color: color.opacity($0), location: $1) }),
            center: .zero, startRadius: 0, endRadius: 1)
    }

    private func cover(_ draw: @escaping (GraphicsContext) -> Void) -> some View {
        Canvas { context, size in
            let unit = size.width / Photo.size.width
            context.translateBy(x: Photo.cover.midX * unit, y: Photo.cover.midY * unit)
            context.scaleBy(x: Photo.cover.width / 2 * unit, y: Photo.cover.height / 2 * unit)
            draw(context)
        }
    }
}
