import SwiftUI

struct BolusProgressBar: View {
    let progress: Decimal

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.25))
                Capsule()
                    .fill(LinearGradient(colors: [
                        Color(red: 0.40, green: 0.79, blue: 1.0),
                        Color(red: 0.10, green: 0.49, blue: 0.96)
                    ], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * min(max(CGFloat(progress), 0), 1))
                    .animation(.easeInOut(duration: 0.25), value: progress)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
