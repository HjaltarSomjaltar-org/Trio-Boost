import Charts
import CoreData
import HealthKit
import SwiftUI

let calendar = Calendar.current

/// Shared generator for the light tick emitted when a scrub lands on a glucose reading.
/// File-scoped so it isn't a stored view property (which would be re-created per body
/// evaluation) and stays prepared across ticks.
private let scrubPointHaptic = UISelectionFeedbackGenerator()

/// The Home screen chart stack (basal / glucose / COB-IOB).
///
/// Rendering strategy: the three charts are laid out ONCE per (data, zoom) change onto a
/// wide fixed canvas spanning the full chart domain — the same render economics as the
/// original ScrollView implementation, which is the only approach that stays smooth at
/// real-world data volumes. Panning translates that canvas with a pure `.offset` transform
/// (zero re-layout), driven by this shell's gesture layer: one-finger drag pans (with
/// momentum), two-finger magnify zooms continuously, and a stationary press inspects.
/// Gestures work identically over all three strips, which also makes desync between the
/// strips structurally impossible.
///
/// `MainChartCanvas` is deliberately a separate child view whose stored properties do NOT
/// include the pan position; SwiftUI therefore skips its body while panning, so the chart
/// content is never re-evaluated mid-gesture.
struct MainChartView: View {
    var geo: GeometryProxy
    /// Height allocated to the chart stack by the Home layout (the flexible
    /// remainder after the fixed zones).
    var chartHeight: CGFloat
    var availableWidth: CGFloat? = nil
    var units: GlucoseUnits
    var highGlucose: Decimal
    var lowGlucose: Decimal
    var currentGlucoseTarget: Decimal
    var glucoseColorScheme: GlucoseColorScheme
    var displayXgridLines: Bool
    var displayYgridLines: Bool
    var thresholdLines: Bool
    var state: Home.StateModel

    @Environment(\.colorScheme) var colorScheme

    /// Date under the finger while inspecting, else nil. Owned by Home, which draws the
    /// readout in the meal slot; the chart only writes it.
    @Binding var selection: Date?
    @Binding var activity: PrecisionActivityHistory

    @Environment(\.scenePhase) private var scenePhase
    @State private var currentTimeMarker = Date.now

    // MARK: - Continuous zoom / pan state

    /// Length of the visible x-axis window in seconds. Driven exclusively by the pinch gesture.
    @State var visibleSeconds: TimeInterval = MainChartHelper.Config.defaultVisibleSeconds

    /// Date at the leading (left) edge of the visible window. Owned by the gesture layer;
    /// panning only changes this value, which translates the pre-laid-out canvas.
    @State var scrollPosition = Date.now
        .addingTimeInterval(-MainChartHelper.Config.defaultVisibleSeconds)

    /// Rendered slice of the domain. The canvas covers only this window (visible
    /// ± `Config.renderWindowPadFactor` viewports), bounding canvas width and
    /// per-layout cost no matter how long the data domain grows.
    @State private var renderWindowStart = Date.now
        .addingTimeInterval(-MainChartHelper.Config.defaultVisibleSeconds * 2.5)
    @State private var renderWindowEnd = Date.now
        .addingTimeInterval(MainChartHelper.Config.defaultVisibleSeconds * 1.5)

    /// Horizontal stretch applied while a pinch is live. The zoom itself is
    /// committed once, on release; between touch-down and release the canvas
    /// is only transformed, never re-laid.
    @State private var pinchScale: CGFloat = 1

    /// Captured at pinch start so the zoom stays anchored under the pinch centroid.
    @State private var pinchAnchor: (
        visibleAtStart: TimeInterval,
        anchorDate: Date,
        anchorFraction: CGFloat
    )?

    /// Leading edge captured when a one-finger drag transitions from inspecting to panning.
    @State private var panBaseline: Date?

    /// True once a held press has engaged inspect; from then on finger movement scrubs
    /// the selection instead of panning, until the finger lifts.
    @State private var isInspectLatched = false

    /// Most recent finger location, so the hold timer can place the selection even if the
    /// finger produced no further events after touch-down.
    @State private var lastTouchLocation: CGPoint?

    /// Armed at touch-down; fires after `Config.inspectHoldDelay` and latches inspect if
    /// the touch is still down and stationary. A timer is required because `DragGesture`
    /// only reports *changes* — a perfectly still finger generates no events after
    /// touch-down, so the hold can never be detected from inside `onChanged` alone.
    @State private var inspectHoldTask: Task<Void, Never>?

    /// Timestamp of the current touch-down; inspect only engages after
    /// `Config.inspectHoldDelay` of resting, so starting a drag never triggers it.
    @State private var touchDownTime: Date?

    /// Drives post-flick deceleration; cancelled by any new touch or data-driven scroll.
    @State private var momentumTask: Task<Void, Never>?

    /// Auto-pans the chart while a scrubbing finger rests in the viewport's edge zones.
    @State private var edgePanTask: Task<Void, Never>?

    /// Measured plot rect of the COB/IOB pane (canvas y-coords) for overlay alignment.
    @State private var cobIobPlotFrame: CGRect = .zero
    @State private var precisionBasalMax: Double = 0.1
    @State private var precisionPlotFrames: [String: CGRect] = [:]

