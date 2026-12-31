import SwiftUI
import UIKit
import Observation
import CoreImage

/// Shared observable presentation preference; independent of treatment settings.
@Observable final class BGTPThemeStore {
    static let shared = BGTPThemeStore()
    var selected: BGTPMetalTheme = .saved {
        didSet { UserDefaults.standard.set(selected.rawValue, forKey: BGTPMetalTheme.preferenceKey) }
    }
}

/// Black Gold decorative colors. Never use these for a glucose, dose or device-state readout.
enum BlackGoldChrome {
    // Neutral typography only; medical/status colors are deliberately separate.
    static var theme: BGTPMetalTheme { BGTPThemeStore.shared.selected }
    static var text: Color { theme.neutral() }
    static var mutedText: Color { theme.neutral(muted: true) }
    static func finish(_ r: Double, _ g: Double, _ b: Double) -> Color { theme.metal(r, g, b) }
    // Activity identity colors, not glucose or clinical status classifications.
    static let heartRate = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 1, green: 98.0 / 255, blue: 103.0 / 255, alpha: 1)
        }
        return UIColor(red: 177.0 / 255, green: 35.0 / 255, blue: 49.0 / 255, alpha: 1)
    })
    static let steps = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 67.0 / 255, green: 221.0 / 255, blue: 194.0 / 255, alpha: 1)
        }
        return UIColor(red: 0, green: 112.0 / 255, blue: 95.0 / 255, alpha: 1)
    })
    static let charcoal = Color(white: 0.045)
    static var highlight: Color { finish(0.99, 0.92, 0.71) }
    static var champagne: Color { finish(0.83, 0.67, 0.34) }
    static var bronze: Color { finish(0.53, 0.35, 0.12) }
    static let smokedTop = Color(white: 0.035)
    static let smokedBottom = Color.black
    static var gold: Color { finish(0.92, 0.73, 0.30) }
    static var ember: Color { finish(0.62, 0.41, 0.13) }

    static func metal(in scheme: ColorScheme) -> LinearGradient {
        LinearGradient(
            colors: scheme == .dark
                ? [highlight, gold, champagne, gold, bronze]
                : [BlackGoldChrome.finish(0.51, 0.36, 0.16), Color.tabBar],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    static var buttonMetal: LinearGradient {
        LinearGradient(
            colors: [highlight, champagne, gold, bronze, champagne],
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

/// Static, fine machined striations. Vary contrast and length so the surface
/// reads as brushed metal rather than a repeating diagonal wallpaper.
struct PrecisionBrushedMetal: View {
    var gold = false

    var body: some View {
        Canvas { context, size in
            let slope = size.width * 0.075
            let spacing: CGFloat = gold ? 0.85 : 1.15
            let count = Int((size.height + slope) / spacing)
            for index in 0...max(0, count) {
                let y = CGFloat(index) * spacing - slope
                let variation = Double((index * 37 + 13) % 97) / 96
                let dark = index.isMultiple(of: 3)
                let strength = gold ? 0.07 + variation * 0.19 : 0.017 + variation * 0.055
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y + slope))
                context.stroke(line, with: .color((dark ? Color.black : Color.white).opacity(strength)),
                               lineWidth: gold ? 0.48 : 0.42)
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
                        .overlay { PrecisionBrushedMetal(gold: true).clipShape(Circle()) }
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

/// The ordinary profile is represented by a machined gold plate. The
/// repeated micro-engraving conveys 100% profile only, not glucose, pump,
/// loop, or dosing status. The parent supplies the accessible state label.
struct PrecisionStandardProfilePlate: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = PrecisionBezel(cut: 9)
        ZStack {
            shape.fill(LinearGradient(
                colors: [
                    BlackGoldChrome.finish(0.43, 0.30, 0.14),
                    BlackGoldChrome.finish(0.77, 0.63, 0.36),
                    BlackGoldChrome.finish(0.57, 0.44, 0.22),
                    BlackGoldChrome.finish(0.84, 0.69, 0.40),
                    BlackGoldChrome.finish(0.45, 0.31, 0.15)
                ], startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            PrecisionBrushedMetal(gold: true)
                .clipShape(shape)
            PrecisionProfileEngraving()
                .clipShape(shape.inset(by: 3))
            shape.strokeBorder(
                LinearGradient(
                    colors: [BlackGoldChrome.highlight, BlackGoldChrome.bronze,
                             BlackGoldChrome.champagne, BlackGoldChrome.highlight],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ), lineWidth: 2
            )
            shape.inset(by: 2.5).strokeBorder(Color.black.opacity(0.35), lineWidth: 0.6)
            PrecisionFasteners()
            HStack(spacing: 8) {
                // In accessibility presentation modes retain a legible
                // textual state instead of relying on the microtext.
                if contrast == .increased || dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("No Active Adjustment")
                            .font(.subheadline.weight(.semibold))
                        Text("Profile at \(1.0.formatted(.wholePercent))")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(BlackGoldChrome.finish(0.91, 0.79, 0.54), in: Capsule())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(BlackGoldChrome.finish(0.22, 0.14, 0.055))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 19)
        }
    }
}

/// A static micro-engraving, not a series of live text widgets. Drawing
/// the two resolved glyphs produces a recessed, brushed inscription without
/// animating or adding individual accessibility elements.
private struct PrecisionProfileEngraving: View {
    var body: some View {
        Canvas { originalContext, size in
            var context = originalContext
            let angle = 32.0 * Double.pi / 180.0
            let c = CGFloat(cos(angle))
            let s = CGFloat(sin(angle))
            let halfWidth = (size.width * c + size.height * s) / 2 + 22
            let halfHeight = (size.width * s + size.height * c) / 2 + 9
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.rotate(by: .degrees(-32))
            let glyph = Text(verbatim: "100%")
                .font(.system(size: 5.5, weight: .medium, design: .monospaced))
            let shadow = context.resolve(glyph.foregroundColor(BlackGoldChrome.finish(0.24, 0.16, 0.07).opacity(0.53)))
            let highlight = context.resolve(glyph.foregroundColor(BlackGoldChrome.highlight.opacity(0.27)))
            for row in -Int(ceil(halfHeight / 9))...Int(ceil(halfHeight / 9)) {
                let y = CGFloat(row) * 9
                let stagger: CGFloat = row.isMultiple(of: 2) ? 0 : 11
                for column in -Int(ceil(halfWidth / 22))...Int(ceil(halfWidth / 22)) {
                    let x = CGFloat(column) * 22 + stagger
                    context.draw(highlight, at: CGPoint(x: x, y: y + 0.45))
                    context.draw(shadow, at: CGPoint(x: x, y: y))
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
    var bandWidth: CGFloat = 3.2
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let line: CGFloat = contrast == .increased ? 1.8 : (bandWidth > 4 ? 1.2 : 1.05)
        ZStack {
            if colorScheme == .dark {
                // Deep satin-gold bevel, with crisp highlights confined to its edge.
                // Keep the solid metal band in accessibility modes, but omit its grain.
                if (contrast != .increased && !reduceTransparency) || bandWidth > 4 {
                    shape.strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: BlackGoldChrome.bronze, location: 0),
                                .init(color: BlackGoldChrome.champagne, location: 0.18),
                                .init(color: BlackGoldChrome.highlight, location: 0.29),
                                .init(color: BlackGoldChrome.bronze, location: 0.40),
                                .init(color: BlackGoldChrome.gold, location: 0.62),
                                .init(color: BlackGoldChrome.champagne, location: 0.75),
                                .init(color: BlackGoldChrome.bronze, location: 1)
                            ], startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: bandWidth
                    )
                    if contrast != .increased && !reduceTransparency {
                        PrecisionBrushedMetal(gold: true)
                            .mask { shape.strokeBorder(Color.white, lineWidth: bandWidth) }
                    }
                    if bandWidth > 4 {
                        shape.inset(by: bandWidth - 1.0)
                            .strokeBorder(BlackGoldChrome.charcoal.opacity(0.85), lineWidth: 0.65)
                        shape.inset(by: bandWidth - 1.85)
                            .strokeBorder(
                                LinearGradient(colors: [BlackGoldChrome.highlight, BlackGoldChrome.bronze,
                                                        BlackGoldChrome.highlight, BlackGoldChrome.gold],
                                               startPoint: .topTrailing, endPoint: .bottomLeading),
                                lineWidth: 0.65
                            )
                    }
                }
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: BlackGoldChrome.bronze, location: 0),
                            .init(color: BlackGoldChrome.champagne, location: 0.13),
                            .init(color: BlackGoldChrome.highlight, location: 0.20),
                            .init(color: BlackGoldChrome.bronze, location: 0.26),
                            .init(color: BlackGoldChrome.gold, location: 0.49),
                            .init(color: BlackGoldChrome.highlight, location: 0.56),
                            .init(color: BlackGoldChrome.bronze, location: 0.63),
                            .init(color: BlackGoldChrome.champagne, location: 0.81),
                            .init(color: BlackGoldChrome.highlight, location: 0.90),
                            .init(color: BlackGoldChrome.bronze, location: 1)
                        ], startPoint: .topLeading, endPoint: .bottomTrailing
                    ).opacity(contrast == .increased ? 1 : max(0.65, intensity)),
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
    var secondary = false

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: -0.07 * w, y: 0.94 * h))
        p.addCurve(to: CGPoint(x: w * 0.48, y: h * 0.57),
                   control1: CGPoint(x: w * 0.13, y: h * 0.76),
                   control2: CGPoint(x: w * 0.30, y: h * 0.53))
        if secondary {
            p.addCurve(to: CGPoint(x: w * 1.08, y: h * 0.43),
                       control1: CGPoint(x: w * 0.71, y: h * 0.72),
                       control2: CGPoint(x: w * 0.87, y: h * 0.57))
        } else {
            p.addCurve(to: CGPoint(x: w * 1.08, y: -0.36 * h),
                       control1: CGPoint(x: w * 0.74, y: h * 0.51),
                       control2: CGPoint(x: w * 0.84, y: h * 0.03))
        }
        if !edgeOnly {
            let outerY: CGFloat = secondary ? 0.59 : -0.16
            p.addLine(to: CGPoint(x: w * 1.08, y: outerY * h))
            p.addCurve(to: CGPoint(x: w * 0.48, y: h * 0.64),
                       control1: CGPoint(x: w * 0.86, y: (secondary ? 0.76 : 0.22) * h),
                       control2: CGPoint(x: w * 0.70, y: h * 0.71))
            p.addCurve(to: CGPoint(x: -0.07 * w, y: 0.94 * h),
                       control1: CGPoint(x: w * 0.30, y: h * 0.58),
                       control2: CGPoint(x: w * 0.13, y: h * 0.77))
            p.closeSubpath()
        }
        return p
    }
}

/// Two illuminated folds with local gold reflections, not a uniform glowing
/// outline. Static and decorative so neither CGM data nor input is affected.
struct BlackGoldRibbon: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var silk: LinearGradient {
        LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: BlackGoldChrome.bronze.opacity(0.12), location: 0.28),
            .init(color: BlackGoldChrome.gold.opacity(0.28), location: 0.48),
            .init(color: BlackGoldChrome.highlight.opacity(0.50), location: 0.65),
            .init(color: BlackGoldChrome.ember.opacity(0.25), location: 0.83),
            .init(color: .clear, location: 1)
        ], startPoint: .leading, endPoint: .trailing)
    }

    private var seam: LinearGradient {
        LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: BlackGoldChrome.bronze.opacity(0.35), location: 0.28),
            .init(color: BlackGoldChrome.gold, location: 0.52),
            .init(color: BlackGoldChrome.highlight, location: 0.70),
            .init(color: BlackGoldChrome.gold.opacity(0.5), location: 0.88),
            .init(color: .clear, location: 1)
        ], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        if colorScheme == .dark && contrast != .increased && !reduceTransparency {
            ZStack {
                BlackGoldRibbonShape(secondary: true).fill(silk).opacity(0.75)
                BlackGoldRibbonShape().fill(silk)
                // A broad, soft reflection at the fold, localized by the gradient.
                BlackGoldRibbonShape(edgeOnly: true)
                    .stroke(seam.opacity(0.24), lineWidth: 7)
                    .blur(radius: 5)
                BlackGoldRibbonShape(edgeOnly: true, secondary: true)
                    .stroke(seam.opacity(0.15), lineWidth: 4)
                    .blur(radius: 3)
                BlackGoldRibbonShape(edgeOnly: true)
                    .stroke(seam, lineWidth: 1.1)
                BlackGoldRibbonShape(edgeOnly: true, secondary: true)
                    .stroke(seam.opacity(0.85), lineWidth: 0.75)
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A broad, curved specular reflection on satin metal, kept significantly
/// dimmer than the gold edges and the clinical labels.
private struct PrecisionMetalSheenShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.37, y: h))
        p.addQuadCurve(to: CGPoint(x: w * 0.76, y: 0),
                       control: CGPoint(x: w * 0.58, y: h * 0.34))
        p.addLine(to: CGPoint(x: w * 0.94, y: 0))
        p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h),
                       control: CGPoint(x: w * 0.78, y: h * 0.59))
        p.closeSubpath()
        return p
    }
}

