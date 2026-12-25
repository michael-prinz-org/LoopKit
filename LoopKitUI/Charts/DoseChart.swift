//
//  DoseChart.swift
//  LoopUI
//
//  Copyright © 2025 LoopKit Authors. All rights reserved.
//

import Foundation
import LoopKit
import SwiftCharts
import UIKit

fileprivate struct DosePointsCache {
    let autoBolus: [ChartPoint]
    let manualBolus: [ChartPoint]
    /// The colors of the points above, in the same order.
    let autoBolusColors: [UIColor]
    let manualBolusColors: [UIColor]
    /// The outline of the reduced basal bars, along the zero line between them.
    let basalReduction: [ChartPoint]
    /// The reduced basal bars to fill, each one closed at the zero line.
    let basalReductionFill: [ChartPoint]
    /// The points a long press snaps to, sorted by date: each bolus, and both ends of each reduced basal bar,
    /// at the place they are drawn and labelled with the dose (U) and how strongly it acts, or the net basal rate (U/h).
    let highlight: [ChartPoint]
    /// The scale the points were placed on.
    let scale: DoseChartScale
}

/// The insulin delivery chart's two scales on one axis. Above the zero line, boluses in U, from 0 up to 2
/// (two thirds of the chart); below it, basal reduced from the schedule in U/hour, from 0 down to -1 (one third).
struct DoseChartScale: Equatable {
    /// The chart positions of the top and the bottom.
    static let top: Double = 2
    static let bottom: Double = -1

    /// The bolus at the top of the chart, in U: the largest bolus shown, rounded up to a whole unit, at least 1 U.
    let topBolusUnits: Double
    /// The basal reduction at the bottom of the chart, in U/hour: the highest scheduled basal rate, or the deepest
    /// reduction shown if that is deeper (a preset can raise the scheduled rate above the schedule's highest),
    /// rounded up to a tenth of a unit, so its label (-0.9) fits the narrow axis column. 1 U/hour when neither is known.
    let bottomBasalReduction: Double

    /// - Parameters:
    ///   - bolusUnits: The boluses shown, in U.
    ///   - basalReductions: How far each reduced basal shown ran below the schedule, in U/hour (positive).
    ///   - maximumScheduledBasalRate: The highest rate of the basal schedule, in U/hour.
    init(bolusUnits: [Double], basalReductions: [Double], maximumScheduledBasalRate: Double?) {
        // A small tolerance, so a bolus of 3 U stored as 3.0000000001 does not take the scale to 4 U
        topBolusUnits = max(1, ((bolusUnits.max() ?? 0) - 1e-6).rounded(.up))
        let deepest = max(maximumScheduledBasalRate ?? 0, basalReductions.max() ?? 0)
        // The same tolerance, so 1.4 U/hour stored as 1.4000000001 stays 1.4; at least 0.1, never 0 to divide by
        bottomBasalReduction = deepest > .ulpOfOne ? max(0.1, ((deepest - 1e-6) * 10).rounded(.up) / 10) : 1
    }

    /// Where a bolus of `units` U is drawn.
    func position(bolusUnits units: Double) -> Double {
        Self.top * units / topBolusUnits
    }

    /// Where a basal reduced by `reduction` U/hour (positive) is drawn.
    func position(basalReduction reduction: Double) -> Double {
        Self.bottom * min(reduction, bottomBasalReduction) / bottomBasalReduction
    }
}

/// Boluses in U, each colored by how strongly it acts at `activityDate`, and the basal reduced from the schedule.
/// Only the boluses carry color: the reduced basal and the now line are neutral.
public class DoseChart: ChartProviding {
    private static let basalReductionColor = UIColor(red: 0x82 / 255, green: 0x96 / 255, blue: 0xAA / 255, alpha: 1)

    public init() {
        doseEntries = []
    }

    public var doseEntries: [DoseEntry] {
        didSet {
            pointsCache = nil
        }
    }

    /// The highest rate of the basal schedule, in U/hour: the bottom of the chart, where basal reduced
    /// by that much is drawn.
    public var maximumScheduledBasalRate: Double? {
        didSet {
            pointsCache = nil
        }
    }

