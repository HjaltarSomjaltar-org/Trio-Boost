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

// MARK: - Liquid Fire V15 integration
// Keep the V5 call-site names and signatures so existing Home, Settings,
// treatment, and navigation behavior remains untouched.

struct FlamePanelBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.modifier(DarkFireWidgetGlass(
            shape: RoundedRectangle(cornerRadius: LiquidFireConfiguration.maximumCornerRadius, style: .continuous)
        ))
    }
}

extension View {
    func flamePanel() -> some View {
        modifier(FlamePanelBackground())
    }
}

struct DarkFireAmbientBackground: View {
    var body: some View {
        LiquidFireV15ScreenBackground(fallback: Color.clear)
    }
}

struct DarkFireMenuBackground: View {
    var body: some View {
        LiquidFireV15MenuBackground()
    }
}

/// Compatibility adapter for existing V5 call sites. Decorative fire is
/// behind content, never on top of labels or controls. Keep the semantic
/// circular glucose ring, tinted medical controls and compact affordances
/// in their original shapes; V15 organic chrome applies to neutral panels.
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

    private var prefersOpaque: Bool { reduceTransparency || contrast == .increased }
    private var isSemanticCircle: Bool { S.self == Circle.self }

    func body(content: Content) -> some View {
        if colorScheme != .dark {
            content.background(shape.fill(Color.chart))
        } else if isSemanticCircle {
            // Preserve the actual glucose ring shape and its semantic stroke.
            content.background(shape.fill(Color.black).allowsHitTesting(false).accessibilityHidden(true))
        } else if prefersOpaque || tint != nil || strokeOpacity <= 0 {
            // Flatten only the decorative background; retain the exact tint.
            let flattened = RoundedRectangle(cornerRadius: LiquidFireConfiguration.maximumCornerRadius, style: .continuous)
            content.background {
                ZStack {
                    flattened.fill(Color.black)
                    if let tint {
                        flattened.fill(tint.opacity(tintOpacity))
                        flattened.strokeBorder(
                            tint.opacity(prefersOpaque ? max(strokeOpacity, 0.8) : strokeOpacity),
                            lineWidth: strokeWidth + 0.5
                        )
                    } else if prefersOpaque && strokeOpacity > 0 {
                        flattened.strokeBorder(Color.white.opacity(0.55), lineWidth: max(1, strokeWidth))
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        } else {
            // Chart remains quiet and opaque under its real clinical tracks;
            // other neutral V5 panels use animated V15 organic borders.
            content.background {
                LiquidFireV15CardSurface(animated: !compact && !chartFlames, chart: chartFlames)
            }
        }
    }
}

extension View {
    func darkFireWidgetGlass(cornerRadius: CGFloat = 12) -> some View {
        modifier(DarkFireWidgetGlass(
            shape: RoundedRectangle(cornerRadius: min(cornerRadius, LiquidFireConfiguration.maximumCornerRadius), style: .continuous)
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

            Text("LIQUID FIRE V15")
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
            LiquidFireTexture().mask(flame)
            flame.opacity(0.25)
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
