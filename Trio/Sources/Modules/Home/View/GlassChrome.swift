import SwiftUI

/// Black Gold decorative colors. Never use these for a glucose, dose or device-state readout.
enum BlackGoldChrome {
    static let charcoal = Color(red: 0.045, green: 0.025, blue: 0.004)
    static let highlight = Color(red: 1, green: 0.97, blue: 0.69)
    static let champagne = Color(red: 1, green: 0.80, blue: 0.20)
    static let bronze = Color(red: 0.82, green: 0.39, blue: 0.015)
    static let smokedTop = Color(red: 0.022, green: 0.014, blue: 0.003)
    static let smokedBottom = Color.black
    static let gold = Color(red: 1, green: 0.75, blue: 0.08)
    static let ember = Color(red: 1, green: 0.49, blue: 0.015)

    static func metal(in scheme: ColorScheme) -> LinearGradient {
        LinearGradient(
            colors: scheme == .dark
                ? [highlight, gold, champagne, gold, bronze]
                : [Color(red: 0.51, green: 0.36, blue: 0.16), Color.tabBar],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    static var buttonMetal: LinearGradient {
        LinearGradient(
            colors: [highlight, Color(red: 1, green: 0.84, blue: 0.23), gold, ember, highlight],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

/// Machined bevel used by the Titanium Precision variant.
struct PrecisionBezel: InsettableShape {
    var cut: CGFloat = 12
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let c = max(0, min(cut - insetAmount * 0.6, min(r.width, r.height) / 2))
        var p = Path()
        p.addLines([
            CGPoint(x: r.minX + c, y: r.minY),
            CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY + c),
            CGPoint(x: r.maxX, y: r.maxY - c), CGPoint(x: r.maxX - c, y: r.maxY),
            CGPoint(x: r.minX + c, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - c),
            CGPoint(x: r.minX, y: r.minY + c)
        ])
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> Self {
        var result = self
        result.insetAmount += amount
        return result
    }
}

/// Fine satin striations with no raster assets or animation. Decorative only.
struct PrecisionBrushedMetal: View {
    var body: some View {
        Canvas { context, size in
            for index in stride(from: -Int(size.height), through: Int(size.width), by: 3) {
                let x = CGFloat(index)
                var line = Path()
                line.move(to: CGPoint(x: x, y: size.height))
                line.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(line, with: .color(.white.opacity(index.isMultiple(of: 9) ? 0.037 : 0.014)), lineWidth: 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Four small decorative machined fasteners (not buttons).
private struct PrecisionFasteners: View {
    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 60 && geo.size.height > 44 {
                ForEach(0..<4) { i in
                    Circle()
                        .fill(BlackGoldChrome.buttonMetal)
                        .overlay {
                            Capsule().fill(BlackGoldChrome.charcoal)
                                .frame(width: 4, height: 0.8).rotationEffect(.degrees(-40))
                        }
                        .frame(width: 6, height: 6)
                        .position(x: i.isMultiple(of: 2) ? 13 : geo.size.width - 13,
                                  y: i < 2 ? 10 : geo.size.height - 10)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A luminous, brushed molten-gold edge. All layers are decorative; the solid
/// central stroke survives Increase Contrast and Reduce Transparency.
struct BlackGoldRim<S: InsettableShape>: View {
    let shape: S
    var intensity: Double = 1
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let line: CGFloat = contrast == .increased ? 2 : 1.65
        ZStack {
            if colorScheme == .dark {
                if contrast != .increased && !reduceTransparency {
                    shape.strokeBorder(BlackGoldChrome.ember.opacity(0.64 * intensity), lineWidth: 5)
                        .blur(radius: 5)
                    shape.strokeBorder(BlackGoldChrome.gold.opacity(0.80 * intensity), lineWidth: 2.8)
                        .blur(radius: 1.7)
                }
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: BlackGoldChrome.highlight, location: 0),
                            .init(color: BlackGoldChrome.gold, location: 0.23),
                            .init(color: Color(red: 1, green: 0.96, blue: 0.71), location: 0.47),
                            .init(color: BlackGoldChrome.gold, location: 0.66),
                            .init(color: BlackGoldChrome.highlight, location: 0.84),
                            .init(color: BlackGoldChrome.ember, location: 1)
                        ], startPoint: .topLeading, endPoint: .bottomTrailing
                    ).opacity(contrast == .increased ? 1 : max(0.75, intensity)),
                    lineWidth: line
                )
            } else {
                shape.strokeBorder(Color.tabBar.opacity(0.75), lineWidth: 1.2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Folded gold silk, using native paths rather than bitmap decoration. The
/// curve is confined to the screen margins and cannot obscure values.
private struct BlackGoldRibbonShape: Shape {
    var edgeOnly = false

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: -0.07 * w, y: -0.16 * h))
        p.addCurve(to: CGPoint(x: w * 1.08, y: h * 0.60),
                   control1: CGPoint(x: w * 0.52, y: h * 0.05),
                   control2: CGPoint(x: w * 0.47, y: h * 1.16))
        if !edgeOnly {
            p.addCurve(to: CGPoint(x: -0.07 * w, y: -0.16 * h),
                       control1: CGPoint(x: w * 0.55, y: h * 1.22),
                       control2: CGPoint(x: w * 0.55, y: h * 0.40))
            p.closeSubpath()
        }
        return p
    }
}

struct BlackGoldRibbon: View {
    var body: some View {
        ZStack {
            BlackGoldRibbonShape()
                .fill(
                    LinearGradient(
                        colors: [.clear, BlackGoldChrome.bronze.opacity(0.22), BlackGoldChrome.gold.opacity(0.85), BlackGoldChrome.ember.opacity(0.18), .black],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            BlackGoldRibbonShape(edgeOnly: true)
                .stroke(BlackGoldChrome.ember.opacity(0.65), lineWidth: 7)
                .blur(radius: 8)
            BlackGoldRibbonShape(edgeOnly: true)
                .stroke(
                    LinearGradient(colors: [.clear, BlackGoldChrome.ember, BlackGoldChrome.highlight, BlackGoldChrome.gold, .clear],
                                   startPoint: .leading, endPoint: .trailing),
                    lineWidth: 1.6
                )
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct BlackGoldHomeBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            GeometryReader { geo in
                ZStack(alignment: .topTrailing) {
                    Color.black
                    PrecisionBrushedMetal()
                    BlackGoldRibbon()
                        .frame(width: geo.size.width * 0.68, height: 108)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Shared chrome for the Home panels: real Liquid Glass on iOS 26,
/// material approximation below.
enum GlassChrome {
    /// Black Gold: sculpted, softer corners rather than a full capsule.
    static let panelCornerRadius: CGFloat = 18

    static var panelShape: PrecisionBezel {
        PrecisionBezel(cut: 9)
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
        } else if colorScheme == .dark {
            content.background(blackGoldPanel)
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

    /// Warm smoked obsidian glass. Active status panels keep their semantic-colored rims.
    private var blackGoldPanel: some View {
        ZStack {
            if let tint {
                GlassChrome.panelShape.fill(Color.black)
                GlassChrome.panelShape.fill(tint.opacity(tintOpacity))
                GlassChrome.panelShape.strokeBorder(tint.opacity(strokeOpacity), lineWidth: strokeWidth)
            } else if strokeOpacity > 0 {
                BlackGoldInstrumentPlate(quiet: false, radius: GlassChrome.panelCornerRadius)
            } else {
                GlassChrome.panelShape.fill(Color.black)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Opaque, higher-contrast panel used when transparency is reduced / contrast increased.
    private var opaquePanel: some View {
        GlassChrome.panelShape
            .fill(colorScheme == .dark ? BlackGoldChrome.smokedBottom : Color(.secondarySystemBackground))
            .overlay(GlassChrome.panelShape.fill((tint ?? .clear).opacity(min(tintOpacity * 1.5, 0.30))))
            .overlay(GlassChrome.panelShape.strokeBorder(
                (tint ?? (colorScheme == .dark ? BlackGoldChrome.gold : Color.primary)).opacity(max(strokeOpacity, 0.85)),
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

/// Opaque decorative plate behind the nonclinical dashboard chrome. Never
/// recolors the readings, covers a chart, or changes the control hit regions.
struct BlackGoldInstrumentPlate: View {
    var quiet = false
    var radius: CGFloat = 18
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = PrecisionBezel(cut: radius >= 16 ? 12 : 8)
        if colorScheme == .dark {
            ZStack {
                shape.fill(Color.black)
                if !quiet && contrast != .increased && !reduceTransparency {
                    shape.fill(LinearGradient(colors: [Color(white: 0.085), .black, Color(white: 0.065)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                    PrecisionBrushedMetal().clipShape(shape)

                    shape.fill(
                        RadialGradient(colors: [BlackGoldChrome.ember.opacity(0.44), BlackGoldChrome.gold.opacity(0.11), .clear],
                                       center: .topLeading, startRadius: 0, endRadius: 72)
                    )
                    shape.fill(
                        RadialGradient(colors: [BlackGoldChrome.gold.opacity(0.30), .clear],
                                       center: .bottomTrailing, startRadius: 0, endRadius: 64)
                    )
                }
                shape.strokeBorder(BlackGoldChrome.bronze.opacity(0.65), lineWidth: 4.5)
                shape.inset(by: 3.2).strokeBorder(BlackGoldChrome.highlight.opacity(0.70), lineWidth: 0.85)
                BlackGoldRim(shape: shape)
                if radius >= 16 { PrecisionFasteners() }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            shape.strokeBorder(Color.tabBar.opacity(contrast == .increased ? 0.9 : 0.30), lineWidth: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