    var body: some View {
        ZStack(alignment: .topLeading) {
            MainChartCanvas(
                state: state,
                units: units,
                highGlucose: highGlucose,
                lowGlucose: lowGlucose,
                currentGlucoseTarget: currentGlucoseTarget,
                glucoseColorScheme: glucoseColorScheme,
                displayXgridLines: displayXgridLines,
                displayYgridLines: displayYgridLines,
                thresholdLines: thresholdLines,
                visibleSeconds: visibleSeconds,
                windowStart: renderWindowStart,
                windowEnd: renderWindowEnd,
                canvasWidth: canvasWidth,
                paneHeadingHeight: paneHeadingHeight,
                basalHeight: basalHeight,
                mainHeight: mainHeight,
                cobIobHeight: cobIobHeight,
                activityHeight: activityHeight,
                activity: activity,
                glucoseYDomain: paddedGlucoseYDomain,
                currentTimeMarker: currentTimeMarker
            )
            .equatable()
            .offset(x: -canvasOffsetX)
            .scaleEffect(x: pinchScale, y: 1, anchor: pinchScaleAnchor)

            nowOffscreenGradient

            // Heads stay above the shared plot, while fixed axes are in a
            // separate gutter outside the clipped, horizontally panned canvas.
            VStack(spacing: 0) {
                paneTitle("CGM (\(units.rawValue))", color: .primary)
                Color.clear.frame(height: mainHeight)
                paneTitle("IOB (U)", color: .insulin)
                Color.clear.frame(height: cobIobHeight)
                paneTitle("Basal (U/h)", color: .insulin)
                Color.clear.frame(height: basalHeight)
                if activityHeight > 0 {
                    let inspectionDate = selectedGlucose?.date
                    let selectedHR = inspectionDate.flatMap { activity.selectedHeartRate(at: $0) }
                    let selectedSteps = inspectionDate.flatMap { activity.selectedStepRate(at: $0) }
                    paneTitle("HR (bpm)", color: PrecisionActivityHistory.hrColor, symbol: "heart.fill", coloredLabel: true,
                              value: inspectionDate == nil ? activity.headerHeartRate(at: Date()) : PrecisionActivityHistory.selectionNumber(selectedHR?.value),
                              detail: inspectionDate == nil ? activity.headerResting : selectedHR?.end.formatted(.timeOfDay))
                    Color.clear.frame(height: activityHeight)
                    paneTitle("Steps (steps/min)", color: PrecisionActivityHistory.stepColor, symbol: "figure.walk", coloredLabel: true,
                              value: inspectionDate == nil ? activity.headerSteps30 : PrecisionActivityHistory.selectionNumber(selectedSteps?.value, cadence: true),
                              detail: inspectionDate == nil ? activity.headerSteps60 : String(localized: "Interval average"))
                    Color.clear.frame(height: activityHeight)
                }
            }
            .frame(width: viewportWidth, height: stackHeight, alignment: .topLeading)
            .allowsHitTesting(false)

            selectionOverlay
                .allowsHitTesting(false)
        }
        .frame(
            width: viewportWidth,
            height: stackHeight,
            alignment: .topLeading
        )
        .clipped()
        .contentShape(Rectangle())
        .onPreferenceChange(CobIobPlotFrameKey.self) { cobIobPlotFrame = $0 }
        .onPreferenceChange(PrecisionBasalDomainKey.self) { precisionBasalMax = max(0.1, $0) }
        .onPreferenceChange(PrecisionPanePlotFramesKey.self) { precisionPlotFrames = $0 }
        .simultaneousGesture(panAndInspectGesture)
        .simultaneousGesture(magnifyGesture)
        .simultaneousGesture(TapGesture(count: 2).onEnded { cycleZoomPreset() })
        .onDisappear {
            momentumTask?.cancel()
            inspectHoldTask?.cancel()
            edgePanTask?.cancel()
        }
        .onChange(of: scrollPosition) {
            updateRenderWindow()
        }
        .onChange(of: visibleSeconds) {
            updateRenderWindow(force: true)
        }
        .onChange(of: state.glucoseFromPersistence.last?.glucose) {
            state.updateStartEndMarkers()
            scrollToTrailingEdge()
            updateRenderWindow()
        }
        .onChange(of: state.enactedAndNonEnactedDeterminations.first?.deliverAt) {
            scrollToTrailingEdge()
            updateRenderWindow()
        }
        .onChange(of: units) {
            // TODO: - Refactor this to only update the Y Axis Scale
            state.setupGlucoseArray()
        }
        .onAppear { restoreHomeFraming() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { restoreHomeFraming() }
        }
        .task(id: "\(Int(state.timerDate.timeIntervalSince1970 / 300))-\(showsActivity)-\(scenePhase)") {
            if activityHeight > 0, scenePhase == .active {
                activity = activity.restoringHistory(now: Date())
                let snapshot = await PrecisionActivityHistory.fetch(now: Date(), previous: activity)
                if !Task.isCancelled { activity = snapshot }
            }
        }
        .padding(.leading, axisGutter)
        .overlay(alignment: .topLeading) {
            precisionAxes
                .frame(width: fullViewportWidth, height: stackHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        // The chart is a custom gesture canvas VoiceOver cannot explore; give it a
        // spoken summary. (A full AXChartDescriptor audio graph is a follow-up that
        // needs on-device VoiceOver verification to avoid misrepresenting trends.)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(chartAccessibilitySummary))
    }

    /// Spoken summary of the visible glucose: latest value and the min–max range.
    private var chartAccessibilitySummary: String {
        let visible = state.glucoseFromPersistence.filter { ($0.date ?? .distantPast) >= renderWindowStart }
        let sample = visible.isEmpty ? state.glucoseFromPersistence : visible
        guard let latest = sample.last else {
            return String(localized: "Glucose chart, no data", comment: "Accessibility: empty chart")
        }
        let unitLabel = units.spokenValue
        func format(_ value: Int16) -> String {
            Decimal(value).formatted(for: units)
        }
        let latestString = format(latest.glucose)
        let values = sample.map(\.glucose)
        if let low = values.min(), let high = values.max(), low != high {
            return String(
                localized: "Glucose chart. Latest \(latestString) \(unitLabel). Visible range \(format(low)) to \(format(high)).",
                comment: "Accessibility: chart summary with range"
            )
        }
        return String(
            localized: "Glucose chart. Latest \(latestString) \(unitLabel).",
            comment: "Accessibility: chart summary"
        )
    }
}

// MARK: - Layout metrics

extension MainChartView {
    private var fullViewportWidth: CGFloat { max(availableWidth ?? geo.size.width, 1) }
    private var axisGutter: CGFloat { min(33, fullViewportWidth * 0.15) }
    private var viewportWidth: CGFloat { max(fullViewportWidth - axisGutter, 1) }

    // Balance the five visible plots: CGM keeps the largest share while
    // HR and Steps have adequate room for their actual activity values.
    var paneHeadingHeight: CGFloat { chartHeight >= 235 ? 14 : 0 }
    private var showsActivity: Bool { chartHeight >= 310 }
    private var precisionPlotHeight: CGFloat { max(1, chartHeight - paneHeadingHeight * (showsActivity ? 5 : 3)) }
    private var compactPaneHeight: CGFloat {
        min(precisionPlotHeight * 0.14, max(34, min(46, precisionPlotHeight * 0.105)))
    }
    var basalHeight: CGFloat { showsActivity ? precisionPlotHeight * 0.16 : compactPaneHeight }
    var cobIobHeight: CGFloat { showsActivity ? precisionPlotHeight * 0.15 : compactPaneHeight }
    var activityHeight: CGFloat { showsActivity ? precisionPlotHeight * 0.18 : 0 }
    var mainHeight: CGFloat { max(1, precisionPlotHeight - basalHeight - cobIobHeight - 2 * activityHeight) }

    private var iobDomain: ClosedRange<Double> {
        precisionIobDomain(state: state)
    }

    private func paneTitle(_ label: String, color: Color, symbol: String? = nil, coloredLabel: Bool = false, value: String? = nil, detail: String? = nil) -> some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
            } else {
                Rectangle().fill(color).frame(width: 11, height: 2)
            }
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(coloredLabel ? color : BlackGoldChrome.text)
            if let value {
                Text(value).font(.system(size: 11, weight: .bold)).monospacedDigit()
                    .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.75)
                    .layoutPriority(1)
            }
            Rectangle().fill(Color.tabBar.opacity(0.32)).frame(height: 0.5)
            if let detail {
                Text(detail).font(.system(size: 9, weight: .medium)).monospacedDigit()
                    .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.75)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, 4)
        .frame(height: paneHeadingHeight)
        .clipped()
        .accessibilityHidden(paneHeadingHeight == 0)
    }

    private var precisionAxes: some View {
        let glucoseDomain = NSDecimalNumber(decimal: paddedGlucoseYDomain.lowerBound).doubleValue ... NSDecimalNumber(decimal: paddedGlucoseYDomain.upperBound).doubleValue
        return ZStack(alignment: .topLeading) {
            if let basalFrame = precisionPlotFrames["basal"], basalFrame.height > 0 {
                PrecisionPinnedAxis(domain: 0 ... precisionBasalMax,
                                    rect: basalFrame, gutter: axisGutter, plotWidth: viewportWidth,
                                    desiredCount: 2, showGrid: displayYgridLines)
            }
            if let glucoseFrame = precisionPlotFrames["glucose"], glucoseFrame.height > 0 {
                PrecisionPinnedAxis(domain: glucoseDomain,
                                    rect: glucoseFrame, gutter: axisGutter, plotWidth: viewportWidth,
                                    desiredCount: 6, showGrid: displayYgridLines)
            }
            if let frame = precisionPlotFrames["hr"], frame.height > 0, activityHeight > 0 {
                PrecisionPinnedAxis(domain: activity.hrDomain(from: renderWindowStart, to: renderWindowEnd), rect: frame, gutter: axisGutter,
                                    plotWidth: viewportWidth, desiredCount: 3, showGrid: displayYgridLines)
            }
            if let frame = precisionPlotFrames["steps"], frame.height > 0, activityHeight > 0 {
                PrecisionPinnedAxis(domain: activity.stepDomain(from: renderWindowStart, to: renderWindowEnd), rect: frame, gutter: axisGutter,
                                    plotWidth: viewportWidth, desiredCount: 3, showGrid: displayYgridLines)
            }
            if cobIobPlotFrame.height > 0 {
                PrecisionPinnedAxis(domain: iobDomain,
                                    rect: cobIobPlotFrame, gutter: axisGutter, plotWidth: viewportWidth,
                                    desiredCount: 2, showGrid: displayYgridLines)
            }
        }
    }

    private var windowSeconds: TimeInterval {
        max(renderWindowEnd.timeIntervalSince(renderWindowStart), 1)
    }

    /// Width of the pre-laid-out canvas covering the render window.
    private var canvasWidth: CGFloat {
        viewportWidth * CGFloat(windowSeconds / visibleSeconds)
    }

    /// Pixel offset of the canvas for the current leading-edge date. Derived,
    /// not stored: re-anchoring the window recomputes it consistently.
    private var canvasOffsetX: CGFloat {
        CGFloat(scrollPosition.timeIntervalSince(renderWindowStart) / windowSeconds) * canvasWidth
    }

    /// Re-anchors the render window when the visible window nears its edge.
    /// Between re-anchors, panning stays a pure offset transform.
    func updateRenderWindow(force: Bool = false) {
        let pad = MainChartHelper.Config.renderWindowPadFactor * visibleSeconds
        let margin = MainChartHelper.Config.renderWindowMarginFactor * visibleSeconds
        let domainStart = state.startMarker
        let domainEnd = max(state.endMarker, domainStart.addingTimeInterval(1))
        // Trailing overscan can push the visible window past the domain; the
        // window itself never exceeds the domain, so compare clamped edges.
        let visibleStart = max(scrollPosition, domainStart)
        let visibleEnd = min(scrollPosition.addingTimeInterval(visibleSeconds), domainEnd)

        let nearLeft = visibleStart.timeIntervalSince(renderWindowStart) < margin
            && renderWindowStart > domainStart
        let nearRight = renderWindowEnd.timeIntervalSince(visibleEnd) < margin
            && renderWindowEnd < domainEnd
        let uncovered = visibleStart < renderWindowStart || visibleEnd > renderWindowEnd
        guard force || nearLeft || nearRight || uncovered else { return }

        let newStart = max(visibleStart.addingTimeInterval(-pad), domainStart)
        let newEnd = min(visibleEnd.addingTimeInterval(pad), domainEnd)
        guard newStart != renderWindowStart || newEnd != renderWindowEnd else { return }
        renderWindowStart = newStart
        renderWindowEnd = newEnd
    }

    /// Glucose y-domain padded above and below so values at the data extremes (and the carb
    /// markers `CarbView` pins to the old baseline) render fully instead of straddling the
    /// plot edge. Also gives the plot visual breathing room at top and bottom.
    var paddedGlucoseYDomain: ClosedRange<Decimal> {
        let padding: Decimal = 25 // mg/dL
        let lower = state.minYAxisValue - padding
        let upper = state.maxYAxisValue + padding
        return units == .mgdL ? lower ... upper : lower.asMmolL ... upper.asMmolL
    }
}

