import LoopKit
import LoopKitUI
import SwiftUI

/// Concentric outer ring around the glucose bobble that counts down: the arc
/// starts full and drains back toward 12 o'clock as the phase elapses, since
/// warmup, grace period, and lifetime are all countdowns. A faint track stays
/// behind the arc so the footprint remains visible when nearly depleted.
struct SensorLifecycleArcView: View {
    /// Elapsed fraction of the lifecycle phase (LoopKit `percentComplete`).
    let progress: Double
    let progressState: DeviceLifecycleProgressState
    var displayDiameter: CGFloat = 146
    private var lineWidth: CGFloat { displayDiameter < 40 ? 2 : Self.strokeWidth }

    /// Outer diameter — bobble is ~130pt; arc sits 10pt outside the ring stroke.
    static let diameter: CGFloat = 146
    static let strokeWidth: CGFloat = 4

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Silver is decorative; the original lifecycle warning/critical color remains
    /// on the status/countdown tag rendered by CurrentGlucoseView.
    private var silver: LinearGradient {
        let colors: [Color] = colorScheme == .dark
            ? [Color.white, Color(red: 0.79, green: 0.82, blue: 0.86),
               Color(red: 0.59, green: 0.64, blue: 0.71), Color.white]
            : [Color(red: 0.34, green: 0.37, blue: 0.42),
               Color(red: 0.58, green: 0.61, blue: 0.66),
               Color(red: 0.29, green: 0.32, blue: 0.37)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(contrast == .increased ? 0.65 : 0.34), lineWidth: lineWidth)

            if colorScheme == .dark && contrast != .increased && !reduceTransparency {
                Circle()
                    .trim(from: 0, to: 1 - max(0, min(1, progress)))
                    .stroke(Color.white.opacity(0.36), style: StrokeStyle(lineWidth: lineWidth + 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .scaleEffect(x: -1)
                    .blur(radius: 2)
                    .animation(.easeInOut(duration: 0.25), value: progress)
            }

            Circle()
                .trim(from: 0, to: 1 - max(0, min(1, progress)))
                .stroke(silver, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // mirror: the arc extends counterclockwise and drains back into 12 o'clock
                .scaleEffect(x: -1)
                .animation(.easeInOut(duration: 0.25), value: progress)
        }
        .frame(width: displayDiameter, height: displayDiameter)
        .allowsHitTesting(false)
    }
}


/// Compact ten-day remaining-life ruler for a *time-based* CGM. The caller
/// supplies the remaining fraction derived from the driver's actual expiry;
/// this never tracks transmitter battery, dosing, or glucose freshness.
struct PrecisionCGMLifecycleMeter: View {
    let remainingFraction: Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var fraction: Double {
        remainingFraction.isFinite ? min(1, max(0, remainingFraction)) : 0
    }

    /// Interpolates the approved champagne-gold and silver endpoints continuously.
    static func metalColor(_ fraction: Double, in scheme: ColorScheme) -> Color {
        let f = fraction.isFinite ? min(1, max(0, fraction)) : 0
        let silver = scheme == .dark ? (223.0, 226.0, 231.0) : (85.0, 91.0, 101.0)
        let gold = scheme == .dark ? (233.0, 190.0, 88.0) : (145.0, 103.0, 28.0)
        return Color(red: (silver.0 + (gold.0 - silver.0) * f) / 255,
                     green: (silver.1 + (gold.1 - silver.1) * f) / 255,
                     blue: (silver.2 + (gold.2 - silver.2) * f) / 255)
    }

    private var metal: Color { Self.metalColor(fraction, in: colorScheme) }

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<10) { index in
                let fill = min(1, max(0, fraction * 10 - Double(index)))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 0.5)
                            .fill(Color.secondary.opacity(contrast == .increased ? 0.60 : 0.30))
                        if fill > 0 {
                            RoundedRectangle(cornerRadius: 0.5)
                                .fill(LinearGradient(
                                    colors: [metal, metal.opacity(0.75), metal],
                                    startPoint: .top, endPoint: .bottom
                                ))
                                .frame(width: geo.size.width * CGFloat(fill))
                        }
                    }
                    .clipped()
                }
            }
        }
        .frame(width: 47, height: 6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview("Arc — progress states") {
    VStack(spacing: 24) {
        SensorLifecycleArcView(progress: 0.15, progressState: .normalCGM) // nearly full
        SensorLifecycleArcView(progress: 0.55, progressState: .normalCGM)
        SensorLifecycleArcView(progress: 0.92, progressState: .warning) // almost drained
        SensorLifecycleArcView(progress: 1.0, progressState: .critical) // track only
    }
    .padding(40)
    .background(Color.black)
    .preferredColorScheme(.dark)
}
