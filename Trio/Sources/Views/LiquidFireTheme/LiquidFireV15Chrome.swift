import SwiftUI

// Integration layer for the official Liquid Fire V15 theme.
// All chrome is strictly decorative. Do not wrap real controls in the demo
// LiquidFireCard: its padding and forced foreground style change their layout
// and semantic colors. The adapters below only paint backgrounds.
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
                    // The V15 ambient shader is decorative; keep a dark base
                    // under all existing medical text, controls and charts.
                    if scenePhase == .active {
                        LiquidFireBackground()
                            .opacity(0.52)
                    }
                }
            } else {
                fallback
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// No animation timeline per list row. The same original V15 shader renders a
/// static organic rim. Charts use an even quieter black surface underneath.
struct LiquidFireV15CardSurface: View {
    var animated = false
    var chart = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("fireAnimations") private var animations = LiquidFireConfiguration.animationsEnabled
    @AppStorage("fireReflections") private var reflections = LiquidFireConfiguration.reflectionsEnabled
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity
    @AppStorage("fireSpeed") private var speed = LiquidFireConfiguration.speed

    private var canAnimate: Bool {
        animated && !reduceMotion && animations && speed > 0 && scenePhase == .active
    }

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 12 && geo.size.height > 12 {
                if canAnimate {
                    TimelineView(.animation(minimumInterval: LiquidFireConfiguration.frameInterval)) { frame in
                        surface(geo, time: LiquidFireClock.elapsed(at: frame.date) * speed * LiquidFireConfiguration.timeMultiplier)
                    }
                } else {
                    surface(geo, time: 0)
                }
            } else {
                Color.black
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func surface(_ geo: GeometryProxy, time: Double) -> some View {
        let shape = LiquidFireOrganicShape(radius: LiquidFireConfiguration.maximumCornerRadius)
        let border = LiquidFireOrganicBorder(radius: LiquidFireConfiguration.maximumCornerRadius, phase: time)
        let origin = geo.frame(in: .global).origin
        let strength = max(0, min(1, intensity))
        let shader = ShaderLibrary.moltenLava(
            .float2(geo.size),
            .float(Float(time)),
            .float(Float(strength * (chart ? 0.64 : 1.0))),
            .float(reflections && !chart ? 1.0 : 0.0),
            .float2(Float(origin.x), Float(origin.y)),
            .float(LiquidFireConfiguration.cardHeat)
        )

        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: chart ? [.black, .black] : [
                        Color(red: 0.075, green: 0.035, blue: 0.022),
                        Color(red: 0.018, green: 0.012, blue: 0.010),
                        Color.black,
                        Color(red: 0.035, green: 0.015, blue: 0.008)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            if reflections && !chart {
                border
                    .fill(Color(red: 0.85, green: 0.12, blue: 0.01), style: FillStyle(eoFill: true))
                    .blur(radius: LiquidFireConfiguration.reflectionBlur)
                    .opacity(LiquidFireConfiguration.reflectionOpacity * strength)
            }
            border
                .fill(Color.white, style: FillStyle(eoFill: true))
                .colorEffect(shader)
                .opacity(chart ? 0.55 : 0.9)
        }
    }
}

/// Neutral menu rows and nonclinical containers only. In light mode and
/// high-contrast accessibility modes the exact original chart fill is kept.
struct LiquidFireV15MenuBackground: View {
    var animated = false
    var chart = false
    var fallback: Color = .chart

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if colorScheme == .dark && !reduceTransparency && contrast != .increased {
                LiquidFireV15CardSurface(animated: animated, chart: chart)
            } else {
                fallback
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Decorates only the visual chrome of the existing iOS tab bar. Selected
/// navigation state still comes from the original TabView bindings.
extension Color {
    static func liquidFireV15TabTint(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .orange : .tabBar
    }
}

/// Organic border only; the native tabs and their hit targets remain untouched.
struct LiquidFireV15NavigationRim: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity

    var body: some View {
        GeometryReader { geo in
            if !reduceTransparency && contrast != .increased {
                LiquidFireOrganicShape(radius: LiquidFireConfiguration.maximumCornerRadius)
                    .stroke(Color.white, lineWidth: 1.8)
                    .colorEffect(
                        ShaderLibrary.moltenLava(
                            .float2(geo.size),
                            .float(0),
                            .float(Float(max(0, min(1, intensity)))),
                            .float(0),
                            .float2(Float(geo.frame(in: .global).minX), Float(geo.frame(in: .global).minY)),
                            .float(LiquidFireConfiguration.cardHeat)
                        )
                    )
                    .padding(2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
