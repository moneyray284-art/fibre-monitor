import SwiftUI
import UIKit

@MainActor
enum LinkWaveDevice {
    static var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    static var name: String {
        isPad ? "iPad" : "iPhone"
    }

    static var symbolName: String {
        isPad ? "ipad" : "iphone"
    }

    static var thisDeviceTitle: String {
        isPad ? "This iPad" : "This Phone"
    }
}

private struct LinkWaveAdaptiveContainerModifier: ViewModifier {
    let maxWidth: CGFloat
    let compactPadding: CGFloat
    let regularPadding: CGFloat
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @ViewBuilder
    func body(content: Content) -> some View {
        if horizontalSizeClass == .regular {
            content
                .padding(.horizontal, regularPadding)
                .frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity)
        } else {
            content
                .padding(.horizontal, compactPadding)
                .frame(maxWidth: .infinity)
        }
    }
}

extension View {
    /// Constrains and centers scrolling content on wide (iPad / regular width) screens
    /// while preserving full-width compact margins on iPhone and narrow Split View.
    func linkWaveAdaptiveContainer(
        maxWidth: CGFloat = 1040,
        compactPadding: CGFloat = 16,
        regularPadding: CGFloat = 24
    ) -> some View {
        modifier(
            LinkWaveAdaptiveContainerModifier(
                maxWidth: maxWidth,
                compactPadding: compactPadding,
                regularPadding: regularPadding
            )
        )
    }

    /// Tracks the container's live width without wrapping `ScrollView` in a `GeometryReader`.
    func linkWaveTrackWidth(_ width: Binding<CGFloat>) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: LinkWaveViewportWidthKey.self, value: proxy.size.width)
            }
        }
        .onPreferenceChange(LinkWaveViewportWidthKey.self) { newWidth in
            if abs(width.wrappedValue - newWidth) > 0.5 {
                width.wrappedValue = newWidth
            }
        }
    }
}

private struct LinkWaveViewportWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 {
            value = next
        }
    }
}
