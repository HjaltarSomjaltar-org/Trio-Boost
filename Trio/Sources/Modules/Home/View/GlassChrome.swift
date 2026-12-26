import SwiftUI

/// Black Gold decorative colors. Never use these for a glucose, dose or device-state readout.
enum BlackGoldChrome {
    static let charcoal = Color(red: 0.075, green: 0.065, blue: 0.05)
    static let highlight = Color(red: 0.96, green: 0.87, blue: 0.69)
    static let champagne = Color(red: 0.80, green: 0.66, blue: 0.43)
    static let bronze = Color(red: 0.62, green: 0.45, blue: 0.25)
    static let smokedTop = Color(red: 0.082, green: 0.073, blue: 0.062)
    static let smokedBottom = Color(red: 0.022, green: 0.022, blue: 0.026)

    static func metal(in scheme: ColorScheme) -> LinearGradient {
        LinearGradient(
            colors: scheme == .dark
                ? [highlight, champagne, bronze]
                : [Color(red: 0.51, green: 0.36, blue: 0.16), Color.tabBar],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    static var buttonMetal: LinearGradient {
        LinearGradient(
            colors: [highlight, champagne, Color(red: 0.72, green: 0.54, blue: 0.32)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

/// Shared chrome for the Home panels: real Liquid Glass on iOS 26,
/// material approximation below.
enum GlassChrome {
    /// Black Gold: sculpted, softer corners rather than a full capsule.
    static let panelCornerRadius: CGFloat = 17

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
        GlassChrome.panelShape
            .fill(.ultraThinMaterial)
            .overlay(
                GlassChrome.panelShape.fill(
                    LinearGradient(
                        colors: [
                            BlackGoldChrome.smokedTop.opacity(0.96),
                            BlackGoldChrome.smokedBottom.opacity(0.97)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            )
            .overlay(GlassChrome.panelShape.fill((tint ?? .clear).opacity(tintOpacity)))
            .overlay {
                if let tint {
                    GlassChrome.panelShape.strokeBorder(tint.opacity(strokeOpacity), lineWidth: strokeWidth)
                } else {
                    GlassChrome.panelShape.strokeBorder(
                        BlackGoldChrome.metal(in: colorScheme).opacity(min(strokeOpacity * 1.35, 0.68)),
                        lineWidth: strokeWidth
                    )
                }
            }
            .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
    }

    /// Opaque, higher-contrast panel used when transparency is reduced / contrast increased.
    private var opaquePanel: some View {
        GlassChrome.panelShape
            .fill(colorScheme == .dark ? BlackGoldChrome.smokedBottom : Color(.secondarySystemBackground))
            .overlay(GlassChrome.panelShape.fill((tint ?? .clear).opacity(min(tintOpacity * 1.5, 0.30))))
            .overlay(GlassChrome.panelShape.strokeBorder(
                (tint ?? (colorScheme == .dark ? BlackGoldChrome.highlight : Color.primary)).opacity(max(strokeOpacity, 0.6)),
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

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if colorScheme == .dark {
            shape.fill(
                LinearGradient(
                    colors: quiet
                        ? [Color(red: 0.037, green: 0.033, blue: 0.028), BlackGoldChrome.smokedBottom]
                        : [BlackGoldChrome.smokedTop, BlackGoldChrome.smokedBottom, Color(red: 0.058, green: 0.047, blue: 0.036)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .overlay {
                shape.strokeBorder(
                    BlackGoldChrome.metal(in: colorScheme).opacity(contrast == .increased ? 0.9 : 0.48),
                    lineWidth: contrast == .increased ? 1.5 : 0.9
                )
            }
            .overlay {
                if contrast != .increased {
                    RoundedRectangle(cornerRadius: max(2, radius - 2), style: .continuous)
                        .strokeBorder(Color.white.opacity(0.055), lineWidth: 0.5)
                        .padding(3)
                }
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
