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
                    glucoseColorScheme: state.glucoseColorScheme,
                    isSmoothingEnabled: state.settingsManager.settings.smoothGlucose,
                    selectedBoluses: ChartSelectionLookup.boluses(
                        at: readoutDate,
                        in: state.insulinFromPersistence
                    )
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
        let cob = (
            Formatter.decimalFormatterWithTwoFractionDigits.string(
                from: NSNumber(value: state.enactedAndNonEnactedDeterminations.first?.cob ?? 0)
            ) ?? "0"
        ) + String(localized: " g", comment: "gram of carbs")

        return HStack(spacing: 7) {
            darkFireMetric(
                title: "IOB",
                value: state.currentIOB.formattedIOB() + " U",
                icon: "syringe.fill",
                color: DarkFirePalette.iob(NSDecimalNumber(decimal: state.currentIOB).doubleValue),
                spokenLabel: "Insulin on board",
                spokenValue: state.currentIOB.formattedIOB() + " " + UnitSpelling.spoken("U")
            )
            .frame(maxWidth: .infinity)
            TitaniumPrecisionSeparator().frame(height: 28)
            darkFireMetric(
                title: "COB", value: cob, icon: "fork.knife", color: .loopYellow,
                spokenLabel: "Carbs on board", spokenValue: cob
            )
            .frame(maxWidth: .infinity)
            TitaniumPrecisionSeparator().frame(height: 28)
            alarmsPill
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background { TitaniumPrecisionSurface() }
        .padding(.horizontal, 8)
    }

    private func darkFireMetric(
        title: String,
        value: String,
        icon: String,
        color: Color,
        spokenLabel: String,
        spokenValue: String
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.secondary)
            Text(value)
                .font(.system(size: 15, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(title == "COB" ? Color.primary : color)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenLabel))
        .accessibilityValue(Text(spokenValue))
    }

    @ViewBuilder var darkFireBasalPanel: some View {
        switch state.activeBasalDelivery {
        case .none:
            darkFireMetric(title: "Basal", value: "--", icon: "waveform.path", color: .secondary, spokenLabel: "Basal delivery", spokenValue: "Unavailable")
        case .suspended:
            darkFireMetric(title: "Basal", value: "Suspended", icon: "pause.circle.fill", color: .loopRed, spokenLabel: "Basal delivery", spokenValue: "Suspended")
        case let .temp(rate):
            darkFireMetric(
                title: state.manualTempBasal ? "Manual" : "TBR",
                value: rate.formatted(.insulin) + " U/h",
                icon: state.manualTempBasal ? "hand.raised.fill" : "waveform.path",
                color: state.manualTempBasal ? .loopManualTemp : DarkFirePalette.tbr(NSDecimalNumber(decimal: rate).doubleValue),
                spokenLabel: state.manualTempBasal ? "Manual basal" : "Temporary basal",
                spokenValue: rate.formatted(.insulin) + " " + UnitSpelling.spoken("U/hr")
            )
        case let .scheduled(rate):
            darkFireMetric(
                title: "Basal",
                value: rate.formatted(.insulin) + " U/h",
                icon: "waveform.path",
                color: DarkFirePalette.tbr(NSDecimalNumber(decimal: rate).doubleValue),
                spokenLabel: "Scheduled basal",
                spokenValue: rate.formatted(.insulin) + " " + UnitSpelling.spoken("U/hr")
            )
        }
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
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.primary.opacity(0.4), lineWidth: 2)
                    )
                } else {
                    Image(systemName: "bell.fill")
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .overlay(
                            Circle()
                                .stroke(Color.primary.opacity(0.4), lineWidth: 2)
                        )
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
