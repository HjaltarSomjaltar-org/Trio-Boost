import Foundation
import SwiftUI
import UIKit

// MARK: - Zone C: meal panel (IOB / COB / delivery rate)

extension Home.RootView {
    /// Two states: the live IOB / COB / alarms row, and — while the chart is scrubbed — the
    /// readout for the selected point, which wins because it answers the same questions for a
    /// different instant without covering the data the finger is on. It renders from
    /// `chartReadoutDate`, not `chartSelection`, so a hole can't flicker the slot
    /// (see `updateChartReadout`).
    ///
    /// Both halves stay mounted and cross-fade on `opacity`. Swapping them with `if`/`else`
    /// left the exit to a removal transition, which never played: the row's root is a
    /// `ViewThatFits` and its background is a glass/material effect, and neither survives one
    /// — the readout blinked out while the arrival faded in normally. Opacity is a plain
    /// animatable value, so both directions animate.
    @ViewBuilder func mealPanel() -> some View {
        ZStack {
            liveMealPanel
                .opacity(isChartReadoutVisible ? 0 : 1)

            // Renders from the last resolved selection, which is deliberately not cleared on
            // decay: the row has to keep its values to fade out with, and it is invisible
            // (and untouchable) for as long as no readout is showing.
            if let readoutDate = chartReadoutDate,
               let selectedGlucose = ChartSelectionLookup.glucose(at: readoutDate, in: state.glucoseFromPersistence)
            {
                ChartSelectionRow(
                    selectedGlucose: selectedGlucose,
                    determination: chartReadoutDeterminationDate.flatMap {
                        ChartSelectionLookup.determination(at: $0, in: state.enactedAndNonEnactedDeterminations)
                    },
                    units: state.units,
                    highGlucose: state.highGlucose,
                    lowGlucose: state.lowGlucose,
                    currentGlucoseTarget: state.currentGlucoseTarget,
                    glucoseColorScheme: .dynamicColor,
                    isSmoothingEnabled: state.settingsManager.settings.smoothGlucose,
                    selectedHeartRate: chartActivityHistory.selectedHeartRate(at: selectedGlucose.date ?? readoutDate)?.value,
                    selectedStepsPerMinute: chartActivityHistory.selectedStepRate(at: selectedGlucose.date ?? readoutDate)?.value
                )
                .padding(.horizontal)
                .opacity(isChartReadoutVisible ? 1 : 0)
                .allowsHitTesting(isChartReadoutVisible)
            }
        }
    }

    /// Decays the readout instead of dropping it: readings and determinations have holes, and
    /// not the same ones, so each half remembers the last selection that resolved it and the
    /// slot only lets go once nothing has resolved for `ChartSelectionLookup.decay`. Run as
    /// `.task(id: chartSelection)`, so the next scrub step cancels a pending decay and
    /// crossing a hole never reaches the timeout.
    ///
    /// Only `isChartReadoutVisible` is cleared when it does let go; the dates it renders from
    /// stay, so the row keeps its values while fading out.
    ///
    /// `@MainActor` because the continuation after the decay sleep would otherwise resume off
    /// the main actor, writing view state from the wrong one.
    @MainActor func updateChartReadout() async {
        if let selection = chartSelection {
            var resolvedAnything = false

            if ChartSelectionLookup.glucose(at: selection, in: state.glucoseFromPersistence) != nil {
                chartReadoutDate = selection
                resolvedAnything = true
            }

            if ChartSelectionLookup.determination(
                at: selection,
                in: state.enactedAndNonEnactedDeterminations
            ) != nil {
                chartReadoutDeterminationDate = selection
                resolvedAnything = true
            } else if let held = chartReadoutDeterminationDate,
                      abs(held.timeIntervalSince(selection)) > ChartSelectionLookup.determinationHold
            {
                // a hop to a different part of the chart, not a hole: don't carry the values over
                chartReadoutDeterminationDate = nil
            }

            if resolvedAnything {
                isChartReadoutVisible = true
                return
            }
        }

        guard isChartReadoutVisible else { return }
        try? await Task.sleep(for: .seconds(ChartSelectionLookup.decay))
        guard !Task.isCancelled else { return }
        isChartReadoutVisible = false
    }