struct PrecisionMetalSheen: View {
    var body: some View {
        PrecisionMetalSheenShape()
            .fill(LinearGradient(colors: [.clear, Color.white.opacity(0.095), Color.white.opacity(0.045), .clear],
                                 startPoint: .topTrailing, endPoint: .bottomLeading))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Angled titanium shoulder across the upper-right brand strip. The seam
/// joins the upper edge of the main instrument frame, rather than forming
/// an extra dashboard control. Its decoration never participates in layout.
private struct PrecisionHeaderCornerShape: Shape {
    var edgeOnly = false

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h))
        path.addLine(to: CGPoint(x: w * 0.05, y: h))
        path.addQuadCurve(to: CGPoint(x: w * 0.13, y: h * 0.91),
                          control: CGPoint(x: w * 0.08, y: h))
        path.addLine(to: CGPoint(x: w * 0.53, y: h * 0.08))
        path.addQuadCurve(to: CGPoint(x: w * 0.62, y: 0),
                          control: CGPoint(x: w * 0.57, y: 0))
        path.addLine(to: CGPoint(x: w, y: 0))
        if !edgeOnly {
            path.addLine(to: CGPoint(x: w, y: h))
            path.closeSubpath()
        }
        return path
    }
}

struct PrecisionHeaderCorner: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if colorScheme == .dark && contrast != .increased && !reduceTransparency {
            GeometryReader { geo in
                let shape = PrecisionHeaderCornerShape()
                let seam = PrecisionHeaderCornerShape(edgeOnly: true)
                ZStack {
                    shape.fill(LinearGradient(
                        stops: [
                            .init(color: Color(white: 0.04), location: 0),
                            .init(color: Color(white: 0.20), location: 0.30),
                            .init(color: Color(white: 0.10), location: 0.57),
                            .init(color: Color(white: 0.045), location: 1)
                        ], startPoint: .topTrailing, endPoint: .bottomLeading
                    ))
                    PrecisionBrushedMetal()
                        .clipShape(shape)
                    // Keep the bevel as a crisp, polished seam, not a halo.
                    seam.stroke(
                        LinearGradient(colors: [BlackGoldChrome.bronze, BlackGoldChrome.highlight,
                                                BlackGoldChrome.gold, BlackGoldChrome.champagne],
                                       startPoint: .bottomLeading, endPoint: .topTrailing),
                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                    )
                    // Recessed gold screw head, with a machined diagonal slot.
                    Circle()
                        .fill(BlackGoldChrome.charcoal)
                        .overlay {
                            Circle()
                                .fill(LinearGradient(
                                    colors: [BlackGoldChrome.highlight, BlackGoldChrome.gold,
                                             BlackGoldChrome.bronze, BlackGoldChrome.champagne],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ))
                                .padding(1)
                        }
                        .overlay {
                            Capsule()
                                .fill(BlackGoldChrome.charcoal)
                                .frame(width: 6.5, height: 1.5)
                                .rotationEffect(.degrees(-40))
                        }
                        .overlay {
                            Circle().strokeBorder(BlackGoldChrome.highlight.opacity(0.65), lineWidth: 0.6)
                        }
                        .frame(width: 11, height: 11)
                        .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1)
                        .position(x: max(geo.size.width - 19, 0), y: geo.size.height * 0.39)
                }
                .clipped()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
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
                        .frame(width: geo.size.width * 0.74, height: 108)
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

/// Nearly-black horizontal satin grain for the plot enclosure. The
/// strongest reflections are on the top and bottom of the metal panel;
/// the actual plotted marks, thresholds and tick labels are above this fill.
private struct PrecisionChartSatin: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: Color(white: 0.095), location: 0),
                .init(color: Color(white: 0.048), location: 0.13),
                .init(color: Color(white: 0.019), location: 0.29),
                .init(color: Color(white: 0.012), location: 0.60),
                .init(color: Color(white: 0.025), location: 0.86),
                .init(color: Color(white: 0.066), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let spacing: CGFloat = 0.9
                let count = max(0, Int(size.height / spacing))
                for index in 0...count {
                    let y = CGFloat(index) * spacing
                    let fraction = Double(y / size.height)
                    let top = max(0, 1 - fraction * 3.8)
                    let bottom = max(0, 1 - (1 - fraction) * 5.2)
                    let strength = 0.008 + 0.065 * top + 0.030 * bottom
                    let variation = Double((index * 37 + 13) % 97) / 96
                    let start = CGFloat((index * 29) % 37) / 100 * size.width
                    let length = size.width * (0.50 + CGFloat((index * 11) % 43) / 100)
                    var line = Path()
                    line.move(to: CGPoint(x: start, y: y))
                    line.addLine(to: CGPoint(x: min(size.width, start + length), y: y))
                    context.stroke(
                        line,
                        with: .color((index.isMultiple(of: 3) ? Color.black : Color.white)
                            .opacity(strength * (0.4 + 0.6 * variation))),
                        lineWidth: 0.45
                    )
                }
            }
            // Soft specular band on the brushed upper shoulder; fades before
            // the central glucose pane rather than creating bright stripes.
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: Color.white.opacity(0.055), location: 0.08),
                .init(color: .clear, location: 0.22),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Opaque decorative plate behind the nonclinical dashboard chrome. Never
