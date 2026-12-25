import SwiftUI

/// Equal cells with a glass selector that slides between them. Its front edge arrives before its
/// back edge, so it stretches like a drop. It can be tapped or dragged.
struct LiquidPicker<Item: Identifiable, Label: View>: View {
    private let items: [Item]
    private let selected: Int?
    private let columns: Int
    private let rowHeight: CGFloat
    private let radius: CGFloat
    private let tint: Color
    private let onSelect: (Item) -> Void
    private let label: (Item, Bool) -> Label

    /// The cell the selector rests on. It trails `selected` by one update, to learn the direction of travel.
    @ViewState private var resting: Int?
    @ViewState private var movesRight = true
    /// The selector's top left corner while dragged, in cells.
    @ViewState private var dragged: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        _ items: [Item], selection: Item.ID?, columns: Int, rowHeight: CGFloat, radius: CGFloat, tint: Color,
        onSelect: @escaping (Item) -> Void, @ViewBuilder label: @escaping (Item, Bool) -> Label
    ) {
        self.items = items
        self.columns = columns
        self.rowHeight = rowHeight
        self.radius = radius
        self.tint = tint
        self.onSelect = onSelect
        self.label = label
        selected = items.firstIndex { $0.id == selection }
        _resting = ViewState(initialValue: selected)
    }

    private var rows: Int { (items.count + columns - 1) / columns }

    var body: some View {
        GeometryReader { proxy in
            let cell = CGSize(width: proxy.size.width / CGFloat(columns), height: rowHeight)
            ZStack(alignment: .topLeading) {
                if let origin = dragged ?? resting.map(origin(of:)) {
                    selector(at: origin, cell: cell, in: proxy.size).transition(.scale(scale: 0.8).combined(with: .opacity))
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let isSelected = selected == index
                    Button { onSelect(item) } label: {
                        label(item, isSelected)
                            .foregroundStyle(.white.opacity(isSelected ? 1 : 0.72))
                            .frame(width: cell.width, height: cell.height)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .offset(x: origin(of: index).x * cell.width, y: origin(of: index).y * cell.height)
                }
            }
            .highPriorityGesture(drag(cell))
        }
        .frame(height: CGFloat(rows) * rowHeight)
        .padding(3)
        .background(.black.opacity(0.25), in: .rect(cornerRadius: radius + 3, style: .continuous))
        .onChange(of: selected) { settle(on: selected) }
    }

    private func selector(at origin: CGPoint, cell: CGSize, in size: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let left = origin.x * cell.width, top = origin.y * cell.height
        return shape
            .fill(LinearGradient(colors: [tint.opacity(0.34), tint.opacity(0.14)], startPoint: .top, endPoint: .bottom))
            .glassEffect(.clear.interactive(), in: shape)
            .overlay {
                // Light catching the rim, brightest at the top left and picked up again opposite.
                shape.strokeBorder(LinearGradient(
                    stops: [.init(color: .white.opacity(0.75), location: 0), .init(color: .white.opacity(0.12), location: 0.4),
                            .init(color: .white.opacity(0.06), location: 0.65), .init(color: .white.opacity(0.45), location: 1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            .scaleEffect(dragged != nil && !reduceMotion ? 1.07 : 1)
            .animation(motion(leads: !movesRight)) { $0.modifier(Inset(edge: .leading, amount: left)) }
            .animation(motion(leads: movesRight)) { $0.modifier(Inset(edge: .trailing, amount: size.width - left - cell.width)) }
            .animation(motion(leads: true)) { $0.modifier(Inset(edge: .top, amount: top)).modifier(Inset(edge: .bottom, amount: size.height - top - cell.height)) }
            .allowsHitTesting(false)
    }

    private func motion(leads: Bool) -> Animation? {
        if reduceMotion { return nil }
        if dragged != nil { return .interactiveSpring(response: leads ? 0.12 : 0.26) }
        return .spring(response: leads ? 0.28 : 0.48, dampingFraction: leads ? 0.8 : 0.74)
    }

    private func origin(of index: Int) -> CGPoint {
        CGPoint(x: index % columns, y: index / columns)
    }

    private func settle(on index: Int?) {
        if let index, let resting { movesRight = index % columns >= resting % columns }
        resting = index
    }

    private func drag(_ cell: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let previous = dragged?.x ?? resting.map { origin(of: $0).x }
                let point = CGPoint(
                    x: min(max(value.location.x / cell.width - 0.5, 0), CGFloat(min(columns, items.count) - 1)),
                    y: min(max(value.location.y / cell.height - 0.5, 0), CGFloat(rows - 1)))
                if let previous, previous != point.x { movesRight = point.x > previous }
                dragged = point
            }
            .onEnded { _ in
                guard let point = dragged else { return }
                let index = min(Int(point.y.rounded()) * columns + Int(point.x.rounded()), items.count - 1)
                dragged = nil
                resting = index
                if index != selected { onSelect(items[index]) }
            }
    }
}

/// Padding that moves frame by frame, so opposite edges can follow different springs.
/// Plain `padding` ignores an animation scoped to it.
private struct Inset: ViewModifier, Animatable {
    let edge: Edge.Set
    var amount: CGFloat

    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func body(content: Content) -> some View { content.padding(edge, amount) }
}
