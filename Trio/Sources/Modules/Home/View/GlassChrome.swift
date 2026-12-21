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
        if prefersOpaque {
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

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        if reduceTransparency || colorSchemeContrast == .increased {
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
        if colorScheme == .dark &&
            !reduceTransparency && contrast != .increased {

            Canvas { context, size in
                let w = size.width
                let h = size.height

                for (x, y) in [
                    (0.08, 0.18),
                    (0.92, 0.40),
                    (0.12, 0.68),
                    (0.88, 0.90)
                ] {
                    let center = CGPoint(x: w * x, y: h * y)

                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(
                            Gradient(colors: [
                                Color.red.opacity(0.20),
                                Color.orange.opacity(0.07),
                                Color.clear
                            ]),
                            center: center,
                            startRadius: 0,
                            endRadius: w * 0.48
                        )
                    )
                }

                var flames: [(Path, GraphicsContext.Shading)] = []

                for (index, level) in [
                    0.19, 0.35, 0.48, 0.76, 0.89
                ].enumerated() {
                    let y = h * level
                    let a = w * 0.055
                    let direction: CGFloat = index.isMultiple(of: 2) ? 1 : -1

                    var flame = Path()

                    flame.move(to: CGPoint(x: -10, y: y))

                    flame.addCurve(
                        to: CGPoint(x: w + 10, y: y - a),
                        control1: CGPoint(x: w * 0.30, y: y - a * 2 * direction),
                        control2: CGPoint(x: w * 0.65, y: y + a * 2 * direction)
                    )

                    flame.addCurve(
                        to: CGPoint(x: -10, y: y + a * 0.55),
                        control1: CGPoint(x: w * 0.68, y: y + a * 3 * direction),
                        control2: CGPoint(x: w * 0.25, y: y - a * direction)
                    )

                    flame.closeSubpath()

                    let shading = GraphicsContext.Shading.linearGradient(
                        Gradient(colors: [
                            Color.red.opacity(0.12),
                            Color.orange.opacity(0.65),
                            Color(red: 1, green: 0.22, blue: 0.01).opacity(0.50),
                            Color.red.opacity(0.10)
                        ]),
                        startPoint: CGPoint(x: 0, y: y),
                        endPoint: CGPoint(x: w, y: y)
                    )

                    flames.append((flame, shading))
                }

                for radius in [9.0, 1.8] {
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: CGFloat(radius)))
                        for (flame, shading) in flames {
                            layer.fill(flame, with: shading)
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
            .darkFireWidgetGlass(cornerRadius: 16)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}


// MARK: - Dark Fire V4 Widget Glass

struct DarkFireWidgetGlass<S: InsettableShape>: ViewModifier {
    let shape: S

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    private func smokedGlass<V: View>(_ view: V) -> some View {
        if #available(iOS 26.0, *) {
            view.glassEffect(
                .regular.tint(Color.black.opacity(0.20)),
                in: shape
            )
        } else {
            view
        }
    }

    func body(content: Content) -> some View {
        if colorScheme != .dark ||
            reduceTransparency || contrast == .increased {
            content.background(shape.fill(Color.chart))
        } else {
            smokedGlass(content)
                .background {
                    ZStack {
                        shape.fill(Color(red: 0.025, green: 0.008, blue: 0.004))

                        GeometryReader { geo in
                            let w = geo.size.width
                            let h = geo.size.height

                            Canvas { context, size in
                                var flames: [(Path, GraphicsContext.Shading)] = []

                                for index in 0..<4 {
                                    let offset = CGFloat(index) * 0.08
                                    var flame = Path()

                                    flame.move(to: CGPoint(x: 0, y: h))

                                    flame.addCurve(
                                        to: CGPoint(x: w * (0.32 + offset), y: h),
                                        control1: CGPoint(x: w * 0.38, y: h * 0.48),
                                        control2: CGPoint(x: w * 0.02, y: h * (0.20 + offset))
                                    )

                                    flame.addCurve(
                                        to: CGPoint(x: 0, y: h * 0.42),
                                        control1: CGPoint(x: w * 0.12, y: h * 0.84),
                                        control2: CGPoint(x: w * 0.25, y: h * 0.60)
                                    )

                                    flame.closeSubpath()

                                    let shading = GraphicsContext.Shading.linearGradient(
                                        Gradient(colors: [
                                            Color.red.opacity(0.08),
                                            Color.red.opacity(0.55),
                                            Color.orange.opacity(0.80),
                                            Color.yellow.opacity(0.95)
                                        ]),
                                        startPoint: CGPoint(x: 0, y: h * 0.25),
                                        endPoint: CGPoint(x: w * 0.15, y: h)
                                    )

                                    flames.append((flame, shading))
                                }

                                context.drawLayer { layer in
                                    layer.addFilter(.blur(radius: 3))
                                    for (flame, shading) in flames {
                                        layer.fill(flame, with: shading)
                                    }
                                }

                                for (flame, shading) in flames {
                                    context.fill(flame, with: shading)
                                }
                            }
                            .overlay {
                                DarkFireAmbientBackground()
                                    .opacity(0.35)
                            }
                        }

                        shape.fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.20),
                                    Color.white.opacity(0.03),
                                    Color.clear,
                                    Color.clear
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.65),
                                Color(red: 1, green: 0.78, blue: 0.30),
                                Color.orange,
                                Color.red,
                                Color(red: 1, green: 0.60, blue: 0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.2
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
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

// MARK: - Dark Fire V4 Startup Logo

struct DarkFireStartupLogo: View {
    var flameSize: CGFloat = 110
    var titleSize: CGFloat = 42
    var flameRotation: Double = 0

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: flameSize, weight: .black))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.red, .orange, .yellow],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .orange.opacity(0.65), radius: 12)
                .rotationEffect(.degrees(flameRotation))

            HStack(spacing: 7) {
                Text("Trio")
                    .foregroundStyle(Color.white)

                Text("Boost")
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.orange, .red],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .font(.system(size: titleSize, weight: .black))
            .tracking(-1.3)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trio Boost")
    }
}