/// recolors the readings, covers a chart, or changes the control hit regions.
struct BlackGoldInstrumentPlate: View {
    var quiet = false
    var radius: CGFloat = 18
    var primaryFrame = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = PrecisionBezel(cut: radius >= 16 ? 12 : 8)
        if colorScheme == .dark {
            ZStack {
                shape.fill(Color.black)
                if quiet && contrast != .increased && !reduceTransparency {
                    PrecisionChartSatin().clipShape(shape)
                } else if !quiet && contrast != .increased && !reduceTransparency {
                    shape.fill(LinearGradient(
                        colors: [Color(white: 0.105), Color(white: 0.032), Color(white: 0.018), Color(white: 0.09)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    PrecisionBrushedMetal().clipShape(shape)
                    shape.fill(LinearGradient(colors: [.clear, Color.white.opacity(0.055), .clear],
                                              startPoint: .leading, endPoint: .trailing))
                    PrecisionMetalSheen().clipShape(shape)
                }
                let wideBevel: CGFloat = primaryFrame ? 2.5 : 1.2
                shape.strokeBorder(
                    LinearGradient(colors: [BlackGoldChrome.bronze, BlackGoldChrome.gold, BlackGoldChrome.bronze,
                                            BlackGoldChrome.champagne, BlackGoldChrome.bronze],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: wideBevel
                )
                BlackGoldRim(shape: shape, bandWidth: primaryFrame ? 5.2 : 1.6)
                if primaryFrame { PrecisionFasteners() }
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

/// Satin graphite on the native settings rows. The Form still owns its
/// clipping, separators, controls, navigation, and accessibility behavior.
struct PrecisionSettingsRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if colorScheme == .dark && contrast != .increased && !reduceTransparency {
            ZStack {
                LinearGradient(colors: [Color(white: 0.115), Color(white: 0.042), Color(white: 0.085)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                PrecisionBrushedMetal().opacity(0.8)
                LinearGradient(colors: [BlackGoldChrome.champagne.opacity(0.08), .clear, .clear],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .overlay(alignment: .leading) {
                Rectangle().fill(BlackGoldChrome.buttonMetal).frame(width: 2)
            }
            .overlay(alignment: .trailing) {
                Rectangle().fill(BlackGoldChrome.buttonMetal).frame(width: 2)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(BlackGoldChrome.champagne.opacity(0.24)).frame(height: 0.6)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            Color.chart
        }
    }
}

/// Decorative icons for native menu navigation; neither the destination nor control changes.
struct PrecisionMenuLabel: View {
    let title: Text
    let screen: Screen
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var symbol: String {
        switch screen {
        case .devices, .pumpConfig: return "cpu"
        case .cgm: return "waveform.path.ecg"
        case .watch: return "applewatch"
        case .therapySettings, .therapyProfiles: return "heart.text.square"
        case .algorithmSettings, .autosensSettings, .dynamicISF: return "function"
        case .smbSettings, .basalProfileEditor: return "syringe"
        case .featureSettings, .algorithmAdvancedSettings: return "slider.horizontal.3"
        case .notificationSettings, .glucoseAlerts, .deviceAlarms: return "bell"
        case .alarmWindows, .calendarEventSettings: return "calendar"
        case .liveActivitySettings: return "waveform.path.ecg.rectangle"
        case .serviceSettings, .nighscoutConfig, .tidepoolConfig: return "link"
        case .healthkit: return "heart"
        case .unitsAndLimits: return "ruler"
        case .targetsEditor, .targetBehavior: return "scope"
        case .crEditor, .mealSettings: return "fork.knife"
        case .isfEditor: return "waveform.path"
        case .treatmentsSettings, .quickPickTreatmentsConfig: return "cross.case"
        case .bolusCalculatorConfig: return "number"
        case .shortcutsConfig: return "square.stack"
        case .remoteControlConfig: return "antenna.radiowaves.left.and.right"
        case .userInterfaceSettings, .iconConfig: return "paintpalette"
        case .appDiagnostics: return "stethoscope"
        default: return "gearshape"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            if colorScheme == .dark && contrast != .increased {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(BlackGoldChrome.metal(in: colorScheme))
                    .frame(width: 32, height: 32)
                    .background {
                        PrecisionBezel(cut: 6).fill(Color.black.opacity(0.55))
                    }
                    .overlay {
                        PrecisionBezel(cut: 6).strokeBorder(BlackGoldChrome.champagne.opacity(0.65), lineWidth: 0.8)
                    }
                    .accessibilityHidden(true)
            }
            title
                .foregroundStyle(BlackGoldChrome.text)
                .fontWeight(.medium)
        }
        .padding(.vertical, 2)
    }
}

struct PrecisionSettingsBackdrop: View {
    var body: some View {
        ZStack {
            Color.black
            LinearGradient(colors: [Color(white: 0.065), .black, Color(white: 0.045)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            PrecisionBrushedMetal().opacity(0.55)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}


/// Individual chamfered cards for native lists. The List still owns swipe,
/// reorder, focus, selection, and accessibility; this is decoration only.
struct PrecisionListRowPlate: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            BlackGoldInstrumentPlate(quiet: false, radius: 8)
                .padding(.horizontal, 12)
                .padding(.vertical, 2)
        } else {
            Color.chart
        }
    }
}

/// Toolbar and acknowledgement buttons retain native Button actions and disabled state.
struct PrecisionActionButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(BlackGoldChrome.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                if colorScheme == .dark {
                    BlackGoldInstrumentPlate(quiet: false, radius: 8)
                } else {
                    PrecisionBezel(cut: 8).fill(Color(.secondarySystemBackground))
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1) : 0.45)
    }
}

/// Semantic state remains the dominant text/outline color, on a BGTP plate.
struct PrecisionStatusPlate: View {
    @Environment(\.colorScheme) private var colorScheme
    let color: Color
    var body: some View {
        ZStack {
            if colorScheme == .dark {
                BlackGoldInstrumentPlate(quiet: false, radius: 8)
            } else {
                PrecisionBezel(cut: 8).fill(Color(.secondarySystemBackground))
            }
            PrecisionBezel(cut: 8).fill(color.opacity(0.10))
            PrecisionBezel(cut: 8).inset(by: 3)
                .strokeBorder(color.opacity(0.75), lineWidth: 0.8)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Recolor only warm metallic artwork pixels, retaining the original emblem geometry,
/// transparency and non-metallic blue detail. The OS launch storyboard remains static.
struct BGTPLaunchLogo: View {
    private static let variants: [BGTPMetalTheme: UIImage] = {
        guard let source = UIImage(named: "bgtpLaunchLogo"), let ci = CIImage(image: source) else { return [:] }
        let kernel = CIColorKernel(source: """
            kernel vec4 metalFinish(__sample p, vec3 tint) {
                vec4 c = unpremultiply(p);
                float warm = smoothstep(0.06, 0.19, c.r - c.b)
                    * step(c.g, c.r) * step(c.b, c.g);
                float v = dot(c.rgb, vec3(0.30, 0.59, 0.11));
                c.rgb = mix(c.rgb, clamp(v * tint, 0.0, 1.0), warm);
                return premultiply(c);
            }
            """)
        let context = CIContext()
        var images: [BGTPMetalTheme: UIImage] = [.blackGold: source]
        let tints: [BGTPMetalTheme: CIVector] = [
            .platinumGraphite: CIVector(x: 1.0, y: 1.015, z: 1.035),
            .titaniumIce: CIVector(x: 0.89, y: 1.055, z: 1.15),
            .silverChampagne: CIVector(x: 1.07, y: 1.04, z: 0.97)
        ]
        for (finish, tint) in tints {
            if let output = kernel?.apply(extent: ci.extent, arguments: [ci, tint]),
               let rendered = context.createCGImage(output, from: ci.extent) {
                images[finish] = UIImage(cgImage: rendered, scale: source.scale, orientation: source.imageOrientation)
            }
        }
        return images
    }()

    static var image: Image {
        if let uiImage = variants[BlackGoldChrome.theme] { return Image(uiImage: uiImage) }
        return Image("bgtpLaunchLogo")
    }

    var body: some View { Self.image.resizable() }
}
