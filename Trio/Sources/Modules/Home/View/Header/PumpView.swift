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
                    PrecisionPumpGlyph()
                        .foregroundStyle(reservoir.map { $0 > 30 ? Color.primary : reservoirColor } ?? Color.primary)
                        .frame(width: 25, height: 31)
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
                                .font(.subheadline)
                                .fontWeight(.bold)
                                .fontDesign(.rounded)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        } else {
                            Text(
                                Formatter.integerFormatter
                                    .string(from: reservoir as NSNumber)! + String(localized: " U", comment: "Insulin unit")
                            )
                            .font(.callout)
                            .fontWeight(.bold)
                            .fontDesign(.rounded)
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
                            .font(.callout).fontWeight(.bold).fontDesign(.rounded)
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
                .fontDesign(.rounded)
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

/// Original-pump-inspired double outline, drawn natively; not a new icon asset
/// or a representation of reservoir quantity.
private struct PrecisionPumpGlyph: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.15))
                    .frame(width: w * 0.79, height: h * 0.72)
                    .offset(x: 0, y: h * 0.22)
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.35))
                    .frame(width: w * 0.85, height: h * 0.67)
                    .offset(x: w * 0.13, y: h * 0.07)
                RoundedRectangle(cornerRadius: 2.5)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.0))
                    .frame(width: w * 0.62, height: h * 0.43)
                    .offset(x: w * 0.24, y: h * 0.18)
                RoundedRectangle(cornerRadius: 1)
                    .strokeBorder(style: StrokeStyle(lineWidth: 0.9))
                    .frame(width: w * 0.23, height: h * 0.13)
                    .offset(x: w * 0.43, y: 0)
            }
        }
        .allowsHitTesting(false)
    }
}
