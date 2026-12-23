import SwiftUI

/// Shared chrome for the Home panels: real Liquid Glass on iOS 26,
/// material approximation below.
enum GlassChrome {
    /// system-glass panel rounding (not the design patch's 17pt)
    static let panelCornerRadius: CGFloat = 26

    static var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: panelCornerRadius, style: .continuous)
    }

    /// Stand-in for glass/material when Reduce Transparency is on: no blur, so
    /// nothing behind the panel bleeds through.
    static let opaqueFill = Color(.secondarySystemGroupedBackground)
}

/// Glass panel background with optional tint; pre-26 falls back to
/// ultraThinMaterial + tint fill + stroke, matching the compat-mode look.
///
/// Accessibility: with Reduce Transparency or Increase Contrast enabled, both the
/// glass and material paths are dropped for an opaque, higher-contrast fill so
/// low-vision users get legible chrome instead of translucent panels.
struct GlassPanelBackground: ViewModifier {
    var tint: Color?
    var tintOpacity: Double = 0.12
    var strokeOpacity: Double = 0.35
    var strokeWidth: CGFloat = 1

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    /// True when the user has asked for reduced transparency or increased contrast.
    private var prefersOpaque: Bool {
        reduceTransparency || colorSchemeContrast == .increased
    }

    func body(content: Content) -> some View {
        // Reduce Transparency / Increase Contrast skip the glass and material paths entirely
        // for a fully opaque panel; the glass path in particular cannot be made opaque.
        if colorScheme == .dark {
            content.modifier(
                DarkFireWidgetGlass(
                    shape: GlassChrome.panelShape,
                    tint: tint,
                    tintOpacity: tintOpacity,
                    strokeOpacity: strokeOpacity,
                    strokeWidth: strokeWidth
                )
            )
        } else if prefersOpaque {
            content.background(opaquePanel)
        } else if #available(iOS 26.0, *) {
            content
                .glassEffect(
                    tint.map { Glass.regular.tint($0.opacity(tintOpacity)) } ?? .regular,
                    in: .rect(cornerRadius: GlassChrome.panelCornerRadius, style: .continuous)
                )
                // faint rim keeps tinted panels legible on busy backgrounds
                .overlay(GlassChrome.panelShape.strokeBorder(
                    (tint ?? Color.primary).opacity(strokeOpacity * 0.6),
                    lineWidth: strokeWidth
                ))
        } else {
            content
                .background(
                    GlassChrome.panelShape
                        .fill(.ultraThinMaterial)
                        .overlay(GlassChrome.panelShape.fill((tint ?? .clear).opacity(tintOpacity)))
                        .overlay(GlassChrome.panelShape.strokeBorder(
                            (tint ?? Color.primary).opacity(strokeOpacity),
                            lineWidth: strokeWidth
                        ))
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.10), radius: 3, y: 1)
                )
        }
    }

    /// Opaque, higher-contrast panel used when transparency is reduced / contrast increased.
    private var opaquePanel: some View {
        GlassChrome.panelShape
            .fill(Color(.secondarySystemBackground))
            .overlay(GlassChrome.panelShape.fill((tint ?? .clear).opacity(min(tintOpacity * 1.5, 0.30))))
            .overlay(GlassChrome.panelShape.strokeBorder(
                (tint ?? Color.primary).opacity(max(strokeOpacity, 0.6)),
                lineWidth: strokeWidth + 0.5
            ))
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.10), radius: 3, y: 1)
    }
}

/// Material fill for small glass affordances (rate capsule, chart-info circle) that
/// becomes an opaque fill under Reduce Transparency / Increase Contrast.
struct GlassMaterialFill<S: InsettableShape>: ViewModifier {
    let shape: S

    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        if colorScheme == .dark {
            content.modifier(
                DarkFireWidgetGlass(
                    shape: shape,
                    compact: true
                )
            )
        } else if reduceTransparency || colorSchemeContrast == .increased {
            content.background(shape.fill(Color(.secondarySystemBackground)))
        } else {
            content.background(shape.fill(.ultraThinMaterial))
        }
    }
}