// MARK: - Selection lookup (shell-owned; the canvas knows nothing about selection)

extension MainChartView {
    var selectedGlucose: GlucoseStored? {
        guard let selection = selection else { return nil }
        let range = selection.addingTimeInterval(-150) ... selection.addingTimeInterval(150)
        return state.glucoseFromPersistence.first { $0.date.map(range.contains) ?? false }
    }

    private func findDetermination(in range: ClosedRange<Date>) -> OrefDetermination? {
        let now = Date.now
        return state.enactedAndNonEnactedDeterminations.first {
            $0.deliverAt ?? now >= range.lowerBound && $0.deliverAt ?? now <= range.upperBound
        }
    }

    var selectedIOBValue: OrefDetermination? {
        guard let selection = selection else { return nil }
        let range = selection.addingTimeInterval(-150) ... selection.addingTimeInterval(150)
        return findDetermination(in: range)
    }
}

// MARK: - Selection overlay (rendered in the shell, never re-lays the canvas)

extension MainChartView {
    private var stackHeight: CGFloat { basalHeight + mainHeight + cobIobHeight + 2 * activityHeight + paneHeadingHeight * (showsActivity ? 5 : 3) }

    private func xPosition(for date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(scrollPosition) / visibleSeconds) * viewportWidth
    }

    private func glucoseYPosition(for glucose: GlucoseStored) -> CGFloat {
        let value = units == .mgdL ? Decimal(glucose.glucose) : Decimal(glucose.glucose).asMmolL
        let domain = paddedGlucoseYDomain
        let span = domain.upperBound - domain.lowerBound
        let fraction = span == 0 ? 0.5 :
            Double(truncating: ((value - domain.lowerBound) / span) as NSDecimalNumber)
        let plot = precisionPlotFrames["glucose"]
        let top = plot?.minY ?? paneHeadingHeight
        let height = plot?.height ?? mainHeight
        return top + height * CGFloat(1 - min(max(fraction, 0), 1))
    }

    private func cobIobYPosition(forChartValue value: Double) -> CGFloat {
        let domain = iobDomain
        let span = domain.upperBound - domain.lowerBound
        let fraction = span == 0 ? 0.5 : (value - domain.lowerBound) / span
        // the pane's hour labels reserve space inside the pane frame, so the
        // plot is shorter than cobIobHeight; map through the measured plot rect
        let plotTop = cobIobPlotFrame == .zero ? paneHeadingHeight * 2 + mainHeight : cobIobPlotFrame.minY
        let plotHeight = cobIobPlotFrame == .zero ? cobIobHeight : cobIobPlotFrame.height
        return plotTop + plotHeight * CGFloat(1 - min(max(fraction, 0), 1))
    }

    /// Dark fade pinned to the trailing edge whenever "now" is scrolled off-screen.
    /// Without it, yesterday's 2 am and today's 2 am are visually indistinguishable; the
    /// fade signals "you are looking at the past — newer data lies this way". Opacity
    /// ramps in over the first 30 min of scroll-back so it doesn't pop at the boundary.
    @ViewBuilder private var nowOffscreenGradient: some View {
        let trailingEdge = scrollPosition.addingTimeInterval(visibleSeconds)
        let secondsBehindNow = Date.now.timeIntervalSince(trailingEdge)
        let color: Color = (colorScheme == .dark ? Color.bgDarkerDarkBlue : Color.black.opacity(0.25))
        if secondsBehindNow > 0 {
            let strength = min(1.0, secondsBehindNow / 1800)
            LinearGradient(
                colors: [color.opacity(0), color.opacity(0.8 * strength)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 120, height: stackHeight)
            .frame(width: viewportWidth, alignment: .trailing)
            .allowsHitTesting(false)
        }
    }

    /// Vertical indicator + point highlights for the selection, positioned with the same
    /// linear maps the canvas uses. The readout itself is Home's (`ChartSelectionRow`).
    @ViewBuilder private var selectionOverlay: some View {
        if let selectedGlucose, let selectionDate = selectedGlucose.date {
            let x = xPosition(for: selectionDate)
            if x >= 0, x <= viewportWidth {
                let markColor = selectionMarkColor(
                    for: selectedGlucose,
                    highGlucose: highGlucose,
                    lowGlucose: lowGlucose,
                    currentGlucoseTarget: currentGlucoseTarget,
                    glucoseColorScheme: glucoseColorScheme
                )
                let glucoseY = glucoseYPosition(for: selectedGlucose)

                // Vertical indicator through all visible panes.
                Rectangle()
                    .fill(Color.tabBar)
                    .frame(width: 2, height: stackHeight)
                    .position(x: x, y: stackHeight / 2)

                // Selected glucose highlight.
                Circle().fill(markColor)
                    .frame(width: 15, height: 15)
                    .position(x: x, y: glucoseY)
                Circle().fill(Color.primary)
                    .frame(width: 6, height: 6)
                    .position(x: x, y: glucoseY)

                // Selected IOB dot uses the unscaled IOB axis at the record timestamp.
                if let selectedIOBValue, let amount = selectedIOBValue.iob?.doubleValue {
                    let dotX = xPosition(for: selectedIOBValue.deliverAt ?? selectionDate)
                    let y = cobIobYPosition(forChartValue: amount)
                    Circle().fill(DarkFirePalette.iob(amount))
                        .frame(width: 15, height: 15)
                        .position(x: dotX, y: y)
                    Circle().fill(Color.primary)
                        .frame(width: 6, height: 6)
                        .position(x: dotX, y: y)
                }

                if activityHeight > 0 {
                    if let sample = activity.selectedHeartRate(at: selectionDate),
                       let frame = precisionPlotFrames["hr"] {
                        activitySelectionMarker(
                            value: sample.value, x: xPosition(for: sample.end), frame: frame,
                            domain: activity.hrDomain(from: renderWindowStart, to: renderWindowEnd),
                            color: PrecisionActivityPalette.heart.color(at: sample.value, highlight: true)
                        )
                    }
                    if let sample = activity.selectedStepRate(at: selectionDate),
                       let frame = precisionPlotFrames["steps"] {
                        activitySelectionMarker(
                            value: sample.value, x: x, frame: frame,
                            domain: activity.stepDomain(from: renderWindowStart, to: renderWindowEnd),
                            color: PrecisionActivityPalette.steps.color(at: sample.value, highlight: true)
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder private func activitySelectionMarker(
        value: Double, x: CGFloat, frame: CGRect, domain: ClosedRange<Double>, color: Color
    ) -> some View {
        if frame.height > 0, x >= 0, x <= viewportWidth, domain.contains(value) {
            let fraction = (value - domain.lowerBound) / max(domain.upperBound - domain.lowerBound, 0.001)
            let y = frame.maxY - frame.height * CGFloat(fraction)
            Circle().fill(color)
                .frame(width: 12, height: 12)
                .position(x: x, y: y)
            Circle().fill(Color.primary)
                .frame(width: 4, height: 4)
                .position(x: x, y: y)
        }
    }
}

// MARK: - Zoom / pan / inspect gesture handling

extension MainChartView {
    private var isPinching: Bool { pinchAnchor != nil }

    /// Converts a horizontal translation (pt) into a time delta within the visible window.
    private func timeDelta(forTranslation dx: CGFloat) -> TimeInterval {
        TimeInterval(dx / viewportWidth) * visibleSeconds
    }

    /// The date under a given x position (in the viewport's coordinate space).
    private func date(atViewportX x: CGFloat) -> Date {
        let fraction = min(max(x / viewportWidth, 0), 1)
        return scrollPosition.addingTimeInterval(visibleSeconds * TimeInterval(fraction))
    }

    /// Keeps domain-edge content clear of the pinned y-axis labels.
    private var trailingOverscan: TimeInterval { visibleSeconds * 0.05 }

    /// Double-tap cycles the zoom presets, trailing edge anchored.
    private func cycleZoomPreset() {
        let presets = MainChartHelper.Config.zoomPresets
        let next = presets.first(where: { $0 > visibleSeconds + 1 }) ?? presets[0]
        let trailing = scrollPosition.addingTimeInterval(visibleSeconds)
        momentumTask?.cancel()
        // Snap, like pinch commits: animating the zoom animates canvasWidth,
        // which re-lays the canvas every animation frame.
        visibleSeconds = next
        scrollPosition = clampedLeadingEdge(trailing.addingTimeInterval(-next))
        updateRenderWindow(force: true)
    }

    /// Clamps a proposed leading edge so the visible window never leaves the chart's domain.
    private func clampedLeadingEdge(_ proposed: Date) -> Date {
        let earliest = state.startMarker
        let latest = state.endMarker.addingTimeInterval(trailingOverscan - visibleSeconds)
        return min(max(proposed, earliest), max(earliest, latest))
    }

    /// Home always opens at the standard zoom, with NOW at the reserved rail boundary.
    /// Panning and pinching remain available, and bolus visibility never changes this geometry.
    private func restoreHomeFraming() {
        guard !isPinching, panBaseline == nil, !isInspectLatched else { return }
        visibleSeconds = MainChartHelper.Config.defaultVisibleSeconds
        state.updateStartEndMarkers()
        scrollToTrailingEdge()
        updateRenderWindow(force: true)
    }

    /// Anchors NOW to the fixed, shared progress-rail boundary.
    private func scrollToTrailingEdge() {
        // Never yank the chart out from under an active gesture (pan, pinch, or an
        // in-progress inspect/scrub); the next data tick after the gesture ends will
        // re-anchor to trailing as before.
        guard !isPinching, panBaseline == nil, !isInspectLatched else { return }
        momentumTask?.cancel()
        let now = Date.now
        currentTimeMarker = now
        let peek = HomeLayout.followForecastSeconds(
            visibleSeconds: visibleSeconds, fullWidth: fullViewportWidth, axisGutter: axisGutter
        )
        let trailingEdge = min(state.endMarker.addingTimeInterval(trailingOverscan), now.addingTimeInterval(peek))
        scrollPosition = clampedLeadingEdge(trailingEdge.addingTimeInterval(-visibleSeconds))
    }

    /// One-finger gesture: movement pans (with momentum on release); a press held in
    /// place for `Config.inspectHoldDelay` latches into inspect, after which dragging
    /// scrubs the selection until the finger lifts. Selection is rendered by a shell
    /// overlay and panning only mutates `scrollPosition` (a transform), so neither path
    /// ever re-lays the canvas.
    private var panAndInspectGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                momentumTask?.cancel()
                guard !isPinching else {
                    inspectHoldTask?.cancel()
                    edgePanTask?.cancel()
                    if selection != nil { selection = nil }
                    panBaseline = nil
                    touchDownTime = nil
                    isInspectLatched = false
                    return
                }
                lastTouchLocation = value.location
                if touchDownTime == nil {
                    touchDownTime = value.time
                    scheduleInspectHold()
                }

                // Once inspect has engaged, the rest of this touch scrubs the selection —
                // selection is rendered by a shell overlay, so scrubbing never re-lays
                // the canvas and stays gesture-rate smooth.
                if isInspectLatched {
                    updateSelection(atViewportX: value.location.x)
                    manageEdgePan(atViewportX: value.location.x)
                    return
                }

                let distance = hypot(value.translation.width, value.translation.height)
                if panBaseline == nil, distance < MainChartHelper.Config.inspectMovementTolerance {
                    // Finger is stationary: nothing to do here — the hold timer armed at
                    // touch-down will latch inspect if it stays that way.
                } else {
                    // Finger is travelling: pan. The touch can no longer become an inspect.
                    inspectHoldTask?.cancel()
                    if selection != nil { selection = nil }
                    if panBaseline == nil {
                        // Compensate for the distance already travelled inside the
                        // tolerance so the pan engages without a positional jump.
                        panBaseline = scrollPosition
                            .addingTimeInterval(timeDelta(forTranslation: value.translation.width))
                    }
                    if let baseline = panBaseline {
                        scrollPosition = clampedLeadingEdge(
                            baseline.addingTimeInterval(-timeDelta(forTranslation: value.translation.width))
                        )
                    }
                }
            }
            .onEnded { value in
                inspectHoldTask?.cancel()
                edgePanTask?.cancel()
                if selection != nil { selection = nil }
                touchDownTime = nil
                isInspectLatched = false
                lastTouchLocation = nil
                let wasPanning = panBaseline != nil
                panBaseline = nil
                guard wasPanning, !isPinching else { return }
                // Momentum: initial velocity in seconds of chart time per second.
                let velocity = -timeDelta(forTranslation: value.velocity.width)
                startMomentum(velocitySecondsPerSecond: velocity)
            }
    }

    /// Arms the inspect hold: after `Config.inspectHoldDelay`, if the touch is still down
    /// and has neither become a pan nor a pinch, latch into inspect mode at the finger's
    /// last known position — with a haptic tick so the mode change is felt.
    private func scheduleInspectHold() {
        inspectHoldTask?.cancel()
        inspectHoldTask = Task { @MainActor in
            try? await Task.sleep(
                nanoseconds: UInt64(MainChartHelper.Config.inspectHoldDelay * 1_000_000_000)
            )
            guard !Task.isCancelled,
                  touchDownTime != nil, // finger still down
                  panBaseline == nil, // touch has not become a pan
                  !isPinching,
                  !isInspectLatched
            else { return }

            isInspectLatched = true
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            scrubPointHaptic.prepare()
            if let location = lastTouchLocation {
                updateSelection(atViewportX: location.x, withPointHaptic: false)
            }
        }
    }

    /// Snaps a viewport x to the 5-minute glucose cadence and updates the selection, skipping
    /// no-op writes: against the +/-150 s lookup window the 300 s snap lands on exactly one
    /// reading, so jitter yields a new value only when crossing to another one.
    private func updateSelection(atViewportX x: CGFloat, withPointHaptic: Bool = true) {
        let raw = date(atViewportX: x)
        let quantum: TimeInterval = 300
        let snapped = Date(
            timeIntervalSince1970: (raw.timeIntervalSince1970 / quantum).rounded() * quantum
        )
        guard selection != snapped else { return }
        selection = snapped
        // A featherlight tick whenever the scrub lands on an actual glucose reading.
        if withPointHaptic, hasGlucoseReading(near: snapped) {
            scrubPointHaptic.selectionChanged()
            scrubPointHaptic.prepare()
        }
    }

    /// Whether a glucose reading exists within the selection matching window of `date`.
    private func hasGlucoseReading(near date: Date) -> Bool {
        let range = date.addingTimeInterval(-150) ... date.addingTimeInterval(150)
        return state.glucoseFromPersistence.contains { $0.date.map(range.contains) ?? false }
    }

    /// While scrubbing, a finger resting in the viewport's edge zones auto-pans the chart
    /// so the scrub can continue into off-screen data. Speed scales with edge depth; only
    /// `scrollPosition` (a transform) and the overlay selection are mutated, so this runs
    /// at frame rate without touching the canvas.
    private func manageEdgePan(atViewportX x: CGFloat) {
        let zone = MainChartHelper.Config.edgePanZoneWidth
        let inZone = x < zone || x > viewportWidth - zone
        guard inZone else {
            edgePanTask?.cancel()
            edgePanTask = nil
            return
        }
        guard edgePanTask == nil else { return }
        edgePanTask = Task { @MainActor in
            let frameDuration: TimeInterval = 1.0 / 60.0
            while !Task.isCancelled, isInspectLatched {
                guard let fingerX = lastTouchLocation?.x else { break }
                let leftDepth = max(0, zone - fingerX) / zone
                let rightDepth = max(0, fingerX - (viewportWidth - zone)) / zone
                let depth = max(leftDepth, rightDepth)
                guard depth > 0 else { break }

                let direction: TimeInterval = rightDepth > 0 ? 1 : -1
                let speed = TimeInterval(depth) * visibleSeconds * 0.5 // chart-seconds per second
                let next = clampedLeadingEdge(
                    scrollPosition.addingTimeInterval(direction * speed * frameDuration)
                )
                guard next != scrollPosition else { break } // domain edge reached
                scrollPosition = next
                updateSelection(atViewportX: fingerX)

                try? await Task.sleep(nanoseconds: UInt64(frameDuration * 1_000_000_000))
            }
            edgePanTask = nil
        }
    }

    /// Deceleration after a flick. Mutates only `scrollPosition` (a transform), so each
    /// frame costs a GPU translation — the same cost profile as live panning.
    private func startMomentum(velocitySecondsPerSecond initialVelocity: TimeInterval) {
        // Ignore tiny flicks.
        guard abs(initialVelocity) > visibleSeconds * 0.05 else { return }
        momentumTask?.cancel()
        momentumTask = Task { @MainActor in
            var velocity = initialVelocity
            let frameDuration: TimeInterval = 1.0 / 60.0
            let decayPerFrame = 0.97
            while !Task.isCancelled, abs(velocity) > visibleSeconds * 0.02 {
                try? await Task.sleep(nanoseconds: UInt64(frameDuration * 1_000_000_000))
                guard !Task.isCancelled else { return }
                let next = clampedLeadingEdge(scrollPosition.addingTimeInterval(velocity * frameDuration))
                guard next != scrollPosition else { return } // hit a domain edge
                scrollPosition = next
                velocity *= decayPerFrame
            }
        }
    }

    /// Two-finger pinch drives the zoom level continuously, anchored under the pinch
    /// centroid. Zoom changes re-lay the canvas, so commits are quantized to a geometric
    /// grid (`Config.zoomStepRatio`) to bound the number of re-layouts per pinch.
    private var magnifyGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .onChanged { value in
                momentumTask?.cancel()
                if pinchAnchor == nil {
                    let fraction = min(max(value.startAnchor.x, 0), 1)
                    pinchAnchor = (
                        visibleAtStart: visibleSeconds,
                        anchorDate: scrollPosition.addingTimeInterval(visibleSeconds * fraction),
                        anchorFraction: fraction
                    )
                }
                guard let pinch = pinchAnchor, value.magnification > 0 else { return }

                // Live pinch previews as a transform: stretch the already-
                // laid-out canvas about the centroid. Pinch out
                // (magnification > 1) narrows the visible window, i.e. zooms
                // in. Once the stretch drifts past the commit threshold, a
                // crisp re-layout is committed mid-gesture and the transform
                // continues from that new baseline.
                let proposed = min(
                    max(pinch.visibleAtStart / TimeInterval(value.magnification), MainChartHelper.Config.minVisibleSeconds),
                    MainChartHelper.Config.maxVisibleSeconds
                )
                pinchScale = CGFloat(visibleSeconds / proposed)

                let drift = MainChartHelper.Config.pinchCommitScaleDrift
                if pinchScale > drift || pinchScale < 1 / drift {
                    commitPinchZoom(proposed)
                }
            }
            .onEnded { _ in
                guard pinchAnchor != nil else { return }
                commitPinchZoom(visibleSeconds / TimeInterval(pinchScale))
                // The commit no-ops when the zoom quantizes back to the
                // current value; the preview must still un-stretch.
                pinchScale = 1
                pinchAnchor = nil
            }
    }

    /// Quantizes to the geometric zoom grid and re-lays the canvas exactly
    /// once: window re-anchor happens in the same transaction, else the
    /// commit first lays out the OLD window at the new zoom (a canvas up to
    /// 12x the viewport) before re-laying at the right size.
    private func commitPinchZoom(_ proposed: TimeInterval) {
        guard let pinch = pinchAnchor else { return }
        let ratio = MainChartHelper.Config.zoomStepRatio
        let step = (log(proposed / MainChartHelper.Config.defaultVisibleSeconds) / log(ratio)).rounded()
        var quantized = MainChartHelper.Config.defaultVisibleSeconds * pow(ratio, step)
        quantized = min(
            max(quantized, MainChartHelper.Config.minVisibleSeconds),
            MainChartHelper.Config.maxVisibleSeconds
        )
        // A no-op commit would just snap the preview back to 1 with no fresh
        // layout to justify it.
        guard quantized != visibleSeconds else { return }

        visibleSeconds = quantized
        scrollPosition = clampedLeadingEdge(
            pinch.anchorDate.addingTimeInterval(-quantized * pinch.anchorFraction)
        )
        updateRenderWindow(force: true)
        pinchScale = 1
    }

    /// Anchor for the live-pinch stretch: the centroid's layout position on
    /// the canvas, so the content under the fingers stays put on screen.
    private var pinchScaleAnchor: UnitPoint {
        guard let pinch = pinchAnchor, canvasWidth > 0 else { return .center }
        // The scale composes on top of the already-offset render, anchored in
        // the canvas's layout frame (origin at viewport 0) — so the centroid's
        // viewport position is the anchor and the content under the fingers
        // stays put on screen.
        return UnitPoint(x: pinch.anchorFraction * viewportWidth / canvasWidth, y: 0.5)
    }
}

// MARK: - Pinned y-axis overlay

/// Left gutter labels and a fine instrument grid. A label's y-coordinate is
/// mapped through the same actual data domain and measured plot rect as its series.
struct PrecisionPinnedAxis: View {
    let domain: ClosedRange<Double>
    let rect: CGRect
    let gutter: CGFloat
    let plotWidth: CGFloat
    let desiredCount: Int
    let showGrid: Bool

    private var ticks: [Double] {
        let span = domain.upperBound - domain.lowerBound
        guard span.isFinite, span > 0 else { return [] }
        let rawStep = span / Double(max(1, desiredCount))
        let magnitude = pow(10.0, floor(log10(rawStep)))
        let step = ([1.0, 2.0, 2.5, 5.0, 10.0].first { $0 * magnitude >= rawStep } ?? 10) * magnitude
        guard step.isFinite, step > 0 else { return [] }
        let first = ceil(domain.lowerBound / step) * step
        let count = max(0, min(12, Int(floor((domain.upperBound - first) / step + 0.000001)) + 1))
        return (0..<count).map { first + Double($0) * step }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            let span = domain.upperBound - domain.lowerBound
            if span > 0, span.isFinite {
                ForEach(ticks, id: \.self) { tick in
                    let y = rect.minY + rect.height * CGFloat(1 - (tick - domain.lowerBound) / span)
                    if showGrid {
                        Rectangle().fill(Color.secondary.opacity(0.23))
                            .frame(width: plotWidth, height: 0.5)
                            .position(x: gutter + plotWidth / 2, y: y)
                    }
                    Text(tick.formatted(.number.precision(.fractionLength(0...3))))
                        .font(.system(size: 9, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(BlackGoldChrome.mutedText)
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: max(gutter - 5, 1), alignment: .trailing)
                        .position(x: (gutter - 5) / 2, y: y)
                }
                Rectangle().fill(Color.secondary.opacity(0.45))
                    .frame(width: 0.5, height: rect.height)
                    .position(x: gutter, y: rect.midY)
                Rectangle().fill(Color.secondary.opacity(0.42))
                    .frame(width: plotWidth, height: 0.5)
                    .position(x: gutter + plotWidth / 2, y: rect.maxY)
            }
        }
        .allowsHitTesting(false)
    }
}

struct PrecisionPanePlotFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// The graph is in actual IOB units. Expand for real history/projections;
/// palette endpoints never restrict the numerical display.
@MainActor func precisionIobDomain(state: Home.StateModel) -> ClosedRange<Double> {
    let projections = state.iobProjection.map(\.value).filter(\.isFinite)
    let lower = min(0, NSDecimalNumber(decimal: state.minValueIobChart).doubleValue, projections.min() ?? 0)
    let upper = max(0.1, NSDecimalNumber(decimal: state.maxValueIobChart).doubleValue, projections.max() ?? 0)
    return lower ... upper
}

struct PrecisionBasalDomainKey: PreferenceKey {
    static let defaultValue: Double = 0.1
    static func reduce(value: inout Double, nextValue: () -> Double) { value = max(value, nextValue()) }
}

// MARK: - Canvas (laid out once per data / zoom change; translated while panning)

struct MainChartCanvas: View {
    var state: Home.StateModel
    var units: GlucoseUnits
    var highGlucose: Decimal
    var lowGlucose: Decimal
    var currentGlucoseTarget: Decimal
    var glucoseColorScheme: GlucoseColorScheme
    var displayXgridLines: Bool
    var displayYgridLines: Bool
    var thresholdLines: Bool
    var visibleSeconds: TimeInterval
    /// Rendered slice of the domain; all panes share this x-scale.
    var windowStart: Date
    var windowEnd: Date
    var canvasWidth: CGFloat
    var paneHeadingHeight: CGFloat
    var basalHeight: CGFloat
    var mainHeight: CGFloat
    var cobIobHeight: CGFloat
    var activityHeight: CGFloat
    var activity: PrecisionActivityHistory
    var glucoseYDomain: ClosedRange<Decimal>
    var currentTimeMarker: Date = .now

    @State var basalProfiles: [BasalProfile] = []
    @State var preparedTempBasals: [PreparedTempBasal] = []
    /// Cached, not computed: Swift Charts reads this once per mark, so rescanning both series per read is quadratic.
    @State var basalDomainMax: Double = 0.1

    // Computed (not stored) on purpose: stored properties participate in SwiftUI's
    // change detection, and a stored reference initialized per-init could mark this view
    // as "changed" on every parent body evaluation — i.e. on every pan frame — defeating
    // the body skip this whole architecture depends on.
    var context: NSManagedObjectContext { CoreDataStack.shared.persistentContainer.viewContext }

    @Environment(\.colorScheme) var colorScheme
    @Environment(\.calendar) var calendar

    var upperLimit: Decimal {
        units == .mgdL ? 400 : 22.2
    }

    // The point series sliced to the render window: marks outside the window
    // clip invisibly but still cost layout, so with 72h loaded an unfiltered
    // re-layout (every pinch step) does 3x the work for nothing.
    var windowedGlucose: [GlucoseStored] {
        state.glucoseFromPersistence.filter { entry in
            guard let date = entry.date else { return false }
            return date >= windowStart && date <= windowEnd
        }
    }

    var windowedInsulin: [PumpEventStored] {
        state.insulinFromPersistence.filter { entry in
            guard let date = entry.timestamp else { return false }
            return date >= windowStart && date <= windowEnd
        }
    }

    var windowedCarbs: [CarbEntryStored] {
        state.carbsFromPersistence.filter { entry in
            guard let date = entry.date else { return false }
            return date >= windowStart && date <= windowEnd
        }
    }

    var windowedFPUs: [CarbEntryStored] {
        state.fpusFromPersistence.filter { entry in
            guard let date = entry.date else { return false }
            return date >= windowStart && date <= windowEnd
        }
    }

    var windowedDeterminations: [OrefDetermination] {
        state.enactedAndNonEnactedDeterminations.filter { entry in
            guard let date = entry.deliverAt else { return false }
            return date >= windowStart && date <= windowEnd
        }
    }

    /// Coordinate space for plot-frame preferences; pane-local plot rects let the
    /// shell's selection overlay match the charts' real plot areas.
    static let coordinateSpaceName = "mainChartCanvas"

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: paneHeadingHeight)
            mainChart
            Color.clear.frame(height: paneHeadingHeight)
            cobIobChart
            Color.clear.frame(height: paneHeadingHeight)
            basalChart
            if activityHeight > 0 {
                Color.clear.frame(height: paneHeadingHeight)
                precisionHeartRateChart
                Color.clear.frame(height: paneHeadingHeight)
                precisionStepChart
            }
        }
        .preference(key: PrecisionBasalDomainKey.self, value: basalDomainMax)
        .frame(width: canvasWidth)
        .coordinateSpace(name: Self.coordinateSpaceName)
        .onAppear {
            calculateTempBasals()
            // without pump history nothing else fills the profile line
            calculateBasals()
        }
    }
}

