import CoreData
import SwiftUI

// MARK: - Zone E: bottom controls (adjustment panel / bolus progress)

extension Home.RootView {
    var bolusProgressFormatter: NumberFormatter {
        let fractionDigits: Int = switch state.settingsManager.preferences.bolusIncrement {
        case 0.1: 1
        case 0.025: 3
        default: 2
        }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimum = 0
        formatter.maximumFractionDigits = fractionDigits
        formatter.minimumFractionDigits = fractionDigits
        formatter.allowsFloats = true
        formatter.roundingIncrement = Double(state.settingsManager.preferences.bolusIncrement) as NSNumber
        return formatter
    }

    func remainingFraction(start: Date?, durationMinutes: Decimal?, indefinite: Bool) -> Double? {
        guard !indefinite, let start = start, let durationMinutes = durationMinutes, durationMinutes > 0 else {
            return nil
        }
        let total = Double(truncating: durationMinutes as NSNumber) * 60
        let elapsed = Date().timeIntervalSince(start)
        guard total > 0 else { return nil }
        return min(max(1 - elapsed / total, 0), 1)
    }

    var overrideRemainingFraction: Double? {
        guard let o = latestOverride.first else { return nil }
        return remainingFraction(start: o.date, durationMinutes: o.duration as Decimal?, indefinite: o.indefinite)
    }

    var tempTargetRemainingFraction: Double? {
        guard let t = latestTempTarget.first else { return nil }
        return remainingFraction(start: t.date, durationMinutes: t.duration as Decimal?, indefinite: false)
    }

    @ViewBuilder func adjustmentIcon(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(Circle().fill(tint.opacity(0.18)))
            .accessibilityHidden(true)
    }

    var adjustmentTint: Color? {
        if overrideString != nil { return Color.purple }
        if tempTargetString != nil { return Color.loopGreen }
        return nil
    }

    var overrideString: (text: String, spoken: String)? {
        guard let latestOverride = latestOverride.first else {
            return nil
        }

        guard let settingsManager = state.settingsManager else {
            return nil
        }

        let percent = latestOverride.percentage
        let percentString = percent == 100 ? "" : (percent / 100).formatted(.wholePercent)

        let unit = state.units
        let target = (latestOverride.target ?? 0) as Decimal

        var targetString = target == 0 ? "" : target.formatted(withUnits: unit)
        if tempTargetString != nil {
            targetString = ""
        }

        let date = latestOverride.date ?? Date()
        let remaining = Duration(minutes: (latestOverride.duration ?? 0) as Decimal) + .seconds(date.timeIntervalSinceNow)
        let indefinite = latestOverride.indefinite
        var durationLabel = (text: "", spoken: "")

        if !indefinite {
            if remaining > .zero {
                durationLabel = (
                    remaining.formattedTimeSpan(.largestTwoUnits),
                    remaining.formattedSpokenTimeSpan(.largestTwoUnits)
                )
            } else {
                /// Do not show the Override anymore
                Task {
                    guard let objectID = self.latestOverride.first?.objectID else { return }
                    await state.cancelOverride(withID: objectID)
                }
            }
        }

        var smbMinuteLabel = (text: "", spoken: "")
        var uamMinuteLabel = (text: "", spoken: "")

        if !latestOverride.smbIsOff, latestOverride.advancedSettings {
            if let smbMinutes = latestOverride.smbMinutes?.decimalValue,
               smbMinutes != settingsManager.preferences.maxSMBBasalMinutes
            {
                let span = Duration(minutes: smbMinutes)
                smbMinuteLabel = (
                    "SMB\u{00A0}" + span.formattedTimeSpan(.minutes),
                    "SMB\u{00A0}" + span.formattedSpokenTimeSpan(.minutes)
                )
            }

            if let uamMinutes = latestOverride.uamMinutes?.decimalValue,
               uamMinutes != settingsManager.preferences.maxUAMSMBBasalMinutes
            {
                let span = Duration(minutes: uamMinutes)
                uamMinuteLabel = (
                    "UAM\u{00A0}" + span.formattedTimeSpan(.minutes),
                    "UAM\u{00A0}" + span.formattedSpokenTimeSpan(.minutes)
                )
            }
        }

        let otherComponents = [percentString, targetString, latestOverride.smbOffText]
        let components = ([durationLabel.text] + otherComponents + [smbMinuteLabel.text, uamMinuteLabel.text])
            .filter { !$0.isEmpty }
        let spokenComponents = ([durationLabel.spoken] + otherComponents + [smbMinuteLabel.spoken, uamMinuteLabel.spoken])
            .filter { !$0.isEmpty }

        guard !components.isEmpty else { return nil }
        return (components.joined(separator: ", "), spokenComponents.joined(separator: ", "))
    }