    /// How each insulin type acts over time; nil is the type of doses without one. A bolus of a type that is
    /// missing here is drawn in the insulin color.
    public var activityCurves: [InsulinType?: InsulinActivityCurve] = [:] {
        didSet {
            pointsCache = nil
        }
    }

    /// The time the boluses' effect is shown for: now, as of the last update.
    public var activityDate = Date() {
        didSet {
            pointsCache = nil
        }
    }

    private var pointsCache: DosePointsCache? {
        didSet {
            if let pointsCache = pointsCache, let lastDate = pointsCache.autoBolus.last?.x as? ChartAxisValueDate {
                endDate = lastDate.date
            }
        }
    }

    /// The minimum range to display for insulin values.
    private let doseDisplayRangePoints: [ChartPoint] = [0, 1].map {
        return ChartPoint(
            x: ChartAxisValue(scalar: 0),
            y: ChartAxisValueInt($0)
        )
    }

    public private(set) var endDate: Date?

    private var doseChartCache: ChartPointsTouchHighlightLayerViewCache?
}

public extension DoseChart {
    func didReceiveMemoryWarning() {
        pointsCache = nil
        doseChartCache = nil
    }

    func generate(withFrame frame: CGRect, xAxisModel: ChartAxisModel, xAxisValues: [ChartAxisValue], axisLabelSettings: ChartLabelSettings, guideLinesLayerSettings: ChartGuideLinesLayerSettings, colors: ChartColorPalette, chartSettings: ChartSettings, labelsWidthY: CGFloat, gestureRecognizer: UIGestureRecognizer?, traitCollection: UITraitCollection, highlightLabelOffsetY: CGFloat) -> Chart
    {
        var chartSettings = chartSettings
        chartSettings.labelsToAxisSpacingX = -10
        
        let startDate = ChartAxisValueDate.dateFromScalar(xAxisValues.first!.scalar)
        
        let points = generateDosePoints(startDate: startDate, insulinColor: colors.insulinTint)
        
        // Above 0 boluses in U, below 0 basal reduced from the schedule in U/hour, each on its own scale.
        // The axis reads the value at the top, 0 and the (negative) value at the bottom, numbers only: the
        // axis column is too narrow for units, so the status screen puts them in the chart's title.
        let scaleFormatter = NumberFormatter()
        scaleFormatter.numberStyle = .decimal
        scaleFormatter.maximumFractionDigits = 1
        let bottomLabel = scaleFormatter.string(from: NSNumber(value: -points.scale.bottomBasalReduction)) ?? ""
        let topLabel = scaleFormatter.string(from: NSNumber(value: points.scale.topBolusUnits)) ?? ""
        let zeroLabel = scaleFormatter.string(from: NSNumber(value: 0)) ?? "0"
        let yAxisValues: [ChartAxisValue] = [
            ChartAxisValueString(bottomLabel, order: Int(DoseChartScale.bottom), labelSettings: axisLabelSettings),
            ChartAxisValueString(zeroLabel, order: 0, labelSettings: axisLabelSettings),
            ChartAxisValueString("", order: 1, labelSettings: axisLabelSettings),
            ChartAxisValueString(topLabel, order: Int(DoseChartScale.top), labelSettings: axisLabelSettings)
        ]
        
        let yAxisModel = ChartAxisModel(axisValues: yAxisValues, lineColor: colors.axisLine, labelSpaceReservationMode: .fixed(labelsWidthY))

        let coordsSpace = ChartCoordsSpaceLeftBottomSingleAxis(chartSettings: chartSettings, chartFrame: frame, xModel: xAxisModel, yModel: yAxisModel)

        let (xAxisLayer, yAxisLayer, innerFrame) = (coordsSpace.xAxisLayer, coordsSpace.yAxisLayer, coordsSpace.chartInnerFrame)

        // Each marker row owns one band between y-axis values; shrink markers so they fit the band on short charts
        let bandHeight = innerFrame.height / CGFloat(yAxisValues.count - 1)
        let manualBolusPointSize = min(18, bandHeight * 0.9)
        let autoBolusPointSize = manualBolusPointSize * (12 / 18)
        
        // Reduced basal bars, hanging from the zero line: as wide as the reduction lasted,
        // as deep as the rate below the schedule in U/hour.
        let basalReductionArea: ChartLayer?
        let basalReductionLine: ChartLayer?

        if points.basalReduction.count > 0 {
            basalReductionArea = ChartPointsFillsLayer(
                xAxis: xAxisLayer.axis,
                yAxis: yAxisLayer.axis,
                fills: [ChartPointsFill(
                    chartPoints: points.basalReductionFill,
                    fillColor: Self.basalReductionColor.withAlphaComponent(0.5),
                    createContainerPoints: false
                )]
            )
            let lineModel = ChartLineModel(chartPoints: points.basalReduction, lineColor: Self.basalReductionColor, lineWidth: 2, animDuration: 0, animDelay: 0)
            basalReductionLine = ChartPointsLineLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, lineModels: [lineModel])
        } else {
            basalReductionArea = nil
            basalReductionLine = nil
        }

