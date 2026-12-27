import Foundation
import SwiftUI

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
                    isSmoothingEnabled: state.settingsManager.settings.smoothGlucose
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
        return HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "syringe.fill")
                    .foregroundStyle(iobColor)
                    .accessibilityHidden(true)
                Text("IOB").foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
                Text(state.currentIOB.formattedIOB() + String(localized: " U", comment: "Insulin unit"))
                    .foregroundStyle(iobColor)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .font(.system(size: 17, weight: .semibold, design: .default))
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Insulin on board"))
            .accessibilityValue(Text(state.currentIOB.formattedIOB() + " " + UnitSpelling.spoken("U")))

            goldMetricDivider
            blackGoldBasalReadout.frame(maxWidth: .infinity)
            goldMetricDivider
            alarmsPill
                .layoutPriority(1)
        }
        .padding(.horizontal, 17)
    }

    private var goldMetricDivider: some View {
        Rectangle()
            .fill(Color.tabBar.opacity(0.82))
            .frame(width: 1, height: 23)
            .accessibilityHidden(true)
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
        let edge = deepBlueEdge ? Color.white.opacity(0.42) : .clear
        return HStack(spacing: 4) {
            Image(systemName: "waveform.path")
                .foregroundStyle(color)
                .shadow(color: edge, radius: 0.6)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
            Text(value).foregroundStyle(color).monospacedDigit()
                .shadow(color: edge, radius: 0.6)
        }
        .font(.system(size: 18, weight: .semibold, design: .default))
        .lineLimit(1)
        .minimumScaleFactor(0.58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenLabel))
        .accessibilityValue(Text(spokenValue))
    }

    /// Bell pill matching the header pills; countdown replaces the label while snoozed.
    @ViewBuilder var alarmsPill: some View {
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
                    HStack(spacing: 5) {
                        Image(systemName: "bell.slash.fill")
                            .font(.callout)
                        Text(remaining.formattedTimeSpan(.largestTwoUnits))
                            .font(.callout).fontWeight(.bold).fontDesign(.rounded)
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .foregroundStyle(.secondary)
                    .overlay(
                        Capsule()
                            .stroke(Color.primary.opacity(0.4), lineWidth: 2)
                    )
                } else {
                    Image(systemName: "bell")
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .foregroundStyle(Color.tabBar)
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
                : String(localized: "active", comment: "Accessibility: alarms active")
        ))
        .accessibilityHint(Text(String(localized: "Opens snooze options", comment: "Accessibility hint")))
        .accessibilityAddTraits(.isButton)
    }
}