/// Plot-area rect of the COB/IOB pane in canvas coordinates (y is offset-independent).
struct CobIobPlotFrameKey: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

// MARK: - Main (glucose) chart pane

extension MainChartCanvas {
    func precisionPlotFrame(_ proxy: ChartProxy, pane: String) -> some View {
        GeometryReader { geo in
            if let anchor = proxy.plotFrame {
                let chart = geo.frame(in: .named(Self.coordinateSpaceName))
                let plot = geo[anchor].offsetBy(dx: chart.minX, dy: chart.minY)
                Color.clear.preference(key: PrecisionPanePlotFramesKey.self, value: [pane: plot])
            }
        }
    }

    var mainChart: some View {
        // slice each series once per layout; these were computed properties
        // re-evaluated on every reference (glucose alone was scanned 3x)
        let glucose = windowedGlucose
        let insulin = windowedInsulin
        let carbs = windowedCarbs
        let fpus = windowedFPUs
        let insulinMarks = InsulinView(
            glucoseData: glucose, insulinData: insulin, units: state.units,
            bolusDisplayThreshold: state.bolusDisplayThreshold,
            plotWidth: canvasWidth, plotDuration: windowEnd.timeIntervalSince(windowStart),
            plotHeight: mainHeight, glucoseYDomain: glucoseYDomain
        )
        let peaks = state.showGlucosePeaks
            ? BGTPPeakPicker.pick(data: state.glucoseFromPersistence, windowHours: visibleSeconds / 3600 / 4)
                .filter { $0.date >= windowStart && $0.date <= windowEnd }
            : []

        return Chart {
            if thresholdLines {
                RectangleMark(
                    xStart: .value("Start", windowStart), xEnd: .value("End", windowEnd),
                    yStart: .value("Low", units == .mgdL ? lowGlucose : lowGlucose.asMmolL),
                    yEnd: .value("High", units == .mgdL ? highGlucose : highGlucose.asMmolL)
                )
                .foregroundStyle(Color.loopGreen.opacity(0.16))
                .accessibilityHidden(true)
            }
            drawCurrentTimeMarker()
            drawThresholdLines()

            GlucoseTargetsView(
                targetProfiles: state.targetProfiles
            )

            OverrideView(
                state: state,
                overrides: state.overrides,
                overrideRunStored: state.overrideRunStored,
                units: state.units,
                viewContext: context
            )

            TempTargetView(
                tempTargetStored: state.tempTargetStored,
                tempTargetRunStored: state.tempTargetRunStored,
                units: state.units,
                viewContext: context
            )

            insulinMarks

            CarbView(
                glucoseData: glucose,
                units: state.units,
                carbData: carbs,
                fpuData: fpus,
                minValue: units == .mgdL ? state.minYAxisValue : state.minYAxisValue
                    .asMmolL
            )

            ForecastView(
                preprocessedData: state.preprocessedData,
                minForecast: state.minForecast,
                maxForecast: state.maxForecast,
                units: state.units,
                maxValue: state.maxYAxisValue,
                forecastDisplayType: state.forecastDisplayType,
                lastDeterminationDate: state.determinationsFromPersistence.first?.deliverAt ?? .distantPast
            )

            GlucoseChartView(
                glucoseData: glucose,
                units: state.units,
                highGlucose: state.highGlucose,
                lowGlucose: state.lowGlucose,
                currentGlucoseTarget: state.currentGlucoseTarget,
                isSmoothingEnabled: state.isSmoothingEnabled,
                glucoseColorScheme: state.glucoseColorScheme
            )
        }
        .frame(width: canvasWidth, height: mainHeight)
        .chartXScale(domain: windowStart ... windowEnd)
        .chartXAxis { mainChartXAxis }
        .chartYAxis(.hidden)
        .chartYScale(domain: glucoseYDomain)
        .chartOverlay { proxy in
            ZStack {
                precisionPlotFrame(proxy, pane: "glucose")
                if !peaks.isEmpty {
                    BGTPPeakLabelsOverlay(
                        proxy: proxy, peaks: peaks, glucose: glucose, carbs: carbs,
                        insulinMarks: insulinMarks, units: state.units,
                        glucoseColorScheme: state.glucoseColorScheme,
                        highGlucose: state.highGlucose, lowGlucose: state.lowGlucose,
                        target: state.currentGlucoseTarget
                    )
                }
            }
        }
        .chartLegend(.hidden)
        .chartForegroundStyleScale([
            "iob": Color.insulin,
            "uam": Color.uam,
            "zt": Color.zt,
            "cob": Color.orange
        ])
    }
}

