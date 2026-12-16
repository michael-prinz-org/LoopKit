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
    /// The outline of the reduced basal bars, along the zero line between them.
    let basalReduction: [ChartPoint]
    /// The reduced basal bars to fill, each one closed at the zero line.
    let basalReductionFill: [ChartPoint]
    /// The points a long press snaps to, sorted by date: each bolus, and both ends of each reduced basal bar,
    /// at the place they are drawn and labelled with the dose (U) or the net basal rate (U/hour).
    let highlight: [ChartPoint]
}

public class DoseChart: ChartProviding {
    public init() {
        doseEntries = []
    }

    public var doseEntries: [DoseEntry] {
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
        
        let points = generateDosePoints(startDate: startDate)
        
        // Below 0: basal reduced from the schedule, down to -1 when none is delivered.
        let yAxisValues: [ChartAxisValue] = [
            ChartAxisValue(scalar: -1),
            ChartAxisValue(scalar: 0),
            ChartAxisValue(scalar: 1),
            ChartAxisValue(scalar: 2)
        ]
        
        let yAxisModel = ChartAxisModel(axisValues: yAxisValues, lineColor: colors.axisLine, labelSpaceReservationMode: .fixed(labelsWidthY))

        let coordsSpace = ChartCoordsSpaceLeftBottomSingleAxis(chartSettings: chartSettings, chartFrame: frame, xModel: xAxisModel, yModel: yAxisModel)

        let (xAxisLayer, yAxisLayer, innerFrame) = (coordsSpace.xAxisLayer, coordsSpace.yAxisLayer, coordsSpace.chartInnerFrame)
        
        // Reduced basal bars, hanging from the zero line: as wide as the reduction lasted,
        // as deep as the share of the scheduled rate not delivered.
        let basalReductionArea: ChartLayer?
        let basalReductionLine: ChartLayer?

        if points.basalReduction.count > 0 {
            basalReductionArea = ChartPointsFillsLayer(
                xAxis: xAxisLayer.axis,
                yAxis: yAxisLayer.axis,
                fills: [ChartPointsFill(
                    chartPoints: points.basalReductionFill,
                    fillColor: colors.insulinTint.withAlphaComponent(0.5),
                    createContainerPoints: false
                )]
            )
            let lineModel = ChartLineModel(chartPoints: points.basalReduction, lineColor: colors.insulinTint, lineWidth: 2, animDuration: 0, animDelay: 0)
            basalReductionLine = ChartPointsLineLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, lineModels: [lineModel])
        } else {
            basalReductionArea = nil
            basalReductionLine = nil
        }

        // Manual bolus points
        let manualBolusPointSize: Double = 18
        let manualBolusLayer: ManualBolusDoseChartLayer<ChartPoint>?
        