    var tempTargetString: (text: String, spoken: String)? {
        guard let latestTempTarget = latestTempTarget.first else {
            return nil
        }
        let date = latestTempTarget.date ?? Date()
        let remaining = Duration(minutes: (latestTempTarget.duration ?? 0) as Decimal) + .seconds(date.timeIntervalSinceNow)
        var durationString = ""
        var spokenDurationString = ""
        var percentageString = ""
        let target = (latestTempTarget.target ?? 100) as Decimal
        // Use TempTargetCalculations to get effective HBT (handles both custom and auto-adjusted standard TT)
        let effectiveHBT = TempTargetCalculations.computeEffectiveHBT(
            tempTargetHalfBasalTarget: latestTempTarget.halfBasalTarget?.decimalValue,
            settingHalfBasalTarget: state.settingHalfBasalTarget,
            target: target,
            autosensMax: state.autosensMax
        ) ?? state.settingHalfBasalTarget
        var showPercentage = false
        if target > 100, state.isExerciseModeActive || state.highTTraisesSens { showPercentage = true }
        if target < 100, state.lowTTlowersSens, state.autosensMax > 1 { showPercentage = true }
        if showPercentage {
            let percentage = TempTargetCalculations.computeAdjustedPercentage(
                halfBasalTarget: effectiveHBT,
                target: target,
                autosensMax: state.autosensMax
            )
            percentageString = " " + (percentage / 100).formatted(.wholePercent)
        }
        let targetString = target == 0 ? "" : target.formatted(withUnits: state.units) + percentageString

        if remaining > .zero {
            durationString = remaining.formattedTimeSpan(.largestTwoUnits)
            spokenDurationString = remaining.formattedSpokenTimeSpan(.largestTwoUnits)
        } else {
            /// Do not show the Temp Target anymore
            Task {
                guard let objectID = self.latestTempTarget.first?.objectID else { return }
                await state.cancelTempTarget(withID: objectID)
            }
        }

        let components = [targetString, durationString].filter { !$0.isEmpty }
        let spokenComponents = [targetString, spokenDurationString].filter { !$0.isEmpty }

        guard !components.isEmpty else { return nil }
        return (components.joined(separator: ", "), spokenComponents.joined(separator: ", "))
    }

    @ViewBuilder func adjustmentsOverrideView(_ overrideString: (text: String, spoken: String)) -> some View {
        Group {
            adjustmentIcon("clock.arrow.2.circlepath", tint: Color.purple)
            VStack(alignment: .leading, spacing: 1) {
                Text(latestOverride.first?.name ?? String(localized: "Custom Override"))
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(alignment: .leading)
                Text(overrideString.text)
                    .font(.caption)
                    .foregroundStyle(BlackGoldChrome.mutedText)
                    .accessibilityLabel(overrideString.spoken)
            }
        }
    }

    @ViewBuilder func adjustmentsTempTargetView(_ tempTargetString: (text: String, spoken: String)) -> some View {
        Group {
            adjustmentIcon("target", tint: Color.loopGreen)
            VStack(alignment: .leading, spacing: 1) {
                Text(latestTempTarget.first?.name ?? String(localized: "Temp Target"))
                    .font(.subheadline).fontWeight(.semibold)
                Text(tempTargetString.text)
                    .font(.caption)
                    .foregroundStyle(BlackGoldChrome.mutedText)
                    .accessibilityLabel(tempTargetString.spoken)
            }
        }
    }