// MARK: - Change detection

/// Explicit equality so SwiftUI provably skips the canvas body during panning/momentum
/// (which only change the shell's offset). Data updates still propagate: they arrive via
/// Observation tracking of `state`, which invalidates the body independently of this check.
extension MainChartCanvas: Equatable {
    static func == (lhs: MainChartCanvas, rhs: MainChartCanvas) -> Bool {
        lhs.state === rhs.state &&
            lhs.units == rhs.units &&
            lhs.highGlucose == rhs.highGlucose &&
            lhs.lowGlucose == rhs.lowGlucose &&
            lhs.currentGlucoseTarget == rhs.currentGlucoseTarget &&
            lhs.glucoseColorScheme == rhs.glucoseColorScheme &&
            lhs.displayXgridLines == rhs.displayXgridLines &&
            lhs.displayYgridLines == rhs.displayYgridLines &&
            lhs.thresholdLines == rhs.thresholdLines &&
            lhs.visibleSeconds == rhs.visibleSeconds &&
            lhs.windowStart == rhs.windowStart &&
            lhs.windowEnd == rhs.windowEnd &&
            lhs.canvasWidth == rhs.canvasWidth &&
            lhs.paneHeadingHeight == rhs.paneHeadingHeight &&
            lhs.basalHeight == rhs.basalHeight &&
            lhs.mainHeight == rhs.mainHeight &&
            lhs.cobIobHeight == rhs.cobIobHeight &&
            lhs.activityHeight == rhs.activityHeight &&
            lhs.activity == rhs.activity &&
            lhs.glucoseYDomain == rhs.glucoseYDomain &&
            lhs.currentTimeMarker == rhs.currentTimeMarker
    }
}