        if points.manualBolus.count > 0 {
            manualBolusLayer = ManualBolusDoseChartLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, chartPoints: points.manualBolus, displayDelay: 0, itemSize: CGSize(width: manualBolusPointSize, height: manualBolusPointSize))
        } else {
            manualBolusLayer = nil
        }

        // Auto bolus points
        let autoBolusPointSize: Double = 12
        let autoBolusLayer: ChartPointsScatterCirclesLayer<ChartPoint>?
        
        if points.autoBolus.count > 0 {
            autoBolusLayer = ChartPointsScatterBorderedCirclesLayer(xAxis: xAxisLayer.axis, yAxis: yAxisLayer.axis, chartPoints: points.autoBolus, displayDelay: 0, itemSize: CGSize(width: autoBolusPointSize, height: autoBolusPointSize), itemFillColor: colors.insulinTint)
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
            nowLineLayer(xAxisLayer: xAxisLayer, yAxisLayer: yAxisLayer, color: colors.insulinTint),
            doseChartCache?.highlightLayer,
            basalReductionArea,
            basalReductionLine,
            manualBolusLayer,
            autoBolusLayer
        ]

        return Chart(frame: frame, innerFrame: innerFrame, settings: chartSettings, layers: layers.compactMap { $0 })
    }
    
    private func generateDosePoints(startDate: Date) -> DosePointsCache {
        guard pointsCache == nil else {
            return pointsCache!
        }
        
        let dateFormatter = DateFormatter(timeStyle: .short)
        let doseFormatter = NumberFormatter.dose

        var autoBolusPoints = [ChartPoint]()
        var manualBolusPoints = [ChartPoint]()
        var basalReductionPoints = [ChartPoint]()
        var basalReductionFillPoints = [ChartPoint]()
        var highlightPoints = [ChartPoint]()

        for entry in doseEntries {
            if let reduction = entry.basalReductionFraction, entry.endDate > startDate {
                let startX = ChartAxisValueDate(date: max(startDate, entry.startDate), formatter: dateFormatter)
                let endX = ChartAxisValueDate(date: entry.endDate, formatter: dateFormatter)
                let zero = ChartAxisValue(scalar: 0)
                let value = ChartAxisValue(scalar: -reduction)
                let bar = [
                    ChartPoint(x: startX, y: zero),
                    ChartPoint(x: startX, y: value),
                    ChartPoint(x: endX, y: value),
                    ChartPoint(x: endX, y: zero)
                ]
                basalReductionFillPoints += bar
                basalReductionPoints += bar

                // As the legacy chart did: the rate net of the schedule, negative here
                let rate = DoseHighlightAxisValue(position: -reduction, value: entry.netBasalUnits / entry.endDate.timeIntervalSince(entry.startDate).hours, unitString: "U/hour", formatter: doseFormatter)
                highlightPoints += [ChartPoint(x: startX, y: rate), ChartPoint(x: endX, y: rate)]
            } else if entry.type == .bolus && entry.netBasalUnits > 0 {
                let x = ChartAxisValueDate(date: entry.startDate, formatter: dateFormatter)
                let position = entry.automatic == true ? 0.5 : 1.5
                let point = ChartPoint(x: x, y: ChartAxisValue(scalar: position))

                if entry.automatic == true {
                    autoBolusPoints.append(point)
                } else {
                    manualBolusPoints.append(point)
                }

                // The units delivered (or programmed, while delivery is unknown)
                let units = DoseHighlightAxisValue(position: position, value: entry.netBasalUnits, unitString: "U", formatter: doseFormatter)
                highlightPoints.append(ChartPoint(x: x, y: units))
            }
        }

        // The highlight finds the nearest point by binary search, so it needs them in date order
        highlightPoints.sort { $0.x.scalar < $1.x.scalar }

        let pointsCache = DosePointsCache(autoBolus: autoBolusPoints, manualBolus: manualBolusPoints, basalReduction: basalReductionPoints, basalReductionFill: basalReductionFillPoints, highlight: highlightPoints)
        self.pointsCache = pointsCache
        return pointsCache
    }
}

/// A y value for the long-press highlight: it sits where the dose is drawn (`position`, on the chart's own scale),
/// and its label reads the dose itself (`value` with its unit).
fileprivate final class DoseHighlightAxisValue: ChartAxisValueDouble {
    let value: Double
    let unitString: String?

    init(position: Double, value: Double, unitString: String?, formatter: NumberFormatter) {
        self.value = value
        self.unitString = unitString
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

private extension DoseEntry {
    /// The share of the scheduled basal rate not delivered, from just above 0 up to 1 (none delivered),
    /// for a temp basal or suspension below the schedule; nil for any other dose.
    var basalReductionFraction: Double? {
        guard type == .tempBasal || type == .suspend,
              endDate > startDate,
              let scheduled = scheduledBasalRate?.doubleValue(for: DoseEntry.unitsPerHour),
              scheduled > 0
        else {
            return nil
        }
        let reduction = -netBasalUnitsPerHour / scheduled
        guard reduction > .ulpOfOne else {
            return nil
        }
        return min(reduction, 1)
    }
}