    private var liveMealPanel: some View {
        let iobColor = DarkFirePalette.iob(NSDecimalNumber(decimal: state.currentIOB).doubleValue, readoutIn: colorScheme)
        let iob = state.currentIOB.formattedIOB() + String(localized: " U", comment: "Insulin unit")
        return precisionMetricRow(
            left: {
                self.precisionInlineMetric(title: "IOB", symbol: "syringe.fill", value: iob, color: iobColor,
                                      spokenLabel: "Insulin on board",
                                      spokenValue: self.state.currentIOB.formattedIOB() + " " + UnitSpelling.spoken("U"))
            },
            right: { self.blackGoldBasalReadout },
            accessory: {
                HStack(spacing: 3) {
                    self.alarmsPill
                    self.goldMetricDivider
                    self.chartInfoButton
                }
            }
        )
        .allowsHitTesting(!isChartReadoutVisible)
    }

    var precisionTherapyPanel: some View {
        precisionMetricRow(
            left: { self.precisionTDDReadout },
            right: { self.precisionISFReadout },
            accessory: { self.chartInfoButton }
        )
    }

    /// The same fixed accessory column and equal metric columns in BOTH rows:
    /// changing digits, locale or the alarm countdown never moves the dividers.
    private func precisionMetricRow<Left: View, Right: View, Accessory: View>(
        left: @escaping () -> Left, right: @escaping () -> Right, accessory: @escaping () -> Accessory
    ) -> some View {
        GeometryReader { geo in
            let accessoryWidth: CGFloat = 88
            let gap: CGFloat = 5
            let metricWidth = max((geo.size.width - accessoryWidth - 2 - 4 * gap) / 2, 1)
            HStack(spacing: gap) {
                left().frame(width: metricWidth)
                goldMetricDivider
                right().frame(width: metricWidth)
                goldMetricDivider
                accessory().frame(width: accessoryWidth)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(.horizontal, 17)
    }

    private var goldMetricDivider: some View {
        Rectangle()
            .fill(Color.tabBar.opacity(0.82))
            .frame(width: 1, height: 23)
            .accessibilityHidden(true)
    }

    // Display Trio's last stored rolling 24-hour total, not the weighted average
    // and not a sum of the already-aggregated TDD records.
    @ViewBuilder private var precisionTDDReadout: some View {
        let now = max(state.timerDate, Date())
        if let latest = state.fetchedTDDs.first,
           let total = latest.totalDailyDose, let date = latest.timestamp,
           date <= now, now.timeIntervalSince(date) <= 30 * 60,
           total >= 0
        {
            let raw = NSDecimalNumber(decimal: total).doubleValue
            let value = total.formatted(.number.precision(.fractionLength(0...1))) + " U"
            // Same light-to-deep blue stops as TBR, scaled across 0...70 U.
            // Values outside that range still display in full; only hue saturates.
            let color = DarkFirePalette.tbr(raw / 20, readoutIn: colorScheme)
            precisionInlineMetric(title: "TDD", symbol: "calculator", value: value, color: color,
                                   spokenLabel: "Total daily dose, last 24 hours",
                                   spokenValue: total.formatted(.number.precision(.fractionLength(0...1))) + " " + UnitSpelling.spoken("U"))
        } else {
            precisionInlineMetric(title: "TDD", symbol: "calculator", value: "--", color: .secondary,
                                   spokenLabel: "Total daily dose, last 24 hours", spokenValue: "Unavailable")
        }
    }

    // Use the latest algorithm determination, including suggested results in
    // open loop, just like the existing Garmin readout. Color in mg/dL/U,
    // convert the displayed number only when mmol/L is selected.
    @ViewBuilder private var precisionISFReadout: some View {
        let now = max(state.timerDate, Date())
        if let determination = state.enactedAndNonEnactedDeterminations.first,
           let sensitivity = determination.insulinSensitivity,
           let date = determination.deliverAt,
           date <= now, now.timeIntervalSince(date) <= 20 * 60,
           sensitivity.doubleValue.isFinite, sensitivity.doubleValue > 0
        {
            let raw = sensitivity.doubleValue
            let decimal = sensitivity.decimalValue
            let display = state.units == .mmolL
                ? decimal.asMmolL.formatted(.number.precision(.fractionLength(1...2)))
                : decimal.formatted(.number.precision(.fractionLength(0...1)))
            // Anchor the existing display gradient at the current, unadjusted
            // Therapy ISF (mg/dL/U), not a fixed value of 100 or the loop's ISF.
            // If the reference is unavailable, keep the actual readout neutral.
            let color = precisionISFColor(raw, at: now)
            precisionInlineMetric(title: "ISF", symbol: "gauge.with.dots.needle.67percent", value: display, color: color, alignMetricStart: true,
                                   spokenLabel: "Insulin sensitivity factor",
                                   spokenValue: display + (state.units == .mmolL ? " mmol/L per unit" : " mg/dL per unit"))
        } else {
            precisionInlineMetric(title: "ISF", symbol: "gauge.with.dots.needle.67percent", value: "--", color: .secondary, alignMetricStart: true,
                                   spokenLabel: "Insulin sensitivity factor", spokenValue: "Unavailable")
        }
    }

    private func precisionISFColor(_ raw: Double, at date: Date) -> Color {
        guard let reference = state.therapyISFSchedule?.sensitivity(for: date) else { return .secondary }
        let baseline = NSDecimalNumber(decimal: reference).doubleValue
        guard baseline.isFinite, baseline > 0 else { return .secondary }
        let difference = raw - baseline
        let paletteValue = 100 + (difference <= 0 ? difference : difference * 5)
        return DarkFirePalette.glucose(paletteValue, readoutIn: colorScheme)
    }

    @ViewBuilder private var blackGoldBasalReadout: some View {
        // Use the pump's actual delivery enum, not the suggestion or a
        // fabricated 0. Keep scheduled, suspended and manual states distinct.
        switch state.activeBasalDelivery {
        case .none:
            basalMetric(title: "Basal", value: "--", color: .secondary,
                        spokenLabel: "Basal delivery", spokenValue: "Unavailable")
        case .suspended:
            basalMetric(title: "Basal", value: String(localized: "Suspended"), color: .loopRed,
                        spokenLabel: "Basal delivery", spokenValue: "Suspended")
        case let .temp(rate):
            basalMetric(title: state.manualTempBasal ? "Manual" : "TBR",
                        value: rate.formatted(.insulin) + String(localized: " U/hr", comment: "Unit per hour with space"),
                        color: state.manualTempBasal ? .loopManualTemp : precisionTBRColor(rate),
                        deepBlueEdge: !state.manualTempBasal && precisionTBRNeedsEdge(rate),
                        spokenLabel: state.manualTempBasal ? "Manual basal" : "Temporary basal",
                        spokenValue: rate.formatted(.insulin) + " " + UnitSpelling.spoken("U/hr"))
        case let .scheduled(rate):
            basalMetric(title: "Basal",
                        value: rate.formatted(.insulin) + String(localized: " U/hr", comment: "Unit per hour with space"),
                        color: precisionTBRColor(rate),
                        deepBlueEdge: precisionTBRNeedsEdge(rate),
                        spokenLabel: "Scheduled basal",
                        spokenValue: rate.formatted(.insulin) + " " + UnitSpelling.spoken("U/hr"))
        }
    }

    // Same continuous RGB stops as V5 in standard dark appearance. Retain
    // the existing contrast-adaptive palette in light and increased-contrast modes.
    private func precisionTBRColor(_ rate: Decimal) -> Color {
        let value = NSDecimalNumber(decimal: rate).doubleValue
        let faithfulDark = colorScheme == .dark && colorSchemeContrast != .increased
        return DarkFirePalette.tbr(value, readoutIn: faithfulDark ? nil : colorScheme)
    }

    private func precisionTBRNeedsEdge(_ rate: Decimal) -> Bool {
        colorScheme == .dark && colorSchemeContrast != .increased && rate >= 2
    }

    private func basalMetric(title: String, value: String, color: Color, deepBlueEdge: Bool = false, spokenLabel: String, spokenValue: String) -> some View {
        precisionInlineMetric(title: title, symbol: "waveform.path", value: value, color: color, deepBlueEdge: deepBlueEdge, alignMetricStart: true,
                               spokenLabel: spokenLabel, spokenValue: spokenValue)
    }

    private func precisionInlineMetric(title: String, symbol: String, value: String, color: Color, deepBlueEdge: Bool = false, alignMetricStart: Bool = false, spokenLabel: String, spokenValue: String) -> some View {
        let edge = deepBlueEdge ? Color.white.opacity(0.42) : .clear
        let fallback = symbol.hasPrefix("gauge.") ? "speedometer" : "number.square"
        let imageName = UIImage(systemName: symbol) == nil ? fallback : symbol
        return HStack(spacing: 4) {
            Image(systemName: imageName)
                .font(.system(size: 18, weight: .semibold))
                // ISF and TBR have identical symbol slots and label spacing.
                .frame(width: alignMetricStart ? 24 : nil, height: alignMetricStart ? 22 : nil)
                .foregroundStyle(color)
                .shadow(color: edge, radius: 0.6)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(BlackGoldChrome.text)
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .monospacedDigit()
                .shadow(color: edge, radius: 0.6)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: alignMetricStart ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenLabel))
        .accessibilityValue(Text(spokenValue))
    }

    /// Bell pill matching the header pills; countdown replaces the label while snoozed.
    @ViewBuilder var alarmsPill: some View {
        if let scheduler = resolver.resolve(TrioAlertManager.self)?.modalScheduler {
            PrecisionAlarmAvailability(scheduler: scheduler) { hasSnoozableAlert in
                alarmsPillContent(hasSnoozableAlert: hasSnoozableAlert)
            }
        } else {
            alarmsPillContent(hasSnoozableAlert: false)
        }
    }

    @ViewBuilder private func alarmsPillContent(hasSnoozableAlert: Bool) -> some View {
        // timerDate keeps the countdown ticking
        // measure from now, so calculation is not based off stale tick date
        // cf. https://github.com/nightscout/Trio/issues/1381
        let isSnoozed = state.alarmsSnoozeUntil > state.timerDate
        let remainingMinutes = max(Int(ceil(state.alarmsSnoozeUntil.timeIntervalSince(max(state.timerDate, Date())) / 60)), 0)
        let remaining = Duration.seconds(remainingMinutes * 60)

        Button {
            showSnoozeSheet = true
        } label: {
            Group {
                if isSnoozed {
                    VStack(spacing: 1) {
                        Image(systemName: "bell.slash.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text(remaining.formattedTimeSpan(.largestTwoUnits))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .frame(width: 44, height: 32)
                    .foregroundStyle(BlackGoldChrome.mutedText)
                    .overlay(
                        Capsule()
                            .stroke(Color.primary.opacity(0.4), lineWidth: 2)
                    )
                } else {
                    PrecisionSnoozeBell(isAlertActive: hasSnoozableAlert)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Alarms"))
        .accessibilityValue(Text(
            isSnoozed
                ? String(
                    localized: "snoozed, \(remaining.formattedSpokenTimeSpan(.largestTwoUnits)) remaining",
                    comment: "Accessibility: alarm snooze; %@ is a duration like \"15 minutes\". Word it so %@ stays unchanged."
                )
                : (hasSnoozableAlert
                    ? String(localized: "Alert active", comment: "Accessibility: an active alarm can be snoozed")
                    : String(localized: "active", comment: "Accessibility: alarms active"))
        ))
        .accessibilityHint(Text(String(localized: "Opens snooze options", comment: "Accessibility hint")))
        .accessibilityAddTraits(.isButton)
    }
}

/// Observe only fired, currently presented alerts. Delayed alerts and alerts that
/// pierce global snooze must not light the Snooze All affordance.
private struct PrecisionAlarmAvailability<Content: View>: View {
    @ObservedObject var scheduler: TrioModalAlertScheduler
    let content: (Bool) -> Content

    var body: some View {
        content(scheduler.active.contains { !$0.piercesSnooze })
    }
}

/// BGTP variant B: three outward rays on each side, without changing the tap
/// target or the existing snooze action. Reduce Motion keeps the rays steady.
private struct PrecisionSnoozeBell: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isAlertActive: Bool

    var body: some View {
        ZStack {
            Image(systemName: "bell")
                .font(.callout)
                .foregroundStyle(BlackGoldChrome.text)

            if isAlertActive {
                TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: reduceMotion)) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate * .pi / 0.9
                    let opacity = reduceMotion ? 1.0 : 0.78 + 0.22 * sin(phase)
                    PrecisionBellRays()
                        .stroke(
                            Color(red: 1.0, green: 0.74, blue: 0.26),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                        )
                        .opacity(opacity)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(width: 44, height: 32)
    }
}

private struct PrecisionBellRays: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 44, rect.height / 32)
        var path = Path()
        for side in [-1.0, 1.0] {
            for (innerX, innerY, outerX, outerY) in [
                (12.0, -6.0, 16.0, -9.0),
                (13.0, 0.0, 19.0, 0.0),
                (12.0, 6.0, 16.0, 9.0)
            ] {
                path.move(to: CGPoint(
                    x: rect.midX + CGFloat(side * innerX) * scale,
                    y: rect.midY + CGFloat(innerY) * scale
                ))
                path.addLine(to: CGPoint(
                    x: rect.midX + CGFloat(side * outerX) * scale,
                    y: rect.midY + CGFloat(outerY) * scale
                ))
            }
        }
        return path
    }
}
