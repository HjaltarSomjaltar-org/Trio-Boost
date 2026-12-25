import LoopKit
import LoopKitUI
import SwiftUI

/// Flat V15 sensor lifecycle bar. The countdown fraction and state colors
/// match the previous arc; no sensor logic or thresholds change.
struct SensorLifecycleArcView: View {
    /// Elapsed fraction of the lifecycle phase (LoopKit `percentComplete`).
    let progress: Double
    let progressState: DeviceLifecycleProgressState

    /// Retained for compatibility with existing callers; V15 uses a 4pt bar.
    static let diameter: CGFloat = 146
    static let strokeWidth: CGFloat = 4

    private var arcColor: Color {
        switch progressState {
        case .critical:
            return Color.loopRed
        case .warning:
            return Color.orange
        case .dimmed,
             .normalCGM,
             .normalPump:
            return Color.loopGreen
        }
    }

    var body: some View {
        GeometryReader { geo in
            let remaining = 1 - max(0, min(1, progress))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.secondary.opacity(0.4))
                RoundedRectangle(cornerRadius: 2)
                    .fill(arcColor)
                    .frame(width: geo.size.width * CGFloat(remaining))
                    .animation(.easeInOut(duration: 0.25), value: progress)
            }
        }
        .frame(height: Self.strokeWidth)
        .allowsHitTesting(false)
        .accessibilityLabel(Text("Sensor lifecycle progress"))
        .accessibilityValue(Text(1 - max(0, min(1, progress)), format: .percent.precision(.fractionLength(0))))
    }
}

#Preview("Bar — progress states") {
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