// MARK: - Read-only BGTP activity history
// This is an independent display snapshot, not input to Boost.
// HealthKit statistics use its consolidated step totals, and direct Garmin
// intervals take precedence where present. Missing intervals remain missing.
struct PrecisionActivityHistory: Equatable {
    struct Reading: Codable, Equatable, Identifiable {
        let start: Date
        let end: Date
        let value: Double
        var id: Date { end }
    }

    var heartRate: [Reading] = []
    var steps: [Reading] = []
    var resting: Double?
    // Resting HR and step totals remain read-only values from Loop Info.
    var boostResting: Double?
    var boostSteps30: Double?
    var boostSteps60: Double?

    // Inspect only recorded samples near the selected CGM timestamp; do not
    // bridge gaps or reuse the current Boost activity snapshot.
    func selectedHeartRate(at date: Date) -> Reading? {
        guard date <= Date.now else { return nil }
        return heartRate.filter {
            $0.value.isFinite && $0.value > 0 && $0.end <= Date.now
                && abs($0.end.timeIntervalSince(date)) <= 150
        }.min {
            let left = abs($0.end.timeIntervalSince(date))
            let right = abs($1.end.timeIntervalSince(date))
            return left == right ? $0.end < $1.end : left < right
        }
    }

    // A plotted bar is the recorded interval's average cadence, not a
    // rolling step count. Half-open intervals avoid double-counting edges.
    func selectedStepRate(at date: Date) -> Reading? {
        guard date <= Date.now else { return nil }
        return steps.filter {
            $0.value.isFinite && $0.value >= 0 && $0.start <= date && date < $0.end
        }.max { $0.start < $1.start }
    }

