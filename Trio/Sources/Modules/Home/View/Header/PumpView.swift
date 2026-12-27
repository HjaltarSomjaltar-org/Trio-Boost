import CoreData
import SwiftUI

struct PumpView: View {
    let reservoir: Decimal?
    let name: String
    let expiresAtDate: Date?
    let activatedAtDate: Date?
    let timerDate: Date
    let pumpStatusHighlightMessage: String?
    let battery: [OpenAPS_Battery]
    @Environment(\.colorScheme) var colorScheme

    let NORMAL_PATCH_AGE = TimeInterval.hours(80)

    private var hourglassIcon: String {
        if activatedAtDate != nil { return "hourglass.badge.plus" }
        guard let expiration = expiresAtDate else { return "hourglass" }

        let hoursRemaining = expiration.timeIntervalSince(timerDate) / 3600

        switch hoursRemaining {
        case 60 ... 72:
            return "hourglass.bottomhalf.filled"
        case 12 ..< 60:
            return "hourglass"
        case -8 ..< 12:
            return "hourglass.tophalf.filled"
        default:
            return "hourglass"
        }
    }

    var body: some View {
        if let pumpStatusHighlightMessage = pumpStatusHighlightMessage { // display message instead pump info
            VStack(alignment: .center) {
                Text(pumpStatusHighlightMessage).font(.footnote).fontWeight(.bold)
                    .multilineTextAlignment(.center).frame(maxWidth: /*@START_MENU_TOKEN@*/ .infinity/*@END_MENU_TOKEN@*/)
            }.frame(maxWidth: 100)
        } else {
            HStack(alignment: .center, spacing: 5) {
                if reservoir != nil || !battery.isEmpty {
                    PrecisionPumpGlyph(tint: reservoir.map { $0 > 30 ? Color.primary : reservoirColor } ?? Color.primary)
                        .frame(width: 29, height: 35)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                if reservoir == nil && battery.isEmpty {
                    VStack(alignment: .center, spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "keyboard.onehanded.left")
                                .font(.body)
                                .imageScale(.large)
                        }
                        HStack(spacing: 4) {
                            Text("Add pump")
                                .font(.caption)
                                .bold()
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 100)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(alignment: .top)
                }
                if let reservoir = reservoir {
                    HStack(spacing: 2) {
                        if reservoir == 0xDEAD_BEEF {
                            Text("50+ " + String(localized: "U", comment: "Insulin unit"))
                                .font(.system(size: 16, weight: .semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        } else {
                            Text(
                                Formatter.integerFormatter
                                    .string(from: reservoir as NSNumber)! + String(localized: " U", comment: "Insulin unit")
                            )
                            .font(.system(size: 16, weight: .semibold))
                            .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                    }
                    .foregroundStyle(colorScheme == .dark && reservoir > 30 ? Color.white : reservoirColor)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Reservoir"))
                    .accessibilityValue(Text(reservoirAccessibilityValue))
                }

                if (battery.first?.display) != nil, let shouldBatteryDisplay = battery.first?.display, shouldBatteryDisplay {
                    HStack(spacing: 4) {
                        Image(systemName: "battery.100")
                            .font(.callout)
                            .foregroundStyle(batteryColor)
                        Text(((battery.first?.percent ?? 100) / 100).formatted(.wholePercent))
                            .font(.callout).fontWeight(.bold).monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Pump battery"))
                    .accessibilityValue(Text(batteryAccessibilityValue))
                }

                if let date = expiresAtDate {
                    PatchTimer(forDate: date)
                }
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    @ViewBuilder private func PatchTimer(forDate date: Date) -> some View {
        HStack(spacing: 4) {
            Image(systemName: hourglassIcon)
                .font(.caption2)
                .foregroundStyle(timerColor, timerColorSecondary)
                .symbolRenderingMode(.palette)

            let remainingTimeString = remainingTimeString(time: date.timeIntervalSince(timerDate))

            Text(remainingTimeString)
                .font(date.timeIntervalSince(timerDate) > 0 ? .caption2 : .caption)
                .fontWeight(.bold)
                .monospacedDigit()
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(
                    // Narrow frame so "Replace pod" wraps to 2 lines.
                    maxWidth: date.timeIntervalSince(timerDate) > 0 ? .infinity : 80,
                    alignment: .leading
                )
        }
        // aligns the stopwatch icon exactly with the first pixel of the reservoir icon
        .padding(.leading, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Pod expiration"))
        .accessibilityValue(Text(remainingTimeStringAccessible(time: date.timeIntervalSince(timerDate))))
    }

    private func remainingTimeString(time: TimeInterval) -> String {
        guard time > 0 else {
            return String(localized: "Replace pod", comment: "View/Header when pod expired")
        }
        return Duration.seconds(time).formattedTimeSpan(.largestTwoUnits)
    }

    /// Spoken remaining pod time, so VoiceOver doesn't read the compact "m" as "meters".
    private func remainingTimeStringAccessible(time: TimeInterval) -> String {
        guard time > 0 else {
            return String(localized: "Replace pod", comment: "View/Header when pod expired")
        }
        return Duration.seconds(time).formattedSpokenTimeSpan(.largestTwoUnits)
    }

    /// Reservoir amount plus a spoken severity word, so the color-coded low state is not lost.
    private var reservoirAccessibilityValue: String {
        guard let reservoir = reservoir else { return "" }
        let amount = reservoir == 0xDEAD_BEEF
            ? "50+ " + String(localized: "U", comment: "Insulin unit")
            : (Formatter.integerFormatter.string(from: reservoir as NSNumber) ?? "0")
            + " " + String(localized: "U", comment: "Insulin unit")
        switch reservoir {
        case ...10:
            return amount + ", " + String(localized: "low", comment: "Accessibility: reservoir severity")
        case ...30:
            return amount + ", " + String(localized: "getting low", comment: "Accessibility: reservoir severity")
        default:
            return amount
        }
    }

    /// Battery percentage plus a spoken severity word mirroring `batteryColor`.
    private var batteryAccessibilityValue: String {
        let value = ((battery.first?.percent ?? 100) / 100).formatted(.wholePercent)
        switch battery.first?.percent {
        case .some(...10):
            return value + ", " + String(localized: "low", comment: "Accessibility: battery severity")
        case .some(...20):
            return value + ", " + String(localized: "getting low", comment: "Accessibility: battery severity")
        default:
            return value
        }
    }

    private var batteryColor: Color {
        guard let battery = battery.first else {
            return .gray
        }

        switch battery.percent {
        case ...10:
            return Color.loopRed
        case ...20:
            return Color.orange
        default:
            return Color.loopGreen
        }
    }

    private var reservoirColor: Color {
        guard let reservoir = reservoir else {
            return .gray
        }

        switch reservoir {
        case ...10:
            return Color.loopRed
        case ...30:
            return Color.orange
        default:
            return Color.insulin
        }
    }

    private var timerColor: Color {
        if let activatedAt = activatedAtDate {
            return abs(activatedAt.timeIntervalSinceNow) > NORMAL_PATCH_AGE ? Color.yellow : Color.loopGreen
        }

        guard let expiresAt = expiresAtDate else {
            return .gray
        }

        let time = expiresAt.timeIntervalSince(timerDate)

        switch time {
        case ...8.hours.timeInterval:
            return Color.loopRed
        case ...1.days.timeInterval:
            return Color.orange
        default:
            return Color.loopGreen
        }
    }

    private var timerColorSecondary: Color {
        if activatedAtDate != nil {
            return Color.gray
        }

        return Color.yellow
    }
}

// #Preview("message") {
//    PumpView(
//        reservoir: .constant(Decimal(10.0)),
//        battery: .constant(nil),
//        name: .constant("Pump test"),
//        expiresAtDate: .constant(Date().addingTimeInterval(24.hours)),
//        timerDate: .constant(Date()),
//        pumpStatusHighlightMessage: .constant("⚠️\n Insulin suspended")
//    )
// }
//
// #Preview("pump reservoir") {
//    PumpView(
//        reservoir: .constant(Decimal(40.0)),
//        battery: .constant(Battery(percent: 50, voltage: 2.0, string: BatteryState.normal, display: true)),
//        name: .constant("Pump test"),
//        expiresAtDate: .constant(nil),
//        timerDate: .constant(Date().addingTimeInterval(-24.hours)),
//        pumpStatusHighlightMessage: .constant(nil)
//    )
// }
//
// #Preview("pump expiration") {
//    PumpView(
//        reservoir: .constant(Decimal(10.0)),
//        battery: .constant(Battery(percent: 50, voltage: 2.0, string: BatteryState.normal, display: false)),
//        name: .constant("Pump test"),
//        expiresAtDate: .constant(Date().addingTimeInterval(2.hours)),
//        timerDate: .constant(Date().addingTimeInterval(2.hours)),
//        pumpStatusHighlightMessage: .constant(nil)
//    )
// }
//
// #Preview("no pump") {
//    PumpView(
//        reservoir: .constant(nil),
//        name: .constant(nil),
//        expiresAtDate: .constant(""),
//        timerDate: .constant(nil),
//        timeZone: .constant(Date()),
//        pumpStatusHighlightMessage: .constant(nil)
//    )
// }

/// Machined titanium pump silhouette; decorative only. The reservoir
/// readout and warning tint remain the actual pump state.
private struct PrecisionPumpGlyph: View {
    let tint: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let outline = LinearGradient(
                colors: [tint.opacity(0.65), tint, tint.opacity(0.80)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            let face = LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(white: 0.28), Color(white: 0.08), Color(white: 0.16)]
                    : [Color(white: 0.93), Color(white: 0.75)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            ZStack(alignment: .topLeading) {
                // Bevelled main body with a lower pod-shaped foot.
                let housing = Path { p in
                    p.move(to: CGPoint(x: w * 0.18, y: h * 0.10))
                    p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.10))
                    p.addQuadCurve(to: CGPoint(x: w * 0.94, y: h * 0.20),
                                   control: CGPoint(x: w * 0.94, y: h * 0.10))
                    p.addLine(to: CGPoint(x: w * 0.94, y: h * 0.60))
                    p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.69),
                                   control: CGPoint(x: w * 0.94, y: h * 0.69))
                    p.addLine(to: CGPoint(x: w * 0.67, y: h * 0.69))
                    p.addLine(to: CGPoint(x: w * 0.67, y: h * 0.83))
                    p.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.94),
                                   control: CGPoint(x: w * 0.67, y: h * 0.94))
                    p.addLine(to: CGPoint(x: w * 0.25, y: h * 0.94))
                    p.addQuadCurve(to: CGPoint(x: w * 0.06, y: h * 0.78),
                                   control: CGPoint(x: w * 0.06, y: h * 0.94))
                    p.addLine(to: CGPoint(x: w * 0.06, y: h * 0.22))
                    p.addQuadCurve(to: CGPoint(x: w * 0.18, y: h * 0.10),
                                   control: CGPoint(x: w * 0.06, y: h * 0.10))
                    p.closeSubpath()
                }
                housing.fill(face)
                housing.stroke(outline, style: StrokeStyle(lineWidth: 1.65, lineJoin: .round))
                // Recessed, blank display. No simulated fill or quantity.
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.black.opacity(colorScheme == .dark ? 0.85 : 0.65))
                    .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(outline, lineWidth: 1.0) }
                    .frame(width: w * 0.66, height: h * 0.42)
                    .offset(x: w * 0.17, y: h * 0.20)
                RoundedRectangle(cornerRadius: 1)
                    .fill(tint.opacity(0.82))
                    .frame(width: w * 0.21, height: h * 0.065)
                    .offset(x: w * 0.40, y: h * 0.02)
                Capsule()
                    .fill(tint.opacity(0.48))
                    .frame(width: w * 0.22, height: 1)
                    .offset(x: w * 0.20, y: h * 0.79)
            }
        }
        .allowsHitTesting(false)
    }
}
