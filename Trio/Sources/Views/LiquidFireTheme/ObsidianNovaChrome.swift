import SwiftUI

// Obsidian Nova: decorative, non-interactive volcanic glass. The existing V15
// clock and appearance preferences drive the material; medical colors, state,
// text, and gesture handling remain owned by the original views.
enum ObsidianNovaSurfaceKind: Equatable {
    case panel, hero, chart, navigation, treatment
}

struct ObsidianNovaShape: Shape {
    var kind: ObsidianNovaSurfaceKind = .panel

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        guard w > 0, h > 0 else { return Path() }

        if kind == .hero {
            // An asymmetric shelf of polished volcanic glass, not a circle or oval.
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.minX + w * x, y: rect.minY + h * y)
            }
            var p = Path()
            p.move(to: point(0.06, 0.30))
            p.addCurve(to: point(0.40, 0.12), control1: point(0.13, 0.03), control2: point(0.27, 0.01))
            p.addCurve(to: point(0.70, 0.07), control1: point(0.53, 0.23), control2: point(0.58, 0.03))
            p.addCurve(to: point(0.97, 0.30), control1: point(0.89, 0.00), control2: point(0.98, 0.12))
            p.addCurve(to: point(0.94, 0.78), control1: point(1.00, 0.47), control2: point(0.99, 0.63))
            p.addCurve(to: point(0.65, 0.90), control1: point(0.88, 1.00), control2: point(0.77, 0.98))
            p.addCurve(to: point(0.30, 0.95), control1: point(0.52, 0.83), control2: point(0.47, 1.00))
            p.addCurve(to: point(0.06, 0.85), control1: point(0.19, 0.95), control2: point(0.06, 0.97))
            p.addCurve(to: point(0.06, 0.30), control1: point(0.00, 0.72), control2: point(0.01, 0.49))
            p.closeSubpath()
            return p
        }

        if kind == .treatment {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.minX + w * x, y: rect.minY + h * y)
            }
            var p = Path()
            p.move(to: point(0.31, 0.04))
            p.addQuadCurve(to: point(0.70, 0.04), control: point(0.50, 0))
            p.addQuadCurve(to: point(0.96, 0.45), control: point(0.88, 0.14))
            p.addQuadCurve(to: point(0.96, 0.57), control: point(1.00, 0.50))
            p.addQuadCurve(to: point(0.70, 0.96), control: point(0.87, 0.81))
            p.addQuadCurve(to: point(0.30, 0.96), control: point(0.50, 1.00))
            p.addQuadCurve(to: point(0.04, 0.57), control: point(0.12, 0.85))
            p.addQuadCurve(to: point(0.04, 0.43), control: point(0.00, 0.50))
            p.addQuadCurve(to: point(0.31, 0.04), control: point(0.16, 0.17))
            p.closeSubpath()
            return p
        }

        // Quiet rounded rectangular panes with slightly asymmetric shoulders.
        let radius: CGFloat = kind == .chart ? 15 : (kind == .navigation ? 18 : 13)
        let r = min(radius, min(w, h) * 0.26)
        let d = min(3, h * 0.05)
        var p = Path()
        p.move(to: CGPoint(x: r, y: d))
        p.addQuadCurve(to: CGPoint(x: w - r, y: 1), control: CGPoint(x: w * 0.48, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: r + d), control: CGPoint(x: w, y: 1))
        p.addLine(to: CGPoint(x: w - 1, y: h - r))
        p.addQuadCurve(to: CGPoint(x: w - r, y: h - 1), control: CGPoint(x: w - 1, y: h))
        p.addQuadCurve(to: CGPoint(x: r, y: h - d), control: CGPoint(x: w * 0.50, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - r), control: CGPoint(x: 0, y: h - 1))
        p.addLine(to: CGPoint(x: 1, y: r + d))
        p.addQuadCurve(to: CGPoint(x: r, y: d), control: CGPoint(x: 1, y: d))
        p.closeSubpath()
        return p.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }
}

/// A single low-frequency animated ambient shader. Hot ribbons stay behind
/// the opaque cards; no decorative layer is drawn above medical values.
struct ObsidianNovaAmbient: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("fireAnimations") private var animations = LiquidFireConfiguration.animationsEnabled
    @AppStorage("fireReflections") private var reflections = LiquidFireConfiguration.reflectionsEnabled
    @AppStorage("ambientFireIntensity") private var intensity = LiquidFireConfiguration.ambientIntensity
    @AppStorage("fireSpeed") private var speed = LiquidFireConfiguration.speed

    private var canAnimate: Bool {
        animations && !reduceMotion && !reduceTransparency && contrast != .increased && speed > 0 && scenePhase == .active
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: LiquidFireConfiguration.frameInterval, paused: !canAnimate)) { frame in
                let t = canAnimate ? LiquidFireClock.elapsed(at: frame.date) * speed * LiquidFireConfiguration.timeMultiplier : 0
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.12, green: 0.045, blue: 0.022),
                                Color(white: 0.025),
                                Color.black,
                                Color(red: 0.09, green: 0.026, blue: 0.012)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                    .colorEffect(
                        ShaderLibrary.obsidianNovaAmbient(
                            .float2(geo.size),
                            .float(Float(t)),
                            .float(Float(max(0, min(1, intensity)) * (contrast == .increased ? 0.55 : 1.0))),
                            .float(reflections ? 1.0 : 0.0)
                        )
                    )
            }
        }
        .ignoresSafeArea(.container, edges: .all)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Layered bevels, localized hot highlights, cool metallic specular edges.