        // Manual bolus points
        let manualBolusLayer: BolusMarkerLayer?
        
        if points.manualBolus.count > 0 {
            manualBolusLayer = BolusMarkerLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, chartPoints: points.manualBolus, colors: points.manualBolusColors, shape: .arrows, itemSize: CGSize(width: manualBolusPointSize, height: manualBolusPointSize))
        } else {
            manualBolusLayer = nil
        }

        // Auto bolus points
        let autoBolusLayer: BolusMarkerLayer?
        
        if points.autoBolus.count > 0 {
            autoBolusLayer = BolusMarkerLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, chartPoints: points.autoBolus, colors: points.autoBolusColors, shape: .circle, itemSize: CGSize(width: autoBolusPointSize, height: autoBolusPointSize))
        } else {
            autoBolusLayer = nil
        }

        // Grid lines
        let gridLayer = ChartGuideLinesForValuesLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, settings: guideLinesLayerSettings, axisValuesX: Array(xAxisValues.dropFirst().dropLast()), axisValuesY: yAxisValues)

        // Long press: show the dose or rate nearest the finger, as the glucose chart does
        if gestureRecognizer != nil {
            doseChartCache = ChartPointsTouchHighlightLayerViewCache(
                xAxisLayer: xAxisLayer,
                yAxisLayer: yAxisLayer,
                axisLabelSettings: axisLabelSettings,
                chartPoints: points.highlight,
                tintColor: colors.insulinTint,
                backgroundColor: colors.background,
                highlightLabelOffsetY: highlightLabelOffsetY,
                gestureRecognizer: gestureRecognizer
            )
        }

        let layers: [ChartLayer?] = [
            gridLayer,
            nowLineLayer(xAxisLayer: xAxisLayer, yAxisLayer: yAxisLayer, color: colors.axisLabel),
            yAxisLayer,
            doseChartCache?.highlightLayer,
            basalReductionArea,
            basalReductionLine,
            manualBolusLayer,
            autoBolusLayer
        ]

        return Chart(frame: frame, innerFrame: innerFrame, settings: chartSettings, layers: layers.compactMap { $0 })
    }
    
    private func generateDosePoints(startDate: Date, insulinColor: UIColor) -> DosePointsCache {
        guard pointsCache == nil else {
            return pointsCache!
        }
        
        let dateFormatter = DateFormatter(timeStyle: .short)
        let doseFormatter = NumberFormatter.dose

        var autoBolusPoints = [ChartPoint]()
        var manualBolusPoints = [ChartPoint]()
        var autoBolusColors = [UIColor]()
        var manualBolusColors = [UIColor]()
        var basalReductionPoints = [ChartPoint]()
        var basalReductionFillPoints = [ChartPoint]()
        var highlightPoints = [ChartPoint]()

        // The scale fits the doses shown
        let shownBolusUnits = doseEntries
            .filter { $0.type == .bolus && $0.netBasalUnits > 0 && $0.startDate >= startDate }
            .map(\.netBasalUnits)
        let shownReductions = doseEntries
            .filter { $0.endDate > startDate }
            .compactMap(\.basalReduction)
        let scale = DoseChartScale(bolusUnits: shownBolusUnits, basalReductions: shownReductions, maximumScheduledBasalRate: maximumScheduledBasalRate)

        for entry in doseEntries {
            if let reduction = entry.basalReduction, entry.endDate > startDate {
                let startX = ChartAxisValueDate(date: max(startDate, entry.startDate), formatter: dateFormatter)
                let endX = ChartAxisValueDate(date: entry.endDate, formatter: dateFormatter)
                let zero = ChartAxisValue(scalar: 0)
                let position = scale.position(basalReduction: reduction)
                let value = ChartAxisValue(scalar: position)
                let bar = [
                    ChartPoint(x: startX, y: zero),
                    ChartPoint(x: startX, y: value),
                    ChartPoint(x: endX, y: value),
                    ChartPoint(x: endX, y: zero)
                ]
                basalReductionFillPoints += bar
                basalReductionPoints += bar

                // The rate net of the schedule, negative here: the one the bar's depth shows
                let rate = DoseHighlightAxisValue(position: position, value: -reduction, unitString: "U/h", formatter: doseFormatter)
                highlightPoints += [ChartPoint(x: startX, y: rate), ChartPoint(x: endX, y: rate)]
            } else if entry.type == .bolus && entry.netBasalUnits > 0 {
                let x = ChartAxisValueDate(date: entry.startDate, formatter: dateFormatter)
                let position = scale.position(bolusUnits: entry.netBasalUnits)
                let point = ChartPoint(x: x, y: ChartAxisValue(scalar: position))

                let phase = activityCurves[entry.insulinType]?.phase(at: activityDate.timeIntervalSince(entry.startDate))
                let color = phase?.color ?? insulinColor

                if entry.automatic == true {
                    autoBolusPoints.append(point)
                    autoBolusColors.append(color)
                } else {
                    manualBolusPoints.append(point)
                    manualBolusColors.append(color)
                }

                // The units delivered (or programmed, while delivery is unknown), and how strongly they act now
                let units = DoseHighlightAxisValue(position: position, value: entry.netBasalUnits, unitString: "U", formatter: doseFormatter, detail: phase?.localizedDescription)
                highlightPoints.append(ChartPoint(x: x, y: units))
            }
        }

        // The highlight finds the nearest point by binary search, so it needs them in date order
        highlightPoints.sort { $0.x.scalar < $1.x.scalar }

        let pointsCache = DosePointsCache(autoBolus: autoBolusPoints, manualBolus: manualBolusPoints, autoBolusColors: autoBolusColors, manualBolusColors: manualBolusColors, basalReduction: basalReductionPoints, basalReductionFill: basalReductionFillPoints, highlight: highlightPoints, scale: scale)
        self.pointsCache = pointsCache
        return pointsCache
    }
}

