import SwiftUI

extension View {
    /// Sizes the presenting sheet to this content's height, so larger text sizes don't clip it. Content taller than
    /// the screen scrolls.
    func fittedSheet() -> some View {
        modifier(FittedSheet())
    }
}

private struct FittedSheet: ViewModifier {
    /// Until the first measurement; replaced before the sheet finishes presenting.
    @State private var height: CGFloat = 340

    func body(content: Content) -> some View {
        ScrollView {
            content
                .onHeightChange { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private extension View {
    /// Reports this view's height whenever it changes (`onGeometryChange` needs iOS 18).
    func onHeightChange(_ action: @escaping (CGFloat) -> Void) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(ContentHeightKey.self) { if $0 > 0 { action($0) } }
    }
}
