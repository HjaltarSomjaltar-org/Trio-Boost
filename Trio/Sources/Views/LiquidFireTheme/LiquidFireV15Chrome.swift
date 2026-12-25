import SwiftUI

// Obsidian Nova adapters retain the V15 names/signatures used by the rest of
// the application. This layer only paints backgrounds, never therapy content.
struct LiquidFireV15ScreenBackground<Fallback: View>: View {
    let fallback: Fallback

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if colorScheme == .dark && !reduceTransparency && contrast != .increased {
                ZStack {
                    Color.black
                    if scenePhase == .active { ObsidianNovaAmbient() }
                }
            } else {
                fallback
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LiquidFireV15CardSurface: View {
    var animated = false
    var chart = false

    var body: some View {
        ObsidianNovaSurface(kind: chart ? .chart : .panel)
    }
}

struct LiquidFireV15MenuBackground: View {
    var animated = false
    var chart = false
    var fallback: Color = .chart
    var treatment = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if colorScheme == .dark && !reduceTransparency && contrast != .increased {
                ObsidianNovaSurface(kind: treatment ? .treatment : (chart ? .chart : .panel),
                                    animated: animated && !chart)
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

// Paint only the native bar's perimeter. Native tab state and hit targets
// remain unchanged; the overlay must not cover icons or labels.
struct LiquidFireV15NavigationRim: View {
    var body: some View {
        ObsidianNovaSurface(kind: .navigation, rimOnly: true)
    }
}