/// Clinical charts retain an opaque matte fill with a perimeter-only effect.
struct ObsidianNovaSurface: View {
    var kind: ObsidianNovaSurfaceKind = .panel
    var animated = false
    var rimOnly = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("fireAnimations") private var animations = LiquidFireConfiguration.animationsEnabled
    @AppStorage("fireReflections") private var reflections = LiquidFireConfiguration.reflectionsEnabled
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity
    @AppStorage("fireSpeed") private var speed = LiquidFireConfiguration.speed

    private var canAnimate: Bool {
        animated && !reduceMotion && !prefersOpaque && animations && speed > 0 && scenePhase == .active
    }
    private var prefersOpaque: Bool { reduceTransparency || contrast == .increased }
    private var shape: ObsidianNovaShape { ObsidianNovaShape(kind: kind) }

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 10 && geo.size.height > 10 {
                if colorScheme != .dark {
                    if !rimOnly {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(colorScheme == .dark ? Color.black : Color.chart)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(prefersOpaque ? 0.55 : 0.12), lineWidth: 1)
                            }
                    }
                } else if canAnimate {
                    TimelineView(.animation(minimumInterval: LiquidFireConfiguration.frameInterval)) { frame in
                        surface(geo.size, time: LiquidFireClock.elapsed(at: frame.date) * speed * LiquidFireConfiguration.timeMultiplier)
                    }
                } else {
                    surface(geo.size, time: 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func surface(_ size: CGSize, time: Double) -> some View {
        let heat = max(0, min(1, intensity))
        let isHero = kind == .hero
        let isChart = kind == .chart
        let bevel: CGFloat = isHero ? 4.5 : 2.4
        let shader = ShaderLibrary.obsidianNovaRim(
            .float2(size),
            .float(Float(time)),
            .float(Float(heat)),
            .float(reflections ? 1.0 : 0.0),
            .float(isChart ? 0.48 : 1.0)
        )
        return ZStack {
            if !rimOnly {
                shape.fill(Color.black)
                if !isChart {
                    shape.fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color(white: 0.23), location: 0),
                                .init(color: Color(white: 0.07), location: 0.15),
                                .init(color: Color(white: 0.018), location: 0.37),
                                .init(color: Color.black, location: 0.68),
                                .init(color: Color(red: 0.13, green: 0.055, blue: 0.025), location: 1)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                    // Narrow inset face keeps the center dark even under the brightest bevel.
                    shape.fill(Color.black.opacity(0.88))
                        .padding(isHero ? 9 : 5)
                    if reflections {
                        shape.stroke(
                            LinearGradient(colors: [.white.opacity(0.34), .clear, .clear, .orange.opacity(0.20)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1
                        )
                        .padding(isHero ? 7 : 4)
                    }
                }
            }
            if reflections && !prefersOpaque {
                shape.stroke(Color.orange.opacity(heat * (isChart ? 0.10 : 0.24)), lineWidth: bevel)
                    .blur(radius: isHero ? 5 : 3)
                    .padding(2)
            }
            // The shaped metal bevel remains visible in opaque accessibility
            // modes. Its gradient is also a fallback if the shader is unavailable.
            shape.stroke(
                LinearGradient(
                    stops: [
                        .init(color: Color(white: 0.67), location: 0),
                        .init(color: Color(red: 0.79, green: 0.22, blue: 0.035).opacity(heat), location: 0.23),
                        .init(color: Color(white: 0.20), location: 0.48),
                        .init(color: Color(red: 0.84, green: 0.32, blue: 0.045).opacity(heat), location: 0.78),
                        .init(color: Color(white: 0.43), location: 1)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                lineWidth: bevel
            )
            .padding(bevel / 2 + 1)
            .colorEffect(shader)
            if contrast == .increased {
                shape.stroke(Color(white: 0.74), lineWidth: 1.2)
                    .padding(1)
            }
            shape.stroke(
                LinearGradient(colors: [.white.opacity(reflections ? 0.70 : 0.16), .gray.opacity(0.12), .clear, .white.opacity(reflections ? 0.45 : 0.12)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: isHero ? 1.05 : 0.65
            )
            .padding(1)
        }
    }
}