extension View {
    func glassPanel(
        tint: Color? = nil,
        tintOpacity: Double = 0.12,
        strokeOpacity: Double = 0.35,
        strokeWidth: CGFloat = 1
    ) -> some View {
        modifier(GlassPanelBackground(
            tint: tint,
            tintOpacity: tintOpacity,
            strokeOpacity: strokeOpacity,
            strokeWidth: strokeWidth
        ))
    }

    /// Material fill for a small shape (capsule/circle) that turns opaque under
    /// Reduce Transparency / Increase Contrast.
    func glassMaterialFill(_ shape: some InsettableShape) -> some View {
        modifier(GlassMaterialFill(shape: shape))
    }
}

// MARK: - Dark Fire V4 Flame Edition

struct FlamePanelBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.modifier(DarkFireWidgetGlass(shape: Capsule()))
    }
}

extension View {
    func flamePanel() -> some View {
        modifier(FlamePanelBackground())
    }
}


// MARK: - Dark Fire V4 Ambient Flames

struct DarkFireAmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if colorScheme == .dark {
            ZStack {
                Color.black

                if !reduceTransparency && contrast != .increased {
                    Canvas { context, size in
                let w = size.width
                let h = size.height

                let centers: [(CGFloat, CGFloat)] = [
                    (0.08, 0.18),
                    (0.92, 0.40),
                    (0.12, 0.68),
                    (0.88, 0.90)
                ]
                for (x, y) in centers {
                    let center = CGPoint(x: w * x, y: h * y)

                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(
                            Gradient(colors: [
                                Color.red.opacity(0.24),
                                Color.orange.opacity(0.08),
                                Color.clear
                            ]),
                            center: center,
                            startRadius: 0,
                            endRadius: w * 0.48
                        )
                    )
                }

                var flows: [(Path, GraphicsContext.Shading)] = []

                let levels: [CGFloat] = [
                    0.06, 0.23, 0.39, 0.55, 0.77, 0.93
                ]
                for (index, level) in levels.enumerated() {
                    let y = h * level
                    let a = w * 0.12
                    let d: CGFloat = index.isMultiple(of: 2) ? 1 : -1

                    var flow = Path()
                    flow.move(to: CGPoint(x: -20, y: y))
                    flow.addCurve(
                        to: CGPoint(x: w * 0.52, y: y + a * d),
                        control1: CGPoint(x: w * 0.18, y: y - a * 2 * d),
                        control2: CGPoint(x: w * 0.34, y: y + a * 2 * d)
                    )
                    flow.addCurve(
                        to: CGPoint(x: w + 20, y: y - a * d),
                        control1: CGPoint(x: w * 0.73, y: y - a * 2 * d),
                        control2: CGPoint(x: w * 0.86, y: y + a * d)
                    )

                    let heat = GraphicsContext.Shading.linearGradient(
                        Gradient(colors: [
                            Color.red.opacity(0.12),
                            Color.red.opacity(0.85),
                            Color.orange,
                            Color.yellow.opacity(0.9),
                            Color.red.opacity(0.75),
                            Color.clear
                        ]),
                        startPoint: CGPoint(x: 0, y: y),
                        endPoint: CGPoint(x: w, y: y)
                    )

                    flows.append((flow, heat))
                }

                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 14))
                    for (flow, heat) in flows {
                        layer.stroke(flow, with: heat, lineWidth: 18)
                    }
                }

                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 4))
                    for (flow, heat) in flows {
                        layer.stroke(flow, with: heat, lineWidth: 6)
                    }
                }

                for (flow, heat) in flows {
                    context.stroke(flow, with: heat, lineWidth: 1.4)
                }

            }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Dark Fire V4 Smoked Menu Glass