    static func selectionNumber(_ value: Double?, cadence: Bool = false) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0 ... (cadence ? 1 : 0))))
    }

    private static func headerNumber(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0)))
    }
    // The plotted HR samples are measured values from HealthKit and direct Garmin.
    // Use their actual timestamps rather than the algorithm snapshot's refresh time.
    // Never present an old measurement as current or use it as an algorithm input.
    func headerHeartRate(at now: Date) -> String {
        guard let latest = heartRate.filter({
            $0.end <= now && $0.value.isFinite && $0.value > 0
        }).max(by: { $0.end < $1.end }) else { return "—" }
        let minutes = Int(now.timeIntervalSince(latest.end) / 60)
        let age: String
        if minutes == 0 {
            age = "<1m"
        } else if minutes < 60 {
            age = "\(minutes)m"
        } else {
            age = "\(minutes / 60)h \(minutes % 60)m"
        }
        let prefix = minutes >= 15 ? "Last " : ""
        return prefix + Self.headerNumber(latest.value) + " · " + age
    }
    var headerResting: String { "Resting " + Self.headerNumber(boostResting) }
    var headerSteps30: String { "30m: " + Self.headerNumber(boostSteps30.map { $0.rounded(.towardZero) }) }
    var headerSteps60: String { "60m: " + Self.headerNumber(boostSteps60.map { $0.rounded(.towardZero) }) }

    static let hrColor = Color(red: 1, green: 0.33, blue: 0.40)
    static let stepColor = Color(red: 0.22, green: 0.84, blue: 0.76)

    // Use the rendered time slice, not the complete 72-hour history.
    // The pinned axis and canvas share these domains so panning stays aligned.
    func hrDomain(from start: Date, to end: Date) -> ClosedRange<Double> {
        var values = heartRate.filter { $0.end >= start && $0.end <= end }.map(\.value)
        if let resting = boostResting, resting.isFinite, resting > 0 { values.append(resting) }
        guard let low = values.min(), let high = values.max() else { return 50 ... 110 }
        var lower = max(0, floor((low - 10) / 10) * 10)
        var upper = ceil((high + 10) / 10) * 10
        // Avoid exaggerating tiny fluctuations; always show at least 60 bpm.
        if upper - lower < 60 {
            let center = (lower + upper) / 2
            lower = max(0, floor((center - 30) / 10) * 10)
            upper = max(upper, lower + 60)
        }
        return lower ... upper
    }

    func stepDomain(from start: Date, to end: Date) -> ClosedRange<Double> {
        let peak = steps.filter { $0.end > start && $0.start < end }.map(\.value).max() ?? 0
        let tick = peak <= 50 ? 10.0 : peak <= 100 ? 20.0 : 40.0
        // Zero remains the true origin; allow headroom and expand for higher cadence.
        return 0 ... max(30, ceil((peak * 1.10) / tick) * tick)
    }

    // Only measured chart samples are persisted; the HR header uses those
    // readings and their age. Other headers retain the Boost freshness checks.
    private struct Cached: Codable {
        let heartRate: [Reading]
        let steps: [Reading]
    }

    @MainActor func restoringHistory(now: Date) -> Self {
        guard let data = BGTPActivityArchive.read("home-chart.json"),
              let cached = try? JSONDecoder().decode(Cached.self, from: data)
        else { return self }
        let since = now.addingTimeInterval(-72 * 3600)
        var result = self
        result.heartRate = Self.unique(cached.heartRate + heartRate, since: since, now: now)
        result.steps = Self.mergeSteps(cached.steps, preferred: steps, since: since, now: now)
        return result
    }

    @MainActor private func persistHistory() {
        guard !heartRate.isEmpty || !steps.isEmpty,
              let data = try? JSONEncoder().encode(Cached(heartRate: heartRate, steps: steps))
        else { return }
        BGTPActivityArchive.write(data, name: "home-chart.json")
    }

    // Preferred actual intervals replace overlapping older intervals, rather
    // than adding Garmin counts to Apple Health totals for the same time.
    static func mergeSteps(_ older: [Reading], preferred: [Reading], since: Date, now: Date) -> [Reading] {
        let incoming = unique(preferred, since: since, now: now)
        return unique(older.filter { row in
            !incoming.contains { $0.start < row.end && $0.end > row.start }
        } + incoming, since: since, now: now)
    }

    @MainActor static func fetch(now: Date, previous: Self) async -> Self {
        let since = now.addingTimeInterval(-72 * 3600)
        let store = HKHealthStore()
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let sinceMs = since.timeIntervalSince1970 * 1000
        let nowMs = now.timeIntervalSince1970 * 1000
        let direct = GarminActivityStore.shared
        let garminHR = direct.chartHeartRate(sinceMs: sinceMs, nowMs: nowMs).compactMap { sample -> Reading? in
            guard sample.value.isFinite, sample.value > 0 else { return nil }
            let date = Date(timeIntervalSince1970: sample.endMs / 1000)
            return Reading(start: date, end: date, value: sample.value)
        }
        let garminSteps = direct.chartStepSamples(sinceMs: sinceMs, nowMs: nowMs).compactMap { sample -> Reading? in
            let start = Date(timeIntervalSince1970: sample.startMs / 1000)
            let end = Date(timeIntervalSince1970: sample.endMs / 1000)
            let minutes = end.timeIntervalSince(start) / 60
            guard minutes > 0, sample.value.isFinite, sample.value >= 0,
                  Calendar.current.isDate(start, inSameDayAs: end) else { return nil }
            // Only the interval mean is known from the counter, never invented minute samples.
            return Reading(start: start, end: end, value: sample.value / minutes)
        }
        var result = previous.restoringHistory(now: now)
        if HKHealthStore.isHealthDataAvailable() {
            if let hr = HKQuantityType.quantityType(forIdentifier: .heartRate) {
                let values: [Reading]? = await answer(within: 8, else: nil) { finish in
                    let query = HKSampleQuery(
                        sampleType: hr,
                        predicate: HKQuery.predicateForSamples(withStart: since, end: now, options: .strictEndDate),
                        limit: HKObjectQueryNoLimit,
                        sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
                    ) { _, samples, error in
                        guard error == nil else { finish(nil); return }
                        finish((samples as? [HKQuantitySample] ?? []).compactMap { row in
                            let value = row.quantity.doubleValue(for: bpm)
                            guard value.isFinite, value > 0 else { return nil }
                            return Reading(start: row.endDate, end: row.endDate, value: value)
                        })
                    }
                    store.execute(query)
                }
                if let values { result.heartRate = unique(result.heartRate + values + garminHR, since: since, now: now) }
            }
            if let step = HKQuantityType.quantityType(forIdentifier: .stepCount) {
                let values: [Reading]? = await answer(within: 8, else: nil) { finish in
                    let query = HKStatisticsCollectionQuery(
                        quantityType: step,
                        quantitySamplePredicate: HKQuery.predicateForSamples(withStart: since, end: now),
                        options: .cumulativeSum,
                        anchorDate: Calendar.current.startOfDay(for: now),
                        intervalComponents: DateComponents(minute: 5)
                    )
                    query.initialResultsHandler = { _, collection, error in
                        guard error == nil, let collection else { finish(nil); return }
                        var rows: [Reading] = []
                        collection.enumerateStatistics(from: since, to: now) { stats, _ in
                            guard stats.startDate >= since, stats.endDate <= now,
                                  let value = stats.sumQuantity()?.doubleValue(for: .count()),
                                  value.isFinite, value >= 0 else { return }
                            rows.append(Reading(start: stats.startDate, end: stats.endDate, value: value / 5))
                        }
                        finish(rows)
                    }
                    store.execute(query)
                }
                if let values { result.steps = mergeSteps(result.steps, preferred: values, since: since, now: now) }
            }
            if let resting = HKQuantityType.quantityType(forIdentifier: .restingHeartRate) {
                let value: Double? = await answer(within: 8, else: nil) { finish in
                    let query = HKSampleQuery(
                        sampleType: resting, predicate: HKQuery.predicateForSamples(withStart: since, end: now),
                        limit: 1, sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
                    ) { _, samples, _ in
                        finish((samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: bpm))
                    }
                    store.execute(query)
                }
                result.resting = value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            }
        }
        result.heartRate = unique(result.heartRate + garminHR, since: since, now: now)
        // Do not add a direct Garmin interval to overlapping HealthKit totals.
        result.steps = mergeSteps(result.steps, preferred: garminSteps, since: since, now: now)
        if !Task.isCancelled { result.persistHistory() }
        let snapshot = BoostActivityStore.shared.snapshot.flatMap { $0.isFresh(at: Date()) ? $0 : nil }
        result.boostResting = snapshot.flatMap { $0.restingHeartRate.isFinite && $0.restingHeartRate > 0 ? $0.restingHeartRate : nil }
        result.boostSteps30 = snapshot.flatMap { $0.stepsAvailable != false ? $0.steps30min : nil }
        result.boostSteps60 = snapshot.flatMap { $0.stepsAvailable != false ? $0.steps60min : nil }
        return result
    }

    private static func unique(_ rows: [Reading], since: Date, now: Date) -> [Reading] {
        var byEnd: [Date: Reading] = [:]
        for row in rows where row.end >= since && row.end <= now && row.start <= row.end && row.value.isFinite && row.value >= 0 { byEnd[row.end] = row }
        return byEnd.values.sorted { $0.end < $1.end }
    }
}

