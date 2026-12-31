import SwiftUI

/// The macOS 27 SDK turns `@State` into a macro whose plugin ships only with full Xcode.
/// This names the original property wrapper so the app builds with the Command Line Tools.
typealias ViewState = SwiftUI.State

/// Native Liquid Glass, or a plain solid shape when Reduce Transparency is on.
private struct LiquidGlass<Outline: InsettableShape>: ViewModifier {
    let glass: Glass
    let solid: Color
    let outline: Outline
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(solid, in: outline)
        } else {
            content.glassEffect(glass, in: outline)
        }
    }
}

extension View {
    func liquidGlass(_ glass: Glass, solid: Color, in outline: some InsettableShape) -> some View {
        modifier(LiquidGlass(glass: glass, solid: solid, outline: outline))
    }
}