    @ViewBuilder func adjustmentsCancelView(_ cancelAction: @escaping () -> Void) -> some View {
        Image(systemName: "xmark.app")
            .font(.title)
            .onTapGesture {
                cancelAction()
            }
            .accessibilityLabel(Text("Stop adjustment"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { cancelAction() }
    }

    @ViewBuilder func adjustmentsCancelTempTargetView() -> some View {
        Image(systemName: "xmark.app")
            .font(.title)
            .glassActionSheet(
                "Stop the Temp Target \"\(latestTempTarget.first?.name ?? "")\"?",
                isPresented: $isConfirmStopTempTargetShown,
                actions: [
                    GlassSheetAction("Stop", role: .destructive) {
                        Task {
                            guard let objectID = latestTempTarget.first?.objectID else { return }
                            await state.cancelTempTarget(withID: objectID)
                        }
                    }
                ]
            )
            .padding(.trailing, 8)
            .onTapGesture {
                if !latestTempTarget.isEmpty {
                    isConfirmStopTempTargetShown = true
                }
            }
            .accessibilityLabel(Text("Stop temp target"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                if !latestTempTarget.isEmpty {
                    isConfirmStopTempTargetShown = true
                }
            }
    }

    @ViewBuilder func adjustmentsCancelOverrideView() -> some View {
        Image(systemName: "xmark.app")
            .font(.title)
            .glassActionSheet(
                "Stop the Override \"\(latestOverride.first?.name ?? "")\"?",
                isPresented: $isConfirmStopOverridePresented,
                actions: [
                    GlassSheetAction("Stop", role: .destructive) {
                        Task {
                            guard let objectID = latestOverride.first?.objectID else { return }
                            await state.cancelOverride(withID: objectID)
                        }
                    }
                ]
            )
            .padding(.trailing, 8)
            .onTapGesture {
                if !latestOverride.isEmpty {
                    isConfirmStopOverridePresented = true
                }
            }
            .accessibilityLabel(Text("Stop override"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                if !latestOverride.isEmpty {
                    isConfirmStopOverridePresented = true
                }
            }
    }

    @ViewBuilder func noActiveAdjustmentsView() -> some View {
        Group {
            adjustmentIcon("slider.horizontal.2.gobackward", tint: Color.tabBar)
                .overlay { BlackGoldRim(shape: Circle(), intensity: 0.85) }

            VStack(alignment: .leading, spacing: 1) {
                Text("No Active Adjustment")
                    .font(.subheadline).fontWeight(.semibold)
                    .foregroundStyle(BlackGoldChrome.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Profile at \(1.0.formatted(.wholePercent))")
                    .font(.caption)
                    .foregroundStyle(BlackGoldChrome.mutedText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.tabBar)
                .accessibilityHidden(true)
        }
    }

    // same track pattern as BolusProgressBar, slightly slimmer
    @ViewBuilder func remainingBar(_ fraction: Double?, tint: Color) -> some View {
        GeometryReader { barGeo in
            if let fraction {
                RoundedRectangle(cornerRadius: 15)
                    .fill(tint.opacity(0.85))
                    .frame(width: barGeo.size.width * fraction, height: 4)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(height: 4)
    }

    @ViewBuilder func adjustmentView() -> some View {
        // Only the fetched absence of both active record types qualifies
        // for the micro-engraved standard-profile presentation. Do not infer
        // "no active adjustment" from a formatted string or percentage alone.
        if latestOverride.isEmpty && latestTempTarget.isEmpty {
            Button {
                selectedTab = 2
            } label: {
                PrecisionStandardProfilePlate()
                    .frame(maxWidth: .infinity)
                    .frame(height: HomeLayout.bottomPanelHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("No Active Adjustment"))
            .accessibilityValue(Text("Profile at \(1.0.formatted(.wholePercent))"))
            .accessibilityHint(Text(String(localized: "Opens adjustments", comment: "Accessibility hint")))
            .padding(.horizontal, 10)
        } else {
            activeAdjustmentPanel()
        }
    }

    @ViewBuilder private func activeAdjustmentPanel() -> some View {
        let tint = adjustmentTint
        // concurrent override + temp target: halved tint, one remaining bar per half
        let isConcurrent = overrideString != nil && tempTargetString != nil

        ZStack {
            if isConcurrent {
                // halved tint layer the single-tint glass chrome can't express
                HStack(spacing: 0) {
                    Color.purple.opacity(0.12)
                    Color.loopGreen.opacity(0.12)
                }
                .clipShape(GlassChrome.panelShape)
            }
            HStack {
                if let overrideString = overrideString, let tempTargetString = tempTargetString {
                    // content halves match the tint halves so icons clear the seam
                    HStack(spacing: 0) {
                        HStack {
                            adjustmentsOverrideView(overrideString)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)

                        HStack {
                            adjustmentsTempTargetView(tempTargetString)
                                .padding(.leading, 8)

                            Spacer(minLength: 0)

                            adjustmentsCancelView({
                                if !latestTempTarget.isEmpty, !latestOverride.isEmpty {
                                    showCancelConfirmDialog = true
                                } else if !latestOverride.isEmpty {
                                    showCancelAlert = true
                                } else if !latestTempTarget.isEmpty {
                                    showCancelAlert = true
                                }
                            })
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else if let overrideString = overrideString {
                    adjustmentsOverrideView(overrideString)
                    Spacer()
                    adjustmentsCancelOverrideView()

                } else if let tempTargetString = tempTargetString {
                    HStack {
                        adjustmentsTempTargetView(tempTargetString)
                        Spacer()
                        adjustmentsCancelTempTargetView()
                    }
                } else {
                    noActiveAdjustmentsView()
                }
            }.padding(.horizontal, 10)
                .glassActionSheet(
                    "Adjustment to Stop",
                    message: Text("Select Adjustment"),
                    isPresented: $showCancelConfirmDialog,
                    actions: [
                        GlassSheetAction("Stop Override", role: .destructive) {
                            Task {
                                guard let objectID = latestOverride.first?.objectID else { return }
                                await state.cancelOverride(withID: objectID)
                            }
                        },
                        GlassSheetAction("Stop Temp Target", role: .destructive) {
                            Task {
                                guard let objectID = latestTempTarget.first?.objectID else { return }
                                await state.cancelTempTarget(withID: objectID)
                            }
                        },
                        GlassSheetAction("Stop All Adjustments", role: .destructive) {
                            Task {
                                guard let overrideObjectID = latestOverride.first?.objectID else { return }
                                await state.cancelOverride(withID: overrideObjectID)

                                guard let tempTargetObjectID = latestTempTarget.first?.objectID else { return }
                                await state.cancelTempTarget(withID: tempTargetObjectID)
                            }
                        }
                    ]
                )
        }
        .frame(height: HomeLayout.bottomPanelHeight)
        .glassPanel(
            tint: isConcurrent ? nil : tint,
            tintOpacity: 0.12,
            strokeOpacity: isConcurrent ? 0 : (tint == nil ? (colorScheme == .dark ? 0.56 : 0.16) : 0.38)
        )
        .overlay(
            // concurrent halves get a bicolor rim the single-tint chrome can't express
            isConcurrent
                ? GlassChrome.panelShape.strokeBorder(
                    LinearGradient(
                        colors: [Color.purple.opacity(0.30), Color.loopGreen.opacity(0.30)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 1
                )
                : nil
        )
        .overlay(alignment: .bottom) {
            // anchored like the bolus progress bar so both panels match
            Group {
                if isConcurrent {
                    HStack(spacing: 6) {
                        remainingBar(overrideRemainingFraction, tint: .purple)
                        remainingBar(tempTargetRemainingFraction, tint: .loopGreen)
                    }
                } else if let tint = tint {
                    remainingBar(overrideRemainingFraction ?? tempTargetRemainingFraction, tint: tint)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 1)
        }
        // whole panel navigates; the cancel buttons' own gestures take precedence
        .contentShape(Rectangle())
        .onTapGesture {
            selectedTab = 2
        }
        .accessibilityHint(Text(String(localized: "Opens adjustments", comment: "Accessibility hint")))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { selectedTab = 2 }
        .padding(.horizontal, 10)
    }

    /// Display only: the existing pump progress publisher supplies the
    /// fraction and the existing cancel path remains the sole control action.
    @ViewBuilder func precisionBolusRail(_ progress: Decimal) -> some View {
        if let total = state.lastPumpBolus?.bolus?.amount {
            let reported = NSDecimalNumber(decimal: progress).doubleValue
            let fraction = reported.isFinite ? min(max(reported, 0), 1) : 0
            let totalValue = NSDecimalNumber(decimal: total.decimalValue).doubleValue
            let amountText = (reported.isFinite ? (bolusProgressFormatter.string(from: (progress * total.decimalValue) as NSNumber) ?? "—") : "—")
                + " / " + total.decimalValue.formatted(.insulin) + " U"
            let active = state.bolusStatus == .inProgress
            VStack(spacing: 5) {
                Text(active ? String(localized: "Bolusing") : String(localized: "Initiating…"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BlackGoldChrome.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(amountText)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(BlackGoldChrome.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                PrecisionBolusLiquid(fraction: fraction, dose: totalValue, active: active)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
                if reported.isFinite {
                    Text("\(Int(fraction * 100))%")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(BlackGoldChrome.text)
                        .accessibilityLabel(Text("Bolus progress \(Int(fraction * 100))%"))
                }
                if active {
                    Button {
                        state.showProgressView()
                        state.cancelBolus()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "xmark.circle")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color.red)
                            Text("Cancel")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(BlackGoldChrome.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background { BlackGoldInstrumentPlate(radius: 9) }
                        .overlay {
                            HStack {
                                precisionCancelScrew
                                Spacer(minLength: 0)
                                precisionCancelScrew
                            }
                            .padding(.horizontal, 4)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Cancel bolus"))
                } else {
                    ProgressView().frame(height: 44)
                }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 6)
            .background { BlackGoldInstrumentPlate(quiet: true, radius: 9) }
        }
    }

    private var precisionCancelScrew: some View {
        Circle()
            .fill(BlackGoldChrome.buttonMetal)
            .overlay {
                Capsule().fill(BlackGoldChrome.charcoal)
                    .frame(width: 3, height: 0.7)
                    .rotationEffect(.degrees(-40))
            }
            .frame(width: 5, height: 5)
    }

    @ViewBuilder func bolusView(_ progress: Decimal) -> some View {
        /// ensure that state.lastPumpBolus has a value, i.e. there is a last bolus done by the pump and not an external bolus
        /// - TRUE:  show the pump bolus
        /// - FALSE:  do not show a progress bar at all
        if let bolusTotal = state.lastPumpBolus?.bolus?.amount {
            let bolusFraction = progress * bolusTotal.decimalValue
            let bolusString =
                (bolusProgressFormatter.string(from: bolusFraction as NSNumber) ?? "0")
                    + String(localized: " of ", comment: "Bolus string partial message: 'x U of y U' in home view")
                    + bolusTotal.decimalValue.formatted(.insulin)
                    + String(localized: " U", comment: "Insulin unit")
            let bolusLabel = state
                .bolusStatus == .inProgress ? String(localized: "Bolusing") : String(localized: "Initiating…")

            HStack {
                Image(systemName: "syringe.fill")
                    .foregroundStyle(Color.insulin)
                    .font(.system(size: 25))
                    .accessibilityHidden(true)

                Spacer()

                VStack {
                    Text(bolusLabel)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(bolusString)
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.leading, 5)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(bolusLabel))
                    .accessibilityValue(Text(bolusString))

                Spacer()

                if state.bolusStatus == .inProgress {
                    Button {
                        state.showProgressView()
                        state.cancelBolus()
                    } label: {
                        Image(systemName: "xmark.app")
                            .font(.system(size: 25))
                            .foregroundStyle(Color.red)
                    }
                    .accessibilityLabel(Text("Cancel bolus"))
                } else if state.bolusStatus == .initiating {
                    ProgressView()
                }
            }
            .padding(.horizontal, 10)
            .padding(.trailing, 8)
            .frame(height: HomeLayout.bottomPanelHeight)
            .glassPanel(strokeOpacity: 0.70, strokeWidth: 1)
            .overlay(alignment: .bottom) {
                // bar hugs the panel's bottom edge (the slot no longer has outer bottom padding)
                BolusProgressBar(progress: progress)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 1)
            }
            .padding(.horizontal, 10)
        }
    }

    /// In-app mirror of the meal-time reminder alarm: a live countdown until the user can eat, with the
    /// meal summary and a cancel button.
    @ViewBuilder func mealTimeReminderCountdownView(_ reminder: PendingMealTimeReminder) -> some View {
        // Empty when neither half is present, matching the reminder body's wording; then only the
        // countdown is shown.
        let summary = MealTimeReminderSummary.compact(
            carbs: NSDecimalNumber(decimal: reminder.carbs).doubleValue,
            bolusAmount: NSDecimalNumber(decimal: reminder.bolusAmount).doubleValue
        )
        let mealSummary: String? = summary.isEmpty ? nil : summary

        HStack {
            Image(systemName: "fork.knife")
                .font(.system(size: 25))
                .accessibilityHidden(true)

            Spacer()

            VStack {
                Text("Meal-Time Reminder")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let mealSummary {
                    Text(mealSummary)
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }.padding(.leading, 5)

            Spacer()

            // `max` keeps the range valid if this renders after the fire date but before expiry clears it.
            Text(timerInterval: Date.now ... max(Date.now, reminder.fireDate), countsDown: true)
                .font(.title3.monospacedDigit().bold())
                .foregroundStyle(.orange)
                .accessibilityLabel(Text("Time until you can eat"))

            Button {
                state.cancelMealTimeReminder()
            } label: {
                Image(systemName: "xmark.app")
                    .font(.title)
                    .foregroundColor(BlackGoldChrome.text)
            }
            .accessibilityLabel(Text("Stop meal-time reminder"))
        }
        .padding(.horizontal, 10)
        .padding(.trailing, 8)
        .frame(height: HomeLayout.statsBannerHeight)
        .glassPanel(tint: .orange, tintOpacity: 0.18, strokeOpacity: 0.30)
        .padding(.horizontal, 10)
    }

    /// Proportional capsule geometry. Zero values do not create a fake visible segment.
    private func statsDistributionLayout(
        _ segments: [(color: Color, fraction: CGFloat)], width: CGFloat
    ) -> [(center: CGFloat, width: CGFloat)] {
        let positive = segments.filter { $0.fraction > 0 }
        let total = positive.reduce(CGFloat.zero) { $0 + $1.fraction }
        let spacing = min(CGFloat(2), width / CGFloat(max(positive.count * 2, 1)))
        let available = max(width - spacing * CGFloat(max(positive.count - 1, 0)), 0)
        var cursor: CGFloat = 0
        var shown = 0
        return segments.map { segment in
            guard segment.fraction > 0, total > 0 else {
                return (center: min(cursor, width), width: 0)
            }
            if shown > 0 { cursor += spacing }
            let segmentWidth = available * segment.fraction / total
            let center = cursor + segmentWidth / 2
            cursor += segmentWidth
            shown += 1
            return (center: center, width: segmentWidth)
        }
    }

    func statsDistributionBar(_ segments: [(color: Color, fraction: CGFloat)]) -> some View {
        GeometryReader { g in
            let layout = statsDistributionLayout(segments, width: g.size.width)
            ZStack(alignment: .topLeading) {
                ForEach(segments.indices, id: \.self) { index in
                    if layout[index].width > 0 {
                        Capsule()
                            .fill(segments[index].color)
                            .frame(width: layout[index].width, height: g.size.height)
                            .position(x: layout[index].center, y: g.size.height / 2)
                    }
                }
            }
        }
    }

    private func gmiString(_ meanGlucose: Double?) -> String {
        guard let mean = meanGlucose else { return "--" }
        let gmiPercentage = 3.31 + 0.02392 * mean
        // settingsManager is injected after first render; default until then
        if state.settingsManager?.settings.eA1cDisplayUnit == .mmolMol {
            let gmiMmolMol = (gmiPercentage - 2.152) * 10.929
            return "\(Int(gmiMmolMol.rounded())) mmol/mol"
        }
        return (gmiPercentage / 100).formatted(.oneDecimalPercent)
    }

    @ViewBuilder func statsBanner(compact: Bool = false) -> some View {
        let face = state.settingsManager?.settings.homeStatsPanelFace ?? .timeInRange
        let range = state.homeStatsPanelRange
        let stats = state.statsPanelStats
        let hasData = stats.hasData
        let averageString = stats.meanGlucose?.formatted(withUnits: state.units) ?? "--"
        let gmiValueString = gmiString(stats.meanGlucose)
        let tirString = hasData
            ? (stats.inRangePct / 100).formatted(.upToOneDecimalPercent)
            : "--"
        let lowPct = stats.veryLowPct + stats.lowPct
        let highPct = stats.highPct + stats.veryHighPct
        // Actual stats, in the order of the approved instrument face:
        // in range, above range, below range.
        let segments: [(color: Color, fraction: CGFloat)] = hasData ? [
            (.loopGreen, CGFloat(stats.inRangePct / 100)),
            (.loopYellow, CGFloat(highPct / 100)),
            (.loopRed, CGFloat(lowPct / 100))
        ] : [(Color.secondary.opacity(0.3), 1)]

        Button {
            state.showModal(for: .statistics)
        } label: {
            ZStack {
                HStack(alignment: .center, spacing: compact ? 4 : 12) {
                    switch face {
                    case .timeInRange:
                        if compact {
                            Image(systemName: "scope")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Color.tabBar)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                (Text("TIR ") + Text(tirString).foregroundColor(hasData ? .loopGreen : .secondary))
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(BlackGoldChrome.text)
                                    .lineLimit(1).minimumScaleFactor(0.65)
                                statsDistributionBar(segments).frame(height: 6)
                                    .accessibilityHidden(true)
                            }
                        } else {
                            HStack(spacing: 8) {
                            Image(systemName: "scope")
                                .font(.title2)
                                .foregroundStyle(Color.tabBar)
                                .accessibilityHidden(true)
                            Rectangle().fill(Color.tabBar.opacity(0.7)).frame(width: 1, height: 34)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tirString)
                                    .font(.title2.weight(.bold)).fontDesign(.rounded)
                                    .monospacedDigit()
                                    .foregroundStyle(hasData ? Color.loopGreen : .secondary)
                                (Text("Time in Range", comment: "Stats banner subtitle") + Text(" · ") + Text(range.scopeName))
                                    .font(.caption2)
                                    .foregroundStyle(BlackGoldChrome.text)
                                    .lineLimit(1).minimumScaleFactor(0.65)
                            }
                            .layoutPriority(1)
                            statsDistributionBar(segments)
                                .frame(height: 9)
                                .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(hasData
                                ? "In range \(tirString), above range \((highPct / 100).formatted(.upToOneDecimalPercent)), below range \((lowPct / 100).formatted(.upToOneDecimalPercent))"
                                : "No glucose statistics"))
                        }
                        }
                    case .distributionBar:
                        VStack(alignment: .leading, spacing: 6) {
                            (
                                Text("Time in Range", comment: "Stats banner subtitle").fontWeight(.semibold)
                                    + Text(" ")
                                    + Text(range.scopeName)
                            )
                            .font(.subheadline)
                            .foregroundStyle(BlackGoldChrome.mutedText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                            statsDistributionBar(segments)
                                .frame(height: 8)
                        }
                    case .averages:
                        VStack(alignment: .leading, spacing: 6) {
                            // "⌀" read as a diameter sign, so spell the label out (#1474)
                            (
                                Text("Avg. Glucose:", comment: "Stats banner label")
                                    + Text(" \(averageString) \u{00B7} GMI \(gmiValueString)")
                            )
                            .font(.subheadline).fontWeight(.semibold)
                            .foregroundStyle(BlackGoldChrome.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            Text(range.averageSubtitle)
                                .font(.caption)
                                .foregroundStyle(BlackGoldChrome.mutedText)
                        }
                    case .hidden:
                        Text("View Statistics", comment: "Stats banner hidden face")
                            .font(.subheadline).fontWeight(.semibold)
                            .foregroundStyle(BlackGoldChrome.mutedText)
                    }

                    Spacer(minLength: compact ? 0 : 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.tabBar)
                }
                .padding(.horizontal, compact ? 8 : 16)
            }
            .frame(height: HomeLayout.statsBannerHeight)
            .glassPanel(strokeOpacity: colorScheme == .dark ? 0.62 : 0.26, strokeWidth: 1)
            .padding(.horizontal, compact ? 0 : 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var multiUsePanelState: MultiUsePanelState {
        MultiUsePanelState.resolve(
            notificationsDisabled: notificationsDisabled,
            pumpTimeMismatch: state.pumpStatusBadgeImage != nil,
            lastGlucoseDate: state.glucoseFromPersistence.last?.date,
            maxIOB: state.maxIOB,
            pendingMealTimeReminder: state.pendingMealTimeReminder,
            tidepoolLoginRequired: state.tidepoolLoginRequired,
            hasUnacknowledgedReleaseNotes: releaseNotesService.hasUnacknowledgedNotes,
            dosingMode: state.dosingMode,
            now: state.timerDate
        )
    }

    /// Shared chrome for the non-stats panel states.
    @ViewBuilder func panelBanner(
        systemImage: String,
        title: String,
        subtitle: String,
        tint: Color,
        isCritical: Bool = false,
        tintOpacity: Double? = nil,
        strokeOpacity: Double? = nil,
        strokeWidth: CGFloat? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                HStack(spacing: 12) {
                    adjustmentIcon(systemImage, tint: tint)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.subheadline).fontWeight(.semibold)
                            .foregroundStyle(BlackGoldChrome.text)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(BlackGoldChrome.mutedText)
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.tabBar)
                }
                .padding(.horizontal, 16)
            }
            .frame(height: HomeLayout.statsBannerHeight)
            .glassPanel(
                tint: tint,
                tintOpacity: tintOpacity ?? (isCritical ? 0.30 : 0.12),
                strokeOpacity: strokeOpacity ?? (isCritical ? 0.8 : 0.35),
                strokeWidth: strokeWidth ?? (isCritical ? 1.5 : 1)
            )
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// One slot, highest-priority state wins; stats is the default face.
    @ViewBuilder func multiUsePanel() -> some View {
        switch multiUsePanelState {
        case .notificationsDisabled:
            panelBanner(
                systemImage: "bell.slash.fill",
                title: String(localized: "Notifications Disabled"),
                subtitle: String(localized: "Alarms cannot alert you. Tap to fix."),
                tint: .red,
                isCritical: true
            ) {
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
            }
        case .pumpTimeMismatch:
            panelBanner(
                systemImage: "clock.badge.exclamationmark.fill",
                title: String(localized: "Time Change Detected"),
                subtitle: String(localized: "Pump clock differs from phone. Tap to review."),
                tint: .orange
            ) {
                if state.pumpDisplayState != nil {
                    state.shouldDisplayPumpSetupSheet.toggle()
                }
            }
        case .cgmStale:
            panelBanner(
                systemImage: "drop.fill",
                title: String(localized: "No Recent Glucose"),
                subtitle: String(localized: "Tap to add a fingerstick reading."),
                tint: .orange
            ) {
                showManualGlucose = true
            }
        case .maxIOBZero:
            panelBanner(
                systemImage: "exclamationmark.triangle.fill",
                title: String(localized: "Max IOB is 0 U"),
                subtitle: String(localized: "Automated dosing is limited. Tap to review."),
                tint: .orange
            ) {
                openMaxIOBSetting()
            }
        case .tidepoolLoginRequired:
            panelBanner(
                systemImage: "icloud.slash.fill",
                title: String(localized: "Tidepool Login Required"),
                subtitle: String(localized: "Uploads to Tidepool are paused. Tap to log in."),
                tint: .orange
            ) {
                openTidepoolSetting()
            }
        case .whatsNew:
            panelBanner(
                systemImage: "sparkles",
                title: String(
                    localized: "New Release v\(releaseNotesService.notes?.version ?? "")",
                    comment: "Home panel title offering the release notes; the placeholder is a version number"
                ),
                subtitle: String(localized: "See what's new in this version."),
                tint: .insulin,
                tintOpacity: 0.24,
                strokeOpacity: 0.7,
                strokeWidth: 1.5
            ) {
                showReleaseNotes = true
            }
        case let .dosingModeLimited(mode):
            panelBanner(
                systemImage: mode.icon,
                title: mode.displayName,
                subtitle: mode.miniHint,
                tint: .orange
            ) {
                openDosingModeSetting()
            }
        case let .mealTimeReminderCountdown(reminder):
            mealTimeReminderCountdownView(reminder)
        case .stats:
            statsBanner()
        }
    }

    /// The mode picker sits on the Settings root, so there is no sub-screen target to push.
    func openDosingModeSetting() {
        selectedTab = 3
    }

    func openMaxIOBSetting() {
        // same target search results push, so scroll + highlight wiggle match
        selectedTab = 3
        settingsPath.append(SearchResultTarget(
            screen: .unitsAndLimits,
            scrollLabel: "Maximum Insulin on Board (IOB)".localized
        ))
    }

    func openTidepoolSetting() {
        selectedTab = 3
        settingsPath.append(SearchResultTarget(screen: .tidepoolConfig, scrollLabel: "Tidepool Integration".localized))
    }

    /// The original multi-use warnings remain above the statistics rather than
    /// hiding TIR on this dashboard. Respect an explicitly hidden stats face.
    var precisionHasExtraStatsRow: Bool {
        multiUsePanelState != .stats
            && (state.settingsManager?.settings.homeStatsPanelFace ?? .timeInRange) != .hidden
    }

    private func precisionCompactBottom(usesBolusRail: Bool) -> Bool {
        (state.bolusProgress == nil || usesBolusRail) && latestOverride.isEmpty && latestTempTarget.isEmpty
            && multiUsePanelState == .stats
    }

    private var precisionCompactAdjustment: some View {
        Button {
            selectedTab = 2
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(Color.tabBar)
                Text("Adjustments")
                    .foregroundStyle(BlackGoldChrome.text)
                Text("100%").foregroundStyle(BlackGoldChrome.text)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.tabBar)
            }
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity)
            .frame(height: HomeLayout.bottomPanelHeight)
            .glassPanel(strokeOpacity: colorScheme == .dark ? 0.62 : 0.26, strokeWidth: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("No Active Adjustment"))
        .accessibilityValue(Text("Profile at \(1.0.formatted(.wholePercent))"))
    }

    func precisionBottomZoneHeight(usesBolusRail: Bool) -> CGFloat {
        if precisionCompactBottom(usesBolusRail: usesBolusRail) {
            return HomeLayout.bottomPanelHeight + 2 * HomeLayout.bottomZonePadding
        }
        return HomeLayout.bottomZoneHeight + (precisionHasExtraStatsRow
            ? HomeLayout.statsBannerHeight + HomeLayout.bottomZonePadding : 0)
    }

    /// Bottom-anchored fixed zone: adjustment/bolus panel above the stats banner.
    @ViewBuilder func bottomControls(usesBolusRail: Bool) -> some View {
        VStack(spacing: HomeLayout.bottomZonePadding) {
            if precisionCompactBottom(usesBolusRail: usesBolusRail) {
                HStack(spacing: 8) {
                    precisionCompactAdjustment.frame(maxWidth: .infinity)
                    statsBanner(compact: true).frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 10)
            } else {
            Group {
                if !usesBolusRail, let progress = state.bolusProgress {
                    bolusView(progress)
                } else {
                    adjustmentView()
                }
            }
            .frame(height: HomeLayout.bottomPanelHeight)
            .animation(.easeInOut(duration: 0.2), value: state.bolusProgress != nil)

            multiUsePanel()
                .frame(height: HomeLayout.statsBannerHeight)

            if precisionHasExtraStatsRow {
                statsBanner()
                    .frame(height: HomeLayout.statsBannerHeight)
            }
            }
        }
        .padding(.vertical, HomeLayout.bottomZonePadding)
    }
}



/// Decorative syringe and glass reservoir. Time animates only a drop, never the
/// delivered amount or completion. The liquid height comes from pump progress.
private struct PrecisionBolusLiquid: View {
    let fraction: Double
    let dose: Double
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var liquidColor: Color {
        let stops: [(Double, Double, Double)] = [
            (165, 225, 255), (88, 188, 248), (48, 137, 232), (36, 99, 207), (36, 70, 173)
        ]
        let value = dose.isFinite ? min(max(dose, 0), 4) : 0
        let lower = min(Int(value), 3)
        let t = value - Double(lower)
        let a = stops[lower], b = stops[lower + 1]
        return Color(red: (a.0 + (b.0 - a.0) * t) / 255,
                     green: (a.1 + (b.1 - a.1) * t) / 255,
                     blue: (a.2 + (b.2 - a.2) * t) / 255)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let tubeWidth = min(w * 0.52, 40)
            let tubeHeight = h * 0.49
            let glass = Capsule()
            ZStack(alignment: .top) {
                // A vertical syringe with machined plunger, barrel and needle.
                VStack(spacing: 0) {
                    Capsule().fill(BlackGoldChrome.buttonMetal).frame(width: 24, height: 3)
                    Rectangle().fill(BlackGoldChrome.buttonMetal).frame(width: 3, height: 7)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white.opacity(0.09))
                        .overlay {
                            RoundedRectangle(cornerRadius: 3).strokeBorder(BlackGoldChrome.champagne, lineWidth: 1)
                        }
                        .overlay(alignment: .trailing) {
                            VStack(spacing: 5) {
                                ForEach(0..<4) { _ in
                                    Rectangle().fill(BlackGoldChrome.champagne).frame(width: 5, height: 0.7)
                                }
                            }.padding(.trailing, 2)
                        }
                        .frame(width: 19, height: max(10, h * 0.18))
                    Rectangle().fill(BlackGoldChrome.buttonMetal).frame(width: 3, height: 9)
                    Rectangle().fill(BlackGoldChrome.highlight).frame(width: 1, height: 7)
                }
                .position(x: w / 2, y: h * 0.18)

                ZStack(alignment: .bottom) {
                    glass.fill(Color.white.opacity(0.07))
                    Rectangle()
                        .fill(LinearGradient(colors: [liquidColor, liquidColor.opacity(0.83), liquidColor],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: tubeHeight * CGFloat(fraction))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: fraction)
                    glass.strokeBorder(BlackGoldChrome.champagne.opacity(0.9), lineWidth: 1.5)
                    glass.strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5).padding(3)
                }
                .frame(width: tubeWidth, height: tubeHeight)
                .clipShape(glass)
                .position(x: w / 2, y: h - tubeHeight / 2)

                if active && fraction < 1 && h >= 110 && !reduceMotion {
                    TimelineView(.animation(minimumInterval: 0.09)) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 1.25) / 1.25
                        Image(systemName: "drop.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(liquidColor)
                            .position(x: w / 2, y: h * (0.36 + CGFloat(phase) * 0.13))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
