import SwiftUI

enum TitaniumPrecisionKind: Equatable {
    case panel, instrument, chart, navigation, key
}

/// The beveled, clipped-corner geometry is the same across the instrument
/// cluster and controls. No decorative rings surround the glucose value.
struct TitaniumPrecisionShape: Shape {
    var kind: TitaniumPrecisionKind = .panel

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        guard w > 0, h > 0 else { return Path() }
        let preferred: CGFloat = kind == .instrument || kind == .chart ? 15 : (kind == .key ? 10 : 9)
        let cut = min(preferred, min(w, h) * 0.22)
        let x = rect.minX, y = rect.minY, X = rect.maxX, Y = rect.maxY
        var p = Path()
        p.move(to: CGPoint(x: x + cut, y: y))
        p.addLine(to: CGPoint(x: X - cut, y: y))
        p.addLine(to: CGPoint(x: X, y: y + cut))
        p.addLine(to: CGPoint(x: X, y: Y - cut))
        p.addLine(to: CGPoint(x: X - cut, y: Y))
        p.addLine(to: CGPoint(x: x + cut, y: Y))
        p.addLine(to: CGPoint(x: x, y: Y - cut))
        p.addLine(to: CGPoint(x: x, y: y + cut))
        p.closeSubpath()
        return p
    }
}

struct TitaniumPrecisionLogo: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            ForEach(0..<3) { index in
                Ellipse()
                    .stroke(Color.black.opacity(0.9), lineWidth: max(2, size * 0.10))
                    .overlay {
                        Ellipse()
                            .stroke(
                                LinearGradient(colors: [
                                    Color(white: 0.90), Color(white: 0.38),
                                    Color(white: 0.72), Color(white: 0.20)
                                ], startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: max(1.3, size * 0.065)
                            )
                    }
                    .frame(width: size * 0.45, height: size * 0.67)
                    .offset(y: -size * 0.10)
                    .rotationEffect(.degrees(Double(index) * 120))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct TitaniumPrecisionRivet: View {
    var body: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.75))
            Circle().fill(
                LinearGradient(colors: [Color(white: 0.67), Color(white: 0.20), Color(white: 0.48)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .padding(0.7)
            Capsule().fill(Color.black.opacity(0.88))
                .frame(width: 4.5, height: 1.0)
                .rotationEffect(.degrees(-40))
        }
        .frame(width: 7, height: 7)
        .accessibilityHidden(true)
    }
}

struct TitaniumPrecisionAmbient: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("ambientFireIntensity") private var texture = LiquidFireConfiguration.ambientIntensity
    @AppStorage("fireReflections") private var sheen = LiquidFireConfiguration.reflectionsEnabled

    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.07), Color(white: 0.022), Color(white: 0.04)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .colorEffect(
                    ShaderLibrary.titaniumBrushedMetal(
                        .float2(geo.size),
                        .float(Float(max(0, min(1, texture)))),
                        .float(sheen ? (contrast == .increased ? 0.35 : 1.0) : 0.0),
                        .float(0)
                    )
                )
                .overlay(alignment: .topTrailing) {
                    // One engraved sloped plate seam, behind the title.
                    Path { p in
                        let w = geo.size.width, h = min(geo.size.height, 155)
                        p.move(to: CGPoint(x: w * 0.65, y: h * 0.90))
                        p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.21))
                        p.addLine(to: CGPoint(x: w, y: h * 0.21))
                    }
                    .stroke(Color.white.opacity(sheen ? 0.28 : 0.10), lineWidth: 0.8)
                }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A real machined-looking bezel, with a matte internal face. Entirely static:
/// no timeline/GPU animation is needed. A chart always uses a solid face.
struct TitaniumPrecisionSurface: View {
    var kind: TitaniumPrecisionKind = .panel
    var rimOnly = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("fireIntensity") private var texture = LiquidFireConfiguration.intensity
    @AppStorage("fireReflections") private var sheen = LiquidFireConfiguration.reflectionsEnabled

    private var shape: TitaniumPrecisionShape { TitaniumPrecisionShape(kind: kind) }
    private var detailed: Bool { kind == .chart || kind == .instrument }
    private var bevel: CGFloat { detailed ? 4.0 : (kind == .key ? 3.2 : 1.7) }
    private var prefersOpaque: Bool { reduceTransparency || contrast == .increased }

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 12 && geo.size.height > 12 {
                if colorScheme != .dark {
                    if !rimOnly {
                        shape.fill(colorScheme == .dark ? Color.black : Color.chart)
                            .overlay(shape.stroke(Color.primary.opacity(prefersOpaque ? 0.65 : 0.16), lineWidth: 1))
                    }
                } else {
                    surface(geo.size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func surface(_ size: CGSize) -> some View {
        let strength = max(0, min(1, texture))
        let faceSheen: Float = sheen ? (contrast == .increased ? 0.35 : 1.0) : 0.0
        let shader = ShaderLibrary.titaniumBrushedMetal(
            .float2(size), .float(Float(strength)), .float(sheen ? 1.0 : 0.0), .float(2)
        )
        return ZStack {
            if !rimOnly {
                shape.fill(Color.black)
                // Use a dark titanium base even if the device cannot draw the
                // Metal effect. It preserves alpha and never exposes a white card.
                shape.fill(
                    LinearGradient(
                        colors: [Color(white: 0.40), Color(white: 0.21), Color(white: 0.34)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .colorEffect(shader)
                if kind == .chart || kind == .instrument {
                    shape.fill(Color(white: kind == .chart ? 0.035 : 0.06))
                        .padding(bevel + 1.1)
                } else {
                    shape.fill(
                        LinearGradient(
                            colors: [Color(white: 0.10), Color(white: 0.045), Color(white: 0.07)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                        .colorEffect(
                            ShaderLibrary.titaniumBrushedMetal(
                                .float2(size), .float(Float(strength * 0.70)),
                                .float(faceSheen), .float(kind == .key ? 1.7 : 1.0)
                            )
                        )
                        .padding(bevel + 1.0)
                }
            }
            // Outer silver bevel, dark engraved seam, quieter inner highlight.
            shape.stroke(
                LinearGradient(colors: [
                    Color(white: sheen ? 0.79 : 0.38),
                    Color(white: 0.31), Color(white: 0.15),
                    Color(white: sheen ? 0.53 : 0.30)
                ], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: detailed ? 1.25 : 0.8
            )
            .padding(0.8)
            if contrast == .increased {
                shape.stroke(Color(white: 0.75), lineWidth: 1.4)
                    .padding(0.8)
            }
            shape.stroke(Color.black.opacity(0.9), lineWidth: 1.0)
                .padding(bevel + 0.7)
            shape.stroke(Color.white.opacity(sheen ? 0.24 : 0.10), lineWidth: 0.7)
                .padding(bevel + 2.0)
            if detailed && !rimOnly {
                VStack {
                    HStack {
                        TitaniumPrecisionRivet()
                        Spacer()
                        TitaniumPrecisionRivet()
                    }
                    Spacer()
                    HStack {
                        TitaniumPrecisionRivet()
                        Spacer()
                        TitaniumPrecisionRivet()
                    }
                }
                .padding(6)
            }
        }
    }
}

struct TitaniumPrecisionSeparator: View {
    var body: some View {
        Rectangle()
            .fill(
                LinearGradient(colors: [.clear, Color.white.opacity(0.33), Color.white.opacity(0.20), .clear],
                               startPoint: .top, endPoint: .bottom)
            )
            .frame(width: 1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
