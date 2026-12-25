import SwiftUI

/// Equal cells with a Liquid Glass selector that can be tapped or dragged.
///
/// While it travels, the selector's front edge runs ahead of its back edge, so it stretches like a
/// drop. The glass stays under the labels, because glass above them would blur them away.
struct LiquidPicker<Item: Identifiable, Label: View>: View {
    private let items: [Item]
    private let selected: Int?
    private let columns: Int
    private let rowHeight: CGFloat
    private let radius: CGFloat
    private let tint: Color
    private let onSelect: (Item) -> Void
    private let label: (Item) -> Label

    /// The cell the selector rests on. It trails `selected` by one update, to learn the direction of travel.
    @ViewState private var resting: Int?
    @ViewState private var movesRight = true
    /// The selector's top left corner while dragged, in cells.
    @ViewState private var dragged: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        _ items: [Item], selection: Item.ID?, columns: Int, rowHeight: CGFloat, radius: CGFloat, tint: Color,
        onSelect: @escaping (Item) -> Void, @ViewBuilder label: @escaping (Item) -> Label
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
                    selector(at: origin, cell: cell, in: proxy.size).transition(.opacity)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let isSelected = selected == index
                    Button {
                        Haptics.tap()
                        onSelect(item)
                    } label: {
                        label(item)
                            .foregroundStyle(isSelected ? .primary : .secondary)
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
        .background(.quinary, in: .rect(cornerRadius: radius + 3, style: .continuous))
        .onChange(of: selected) { settle(on: selected) }
    }

    private func selector(at origin: CGPoint, cell: CGSize, in size: CGSize) -> some View {
        let left = origin.x * cell.width, top = origin.y * cell.height
        return Color.clear
            .liquidGlass(
                .regular.tint(tint.opacity(0.3)), solid: Color(white: 0.32).mix(with: tint, by: 0.2),
                in: .rect(cornerRadius: radius, style: .continuous))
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
        guard index != resting else { return }
        if let index, let resting { movesRight = index % columns >= resting % columns }
        resting = index
    }

    private func nearest(to point: CGPoint) -> Int {
        min(Int(point.y.rounded()) * columns + Int(point.x.rounded()), items.count - 1)
    }

    private func drag(_ cell: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let previous = dragged ?? resting.map(origin(of:))
                let point = CGPoint(
                    x: min(max(value.location.x / cell.width - 0.5, 0), CGFloat(min(columns, items.count) - 1)),
                    y: min(max(value.location.y / cell.height - 0.5, 0), CGFloat(rows - 1)))
                if let previous {
                    if previous.x != point.x { movesRight = point.x > previous.x }
                    if nearest(to: previous) != nearest(to: point) { Haptics.snap() }
                }
                dragged = point
            }
            .onEnded { _ in
                guard let point = dragged else { return }
                let index = nearest(to: point)
                dragged = nil
                resting = index
                Haptics.tap()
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