/// Fixed-value activity palettes. Axis expansion changes stop positions, not
/// the color assigned to a measured bpm or steps/min value.
private struct PrecisionActivityPalette {
    struct Stop {
        let value: Double
        let red: Double
        let green: Double
        let blue: Double
        init(_ value: Double, _ red: Double, _ green: Double, _ blue: Double) {
            self.value = value
            self.red = red / 255
            self.green = green / 255
            self.blue = blue / 255
        }
    }

    let stops: [Stop]
    static let heart = Self(stops: [
        Stop(60, 255, 173, 181), Stop(90, 255, 120, 133),
        Stop(120, 255, 67, 86), Stop(150, 211, 36, 57), Stop(180, 165, 16, 38)
    ])
    static let steps = Self(stops: [
        Stop(0, 179, 255, 245), Stop(35, 102, 237, 219),
        Stop(70, 38, 205, 187), Stop(105, 0, 157, 159), Stop(140, 0, 107, 118)
    ])

    func color(at value: Double, highlight: Bool = false) -> Color {
        let v = min(max(value, stops[0].value), stops[stops.count - 1].value)
        let index = stops.firstIndex { $0.value >= v } ?? stops.count - 1
        let lo = stops[max(0, index - 1)]
        let hi = stops[index]
        let t = hi.value == lo.value ? 0 : (v - lo.value) / (hi.value - lo.value)
        let lift = highlight ? 0.22 : 0.0
        func channel(_ a: Double, _ b: Double) -> Double {
            let c = a + (b - a) * t
            return c + (1 - c) * lift
        }
        return Color(red: channel(lo.red, hi.red), green: channel(lo.green, hi.green), blue: channel(lo.blue, hi.blue))
    }

    func gradient(domain: ClosedRange<Double>, opacity: Double, highlight: Bool = false) -> LinearGradient {
        let span = max(domain.upperBound - domain.lowerBound, 0.001)
        let values = [domain.lowerBound]
            + stops.map(\.value).filter { $0 > domain.lowerBound && $0 < domain.upperBound }
            + [domain.upperBound]
        let gradientStops = values.map { v in
            Gradient.Stop(color: color(at: v, highlight: highlight).opacity(opacity),
                          location: CGFloat((v - domain.lowerBound) / span))
        }
        return LinearGradient(stops: gradientStops, startPoint: .bottom, endPoint: .top)
    }
}

extension MainChartCanvas {
    private var precisionHeartRateChart: some View {
        let rows = activity.heartRate.filter { $0.end >= windowStart && $0.end <= windowEnd }
        let domain = activity.hrDomain(from: windowStart, to: windowEnd)
        let color = PrecisionActivityHistory.hrColor
        let palette = PrecisionActivityPalette.heart
        let fill = palette.gradient(domain: domain, opacity: 0.60)
        let stroke = palette.gradient(domain: domain, opacity: 1, highlight: true)
        // Connecting separate readings across large holes would imply measured activity.
        let segments = rows.reduce(into: [[PrecisionActivityHistory.Reading]]()) { groups, item in
            if let last = groups.last?.last, item.end.timeIntervalSince(last.end) <= 15 * 60 {
                groups[groups.count - 1].append(item)
            } else {
                groups.append([item])
            }
        }
        return Chart {
            drawCurrentTimeMarker()
            if let resting = activity.boostResting, resting.isFinite, resting > 0 {
                RuleMark(y: .value("Resting HR", resting))
                    .foregroundStyle(color.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
            }
            ForEach(segments.indices, id: \.self) { index in
                ForEach(segments[index]) { row in
                    AreaMark(x: .value("Time", row.end),
                             yStart: .value("Floor", domain.lowerBound),
                             yEnd: .value("HR", row.value),
                             series: .value("Segment", index))
                        .foregroundStyle(fill)
                        .alignsMarkStylesWithPlotArea()
                    LineMark(x: .value("Time", row.end), y: .value("HR", row.value),
                             series: .value("Segment", index))
                        .foregroundStyle(stroke)
                        .alignsMarkStylesWithPlotArea()
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                    PointMark(x: .value("Time", row.end), y: .value("HR", row.value))
                        .foregroundStyle(palette.color(at: row.value, highlight: true)).symbolSize(7)
                }
            }
        }
        .chartLegend(.hidden)
        .frame(width: canvasWidth, height: activityHeight)
        .chartXScale(domain: windowStart ... windowEnd)
        .chartYScale(domain: domain)
        .chartXAxis { mainChartXAxis }
        .chartYAxis(.hidden)
        .chartOverlay { proxy in
            precisionPlotFrame(proxy, pane: "hr")
        }
    }

    private var precisionStepChart: some View {
        let rows = activity.steps.filter { $0.end > windowStart && $0.start < windowEnd }
        let palette = PrecisionActivityPalette.steps
        let domain = activity.stepDomain(from: windowStart, to: windowEnd)
        let fill = palette.gradient(domain: domain, opacity: 0.90)
        return Chart {
            drawCurrentTimeMarker()
            ForEach(rows) { row in
                RectangleMark(
                    xStart: .value("Start", row.start), xEnd: .value("End", row.end),
                    yStart: .value("Zero", 0.0), yEnd: .value("Steps/min", row.value)
                )
                .foregroundStyle(fill)
                .alignsMarkStylesWithPlotArea()
            }
        }
        .chartLegend(.hidden)
        .frame(width: canvasWidth, height: activityHeight)
        .chartXScale(domain: windowStart ... windowEnd)
        .chartYScale(domain: domain)
        .chartXAxis { basalChartXAxis }
        .chartYAxis(.hidden)
        .chartOverlay { proxy in
            precisionPlotFrame(proxy, pane: "steps")
        }
    }

}
