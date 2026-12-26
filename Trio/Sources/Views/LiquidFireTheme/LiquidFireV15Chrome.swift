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
            if colorScheme == .dark {
                ZStack {
                    Color.black
                    // Always paint V15 in dark mode, including opaque/high-contrast
                    // accessibility modes. Dim the shader rather than removing it.
                    LiquidFireBackground(
                        brightnessScale: contrast == .increased ? 0.26 : 0.46,
                        forceStatic: reduceTransparency || contrast == .increased || scenePhase != .active
                    )
                    LinearGradient(
                        colors: [.black.opacity(0.10), .black.opacity(0.34), .black.opacity(0.14)],
                        startPoint: .top, endPoint: .bottom
                    )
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("fireAnimations") private var animations = LiquidFireConfiguration.animationsEnabled
    @AppStorage("fireReflections") private var reflections = LiquidFireConfiguration.reflectionsEnabled
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity
    @AppStorage("fireSpeed") private var speed = LiquidFireConfiguration.speed

    private var prefersOpaque: Bool { reduceTransparency || contrast == .increased }

    private var canAnimate: Bool {
        animated && !reduceMotion && !prefersOpaque && animations && speed > 0 && scenePhase == .active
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
            .float(Float(strength * (chart ? 0.45 : 0.86))),
            .float(reflections && !chart && !prefersOpaque ? 1.0 : 0.0),
            .float2(Float(origin.x), Float(origin.y)),
            .float(LiquidFireConfiguration.cardHeat)
        )

        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: chart || contrast == .increased ? [.black, .black] : [
                        Color(red: 0.10, green: 0.048, blue: 0.03),
                        Color(red: 0.018, green: 0.012, blue: 0.010),
                        Color.black,
                        Color(red: 0.035, green: 0.015, blue: 0.008)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            if reflections && !chart && !prefersOpaque {
                border
                    .fill(Color(red: 0.85, green: 0.12, blue: 0.01), style: FillStyle(eoFill: true))
                    .blur(radius: LiquidFireConfiguration.reflectionBlur)
                    .opacity(LiquidFireConfiguration.reflectionOpacity * strength)
            }
            // An opaque, warm rim also provides the visual signature if a
            // device cannot draw the Metal effect. It never changes clinical colors.
            border
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.94, green: 0.43, blue: 0.12),
                            Color(red: 0.35, green: 0.075, blue: 0.02),
                            Color(red: 0.96, green: 0.38, blue: 0.04),
                            Color(red: 0.49, green: 0.07, blue: 0.014)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: FillStyle(eoFill: true)
                )
                .opacity(strength)
            border
                .fill(Color(red: 0.83, green: 0.21, blue: 0.025), style: FillStyle(eoFill: true))
                .colorEffect(shader)
                .opacity(chart ? 0.62 : 0.84)
            if contrast == .increased {
                shape.stroke(Color.orange.opacity(max(0.65, strength)), lineWidth: 1.5)
            }
        }
    }
}

/// Neutral menu rows and nonclinical containers only. Accessibility modes
/// use the same opaque V15 face with static rims; light mode keeps its original fill.
struct LiquidFireV15MenuBackground: View {
    var animated = false
    var chart = false
    var fallback: Color = .chart

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if colorScheme == .dark {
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
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Capsule()
                    .strokeBorder(Color.orange.opacity(max(0, min(1, intensity))), lineWidth: contrast == .increased ? 2.5 : 1.4)
                    .padding(2)
                Capsule()
                    .strokeBorder(Color.orange, lineWidth: 1.4)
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

/// The treatment affordance keeps its white plus and existing hit target.
struct LiquidFireV15TreatmentCore: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.72, green: 0.25, blue: 0.06),
                            Color(red: 0.40, green: 0.07, blue: 0.015),
                            Color(red: 0.18, green: 0.025, blue: 0.012)
                        ],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: 56
                    )
                )
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.orange, Color(red: 0.46, green: 0.08, blue: 0.02), Color(red: 1, green: 0.54, blue: 0.15)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: contrast == .increased ? 2.5 : 1.5
                )
                .opacity(contrast == .increased ? 1 : max(0.6, min(1, intensity)))
        }
        .background {
            if colorScheme == .dark && contrast != .increased {
                Circle().fill(Color.orange.opacity(0.18)).blur(radius: 5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