/// A y value for the long-press highlight: it sits where the dose is drawn (`position`, on the chart's own scale),
/// and its label reads the dose itself (`value` with its unit), followed by `detail`.
fileprivate final class DoseHighlightAxisValue: ChartAxisValueDouble {
    let value: Double
    let unitString: String?
    let detail: String?

    init(position: Double, value: Double, unitString: String?, formatter: NumberFormatter, detail: String? = nil) {
        self.value = value
        self.unitString = unitString
        self.detail = detail
        super.init(position, formatter: formatter)
    }

    /// The highlight takes the number from a copy and the unit from what the description adds to it,
    /// so a copy keeps the value and leaves out the unit, as ChartAxisValueDoubleLog does.
    override func copy(_ scalar: Double) -> DoseHighlightAxisValue {
        DoseHighlightAxisValue(position: scalar, value: value, unitString: nil, formatter: formatter)
    }

    override var description: String {
        let number = formatter.string(from: NSNumber(value: value)) ?? ""
        guard let unitString else {
            return number
        }
        return number + " " + unitString
    }
}

extension ChartPoint {
    /// Text the long-press highlight shows after the value and its unit.
    var highlightDetail: String? {
        (y as? DoseHighlightAxisValue)?.detail
    }
}

extension DoseEntry {
    /// How far a temp basal or suspension ran below the scheduled basal rate, in U/hour (positive, at most
    /// the scheduled rate); nil for any other dose, and for one at or above the schedule.
    var basalReduction: Double? {
        guard type == .tempBasal || type == .suspend,
              endDate > startDate,
              let scheduled = scheduledBasalRate?.doubleValue(for: DoseEntry.unitsPerHour),
              scheduled > 0
        else {
            return nil
        }
        let reduction = -netBasalUnitsPerHour
        guard reduction > .ulpOfOne else {
            return nil
        }
        return min(reduction, scheduled)
    }
}