struct DarkFireMenuBackground: View {
    var body: some View {
        Color.clear
            .modifier(
                DarkFireWidgetGlass(
                    shape: RoundedRectangle(
                        cornerRadius: 16,
                        style: .continuous
                    ),
                    compact: true
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}


// MARK: - Dark Fire V4 Widget Glass

struct DarkFireWidgetGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    var compact: Bool = false
    var chartFlames: Bool = false
    var tint: Color? = nil
    var tintOpacity: Double = 0.12
    var strokeOpacity: Double = 0.35
    var strokeWidth: CGFloat = 1

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        shape: S,
        compact: Bool = false,
        chartFlames: Bool = false,
        tint: Color? = nil,
        tintOpacity: Double = 0.12,
        strokeOpacity: Double = 0.35,
        strokeWidth: CGFloat = 1
    ) {
        self.shape = shape
        self.compact = compact
        self.chartFlames = chartFlames
        self.tint = tint
        self.tintOpacity = tintOpacity
        self.strokeOpacity = strokeOpacity
        self.strokeWidth = strokeWidth
    }

    private var rim: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 1, green: 0.96, blue: 0.55),
                Color(red: 1, green: 0.68, blue: 0.04),
                Color(red: 1, green: 0.30, blue: 0.01),
                Color(red: 1, green: 0.04, blue: 0.01),
                Color(red: 0.85, green: 0.01, blue: 0.01)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var innerHeat: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Color(red: 1, green: 0.65, blue: 0.01), location: 0),
                .init(color: Color(red: 1, green: 0.20, blue: 0), location: 0.16),
                .init(color: Color.red.opacity(0.35), location: 0.40),
                .init(color: Color.red.opacity(0.08), location: 1)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var activeRim: LinearGradient {
        guard let tint else { return rim }
        return LinearGradient(
            colors: [tint, tint.opacity(0.65)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var activeHeat: LinearGradient {
        guard let tint else { return innerHeat }
        return LinearGradient(
            colors: [tint.opacity(0.65), tint.opacity(0.05)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var glowEnabled: Bool {
        !reduceTransparency && contrast != .increased
    }

    func body(content: Content) -> some View {
        if colorScheme == .dark {
            content
                .background {
                    ZStack {
                        if glowEnabled && strokeOpacity > 0 {
                            shape.strokeBorder(activeRim, lineWidth: compact ? 4 : 9)
                                .blur(radius: compact ? 6 : 12)
                                .opacity(compact ? 0.45 : 0.85)

                            shape.strokeBorder(activeRim, lineWidth: 5)
                                .blur(radius: 4)
                        }

                        ZStack {
                            shape.fill(Color.black)

                            if chartFlames && glowEnabled {
                                LiquidChartFlames()
                            }

                            if glowEnabled && strokeOpacity > 0 {
                                shape.strokeBorder(tint ?? Color.red, lineWidth: compact ? 4 : 9)
                                    .blur(radius: 6)
                                    .opacity(0.75)

                                shape.strokeBorder(activeHeat, lineWidth: compact ? 22 : 38)
                                    .blur(radius: compact ? 6 : 12)

                                shape.strokeBorder(activeHeat, lineWidth: compact ? 8 : 14)
                                    .blur(radius: 5)

                                GeometryReader { geo in
                                    let w = geo.size.width
                                    let h = geo.size.height

                                    Path { path in
                                        path.move(to: CGPoint(x: 0, y: h * 0.30))
                                        path.addQuadCurve(
                                            to: CGPoint(x: w, y: h * 0.32),
                                            control: CGPoint(x: w * 0.5, y: -h * 0.30)
                                        )
                                        path.addQuadCurve(
                                            to: CGPoint(x: 0, y: h * 0.30),
                                            control: CGPoint(x: w * 0.52, y: h * 0.13)
                                        )
                                        path.closeSubpath()
                                    }
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                (tint ?? Color.orange).opacity(compact ? 0.12 : 0.25),
                                                Color.white.opacity(compact ? 0.07 : 0.15),
                                                Color.red.opacity(0.08)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .blur(radius: 1.5)
                                }

                                shape.strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            (tint ?? Color.yellow).opacity(0.9),
                                            Color.white.opacity(0.30),
                                            Color.clear
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 3
                                )
                                .blur(radius: 0.8)


                            }
                            if let tint {
                                shape.fill(tint.opacity(tintOpacity))
                            }

                            if chartFlames {
                                GeometryReader { geo in
                                    let radius = min(geo.size.width, geo.size.height) / 2
                                    let verticalInset = max(30, radius * 0.18 + 8)
                                    let horizontalInset = max(52, radius * 0.44 + 8)

                                    Rectangle()
                                        .fill(Color.black)
                                        .padding(.vertical, max(0, verticalInset - 5))
                                        .padding(.horizontal, max(0, horizontalInset - 5))
                                }
                            }
                        }
                        .clipShape(shape)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .overlay {
                    ZStack {
                        if tint == nil && strokeOpacity > 0 {
                            shape.strokeBorder(
                                rim,
                                lineWidth: contrast == .increased ? 3 : (compact ? 1.2 : 1.8)
                            )
                        }

                        if let tint {
                            shape.strokeBorder(
                                tint.opacity(contrast == .increased ? max(strokeOpacity, 0.8) : strokeOpacity),
                                lineWidth: strokeWidth + 1
                            )
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        } else {
            content.background(shape.fill(Color.chart))
        }
    }
}

extension View {
    func darkFireWidgetGlass(cornerRadius: CGFloat = 12) -> some View {
        modifier(DarkFireWidgetGlass(
            shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ))
    }
}

// MARK: - Dark Fire V4 Startup Background

struct DarkFireStartupBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.031, green: 0.008, blue: 0.004),
                    Color(red: 0.063, green: 0.012, blue: 0.008),
                    Color(red: 0.012, green: 0, blue: 0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            DarkFireAmbientBackground()
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Liquid Fire V5 Startup Logo

struct DarkFireStartupLogo: View {
    var flameSize: CGFloat = 110
    var titleSize: CGFloat = 42
    var flameRotation: Double = 0

    var body: some View {
        VStack(spacing: 12) {
            LiquidFireFlame(size: flameSize)
                .rotationEffect(.degrees(flameRotation))

            HStack(spacing: 7) {
                Text("Trio")
                    .foregroundStyle(Color.white)

                Text("Boost")
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(red: 1, green: 0.25, blue: 0.12), .red],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .font(.system(size: titleSize, weight: .semibold))
            .tracking(-0.5)
            .lineLimit(1)
            .minimumScaleFactor(0.65)

            Text("LIQUID FIRE")
                .font(.system(size: 10, weight: .medium))
                .tracking(3)
                .foregroundStyle(Color.orange)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trio Boost")
    }
}

struct LiquidFireFlame: View {
    var size: CGFloat = 110

    var body: some View {
        ZStack {
            flame.blur(radius: size * 0.08)
                .opacity(0.75)
            flame
            innerFlame
        }
        .frame(width: size * 0.84, height: size)
        .accessibilityHidden(true)
    }

    private var innerFlame: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { p in
                p.move(to: CGPoint(x: w*0.44, y: h*0.49))
                p.addCurve(
                    to: CGPoint(x: w*0.72, y: h*0.81),
                    control1: CGPoint(x: w*0.48, y: h*0.72),
                    control2: CGPoint(x: w*0.83, y: h*0.65)
                )
                p.addCurve(
                    to: CGPoint(x: w*0.29, y: h*0.82),
                    control1: CGPoint(x: w*0.67, y: h*1.02),
                    control2: CGPoint(x: w*0.26, y: h)
                )
                p.addQuadCurve(
                    to: CGPoint(x: w*0.44, y: h*0.49),
                    control: CGPoint(x: w*0.26, y: h*0.68)
                )
                p.closeSubpath()
            }
            .fill(
                LinearGradient(
                    colors: [.orange, .yellow,
                        Color(red: 1, green: 0.97, blue: 0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    private var flame: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            Path { p in
                p.move(to: CGPoint(x: w*0.49, y: 0))
                p.addCurve(
                    to: CGPoint(x: w*0.57, y: h*0.54),
                    control1: CGPoint(x: w*0.78, y: h*0.30),
                    control2: CGPoint(x: w*0.30, y: h*0.38)
                )
                p.addQuadCurve(
                    to: CGPoint(x: w*0.72, y: h*0.23),
                    control: CGPoint(x: w*0.81, y: h*0.42)
                )
                p.addCurve(
                    to: CGPoint(x: w*0.53, y: h*0.99),
                    control1: CGPoint(x: w*1.22, y: h*0.64),
                    control2: CGPoint(x: w*0.99, y: h)
                )
                p.addCurve(
                    to: CGPoint(x: w*0.09, y: h*0.51),
                    control1: CGPoint(x: w*0.05, y: h),
                    control2: CGPoint(x: -w*0.12, y: h*0.72)
                )
                p.addQuadCurve(
                    to: CGPoint(x: w*0.49, y: 0),
                    control: CGPoint(x: w*0.40, y: h*0.28)
                )
                p.closeSubpath()
            }
            .fill(
                LinearGradient(
                    colors: [.red, .orange, .yellow],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
            )
        }
    }
}

private struct LiquidChartFlames: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let edge = min(w, h) * 0.15

            let flame = Path { p in
                p.move(to: CGPoint(x: 0, y: h))
                p.addCurve(
                    to: CGPoint(x: edge, y: h * 0.48),
                    control1: CGPoint(x: edge * 2, y: h * 0.85),
                    control2: CGPoint(x: 0, y: h * 0.65)
                )
                p.addCurve(
                    to: CGPoint(x: edge * 2, y: 0),
                    control1: CGPoint(x: edge * 2, y: h * 0.25),
                    control2: CGPoint(x: 0, y: h * 0.18)
                )
                p.addCurve(
                    to: CGPoint(x: 0, y: h),
                    control1: CGPoint(x: -edge, y: h * 0.30),
                    control2: CGPoint(x: edge, y: h * 0.75)
                )
                p.closeSubpath()
            }

            ZStack {
                ForEach(0..<2, id: \.self) { index in
                    Path { p in
                        let y = index == 0 ? h * 0.035 : h * 0.965
                        let d: CGFloat = index == 0 ? 1 : -1
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addCurve(
                            to: CGPoint(x: w, y: y),
                            control1: CGPoint(x: w * 0.30, y: y + 18 * d),
                            control2: CGPoint(x: w * 0.65, y: y - 12 * d)
                        )
                    }
                    .stroke(
                        LinearGradient(
                            colors: [.yellow, .orange, .red, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        lineWidth: 3
                    )
                    .blur(radius: 2)
                    .opacity(0.65)
                }

                flame.fill(Color.red)
                    .blur(radius: 12)
                flame.fill(Color.orange)
                    .blur(radius: 5)
                flame.fill(
                    LinearGradient(
                        colors: [.yellow, .orange, .red],
                        startPoint: .bottomLeading,
                        endPoint: .topTrailing
                    )
                )
                .opacity(0.85)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}


// MARK: - Liquid Fire V5 Action Glass

struct LiquidFireActionBackground: View {
    let color: Color

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)

        if colorScheme == .dark {
            shape.fill(Color.black)
                .overlay {
                    shape.fill(color.opacity(0.35))
                }
                .overlay {
                    if !reduceTransparency && contrast != .increased {
                        shape.strokeBorder(color, lineWidth: 12)
                            .blur(radius: 8)
                            .opacity(0.65)
                            .clipShape(shape)
                    }
                }
                .overlay {
                    if !reduceTransparency && contrast != .increased {
                        GeometryReader { geo in
                            Path { path in
                                let w = geo.size.width
                                let h = geo.size.height
                                path.move(to: CGPoint(x: 0, y: h * 0.4))
                                path.addQuadCurve(
                                    to: CGPoint(x: w, y: h * 0.4),
                                    control: CGPoint(x: w * 0.5, y: -h * 0.3)
                                )
                                path.addQuadCurve(
                                    to: CGPoint(x: 0, y: h * 0.4),
                                    control: CGPoint(x: w * 0.5, y: h * 0.15)
                                )
                                path.closeSubpath()
                            }
                            .fill(Color.white.opacity(0.14))
                        }
                        .clipShape(shape)
                    }
                }
                .overlay {
                    shape.strokeBorder(
                        color,
                        lineWidth: contrast == .increased ? 3 : 1.8
                    )
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            shape.fill(color)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
