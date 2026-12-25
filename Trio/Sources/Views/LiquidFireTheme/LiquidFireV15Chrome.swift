import SwiftUI

// Compatibility adapters from V15. Titanium Precision changes decoration only;
// all state, navigation and actions are still owned by the original views.
struct LiquidFireV15ScreenBackground<Fallback: View>: View {
    let fallback: Fallback
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if colorScheme == .dark && !reduceTransparency && contrast != .increased {
                TitaniumPrecisionAmbient()
            } else {
                fallback
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LiquidFireV15CardSurface: View {
    var animated = false // compatibility; metal texture is deliberately static
    var chart = false

    var body: some View {
        TitaniumPrecisionSurface(kind: chart ? .chart : .panel)
    }
}

struct LiquidFireV15MenuBackground: View {
    var animated = false
    var chart = false
    var fallback: Color = .chart
    var key = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if colorScheme == .dark && !reduceTransparency && contrast != .increased {
                TitaniumPrecisionSurface(kind: key ? .key : (chart ? .chart : .panel))
            } else {
                fallback
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Color {
    static func liquidFireV15TabTint(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .orange : .tabBar
    }
}

struct LiquidFireV15NavigationRim: View {
    var body: some View {
        TitaniumPrecisionSurface(kind: .navigation, rimOnly: true)
    }
}
