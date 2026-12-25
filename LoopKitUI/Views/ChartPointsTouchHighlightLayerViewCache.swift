//
//  StatusChartHighlightLayer.swift
//  Naterade
//
//  Created by Nathan Racklyeft on 2/28/16.
//  Copyright © 2016 Nathan Racklyeft. All rights reserved.
//

import Foundation
import SwiftCharts
import UIKit

final class ChartPointsTouchHighlightLayerViewCache {
    static let defaultPointSize: CGFloat = 16

    private lazy var containerView = UIView(frame: .zero)

    private lazy var point = ChartPointEllipseView(center: .zero, diameter: ChartPointsTouchHighlightLayerViewCache.defaultPointSize)

    /// Shows the touched value with its unit and, to its right, its time.
    private lazy var label = UILabel()

    private let valueFont = UIFont.systemFont(ofSize: 20, weight: .semibold)

    private let unitFont = UIFont.systemFont(ofSize: 15, weight: .regular)

    private let timeFont = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .regular)

    private let axisLabelSettings: ChartLabelSettings

    private(set) var highlightLayer: ChartPointsTouchHighlightLayer<ChartPoint, UIView>!

    /// The highlight takes a point's `overrideColor`, else `pointColor` of the point, else `tintColor`.
    /// `backgroundColor` is kept for the charts' calls; the time now sits next to the value, so no x-axis overlay is drawn.
    init(xAxisLayer: ChartAxisLayer, yAxisLayer: ChartAxisLayer, axisLabelSettings: ChartLabelSettings, chartPoints: [ChartPoint], tintColor: UIColor, pointColor: ((ChartPoint) -> UIColor)? = nil, backgroundColor: UIColor, allowOverridingTintColor: Bool = false, allowOverridingHighlightPointSize: Bool = false, highlightPointOffsetY: CGFloat = 0, highlightLabelOffsetY: CGFloat = 0, gestureRecognizer: UIGestureRecognizer? = nil, onCompleteHighlight: (() -> Void)? = nil) {

        self.axisLabelSettings = axisLabelSettings

        highlightLayer = ChartPointsTouchHighlightLayer(
            xAxis: xAxisLayer.axis,
            yAxis: yAxisLayer.axis,
            chartPoints: chartPoints,
            gestureRecognizer: gestureRecognizer,
            onCompleteHighlight: onCompleteHighlight,
            modelFilter: { (screenLoc, chartPointModels) -> ChartPointLayerModel<ChartPoint>? in
                if let index = chartPointModels.map({ $0.screenLoc.x }).findClosestElementIndex(matching: screenLoc.x) {
                    return chartPointModels[index]
                } else {
                    return nil
                }
            },
            viewGenerator: { [weak self] (chartPointModel, layer, chart) -> UIView? in
                guard let strongSelf = self else {
                    return nil
                }

                let containerView = strongSelf.containerView
                containerView.frame = chart.contentView.bounds
                containerView.alpha = 1  // This is animated to 0 when touch last ended

                let chartPoint = chartPointModel.chartPoint
                let highlightColor = chartPoint.overrideColor ?? pointColor?(chartPoint) ?? tintColor
                let pointSize = (allowOverridingHighlightPointSize ? chartPoint.overrideHighlightPointSize : nil) ?? ChartPointsTouchHighlightLayerViewCache.defaultPointSize

                let point = strongSelf.point
                if point.frame.width != pointSize {
                    point.frame.size = CGSize(width: pointSize, height: pointSize)
                }
                point.center = CGPoint(x: chartPointModel.screenLoc.x, y: chartPointModel.screenLoc.y + highlightPointOffsetY)
                if point.superview == nil || point.fillColor != highlightColor {
                    // The colour follows the touched point, e.g. its glucose range or a carb entry's override
                    point.fillColor = highlightColor
                    point.setNeedsDisplay()
                }
                if point.superview == nil {
                    point.alpha = 0.5
                    containerView.addSubview(point)
                }

                // Value and time share one line above the chart: the value large with its unit in the highlight
                // colour, the time to its right in the axis label colour.
                let text = NSMutableAttributedString()
                let yValue = chartPoint.y
                let valueString = String(describing: yValue.copy)
                if !valueString.isEmpty {
                    let unitString = String(describing: yValue).replacingOccurrences(of: valueString, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    text.append(NSAttributedString(string: valueString, attributes: [.font: strongSelf.valueFont, .foregroundColor: highlightColor]))
                    if !unitString.isEmpty {
                        text.append(NSAttributedString(string: "\u{00a0}", attributes: [.font: strongSelf.unitFont]))
                        text.append(NSAttributedString(string: unitString, attributes: [.font: strongSelf.unitFont, .foregroundColor: highlightColor]))
                    }
                    if let detail = chartPoint.highlightDetail {
                        text.append(NSAttributedString(string: ", " + detail, attributes: [.font: strongSelf.unitFont, .foregroundColor: highlightColor]))
                    }
                }
                if let timeText = chartPoint.x.labels.first?.text {
                    if text.length > 0 {
                        text.append(NSAttributedString(string: "  ", attributes: [.font: strongSelf.timeFont]))
                    }
                    text.append(NSAttributedString(string: timeText, attributes: [.font: strongSelf.timeFont, .foregroundColor: strongSelf.axisLabelSettings.fontColor]))
                }

                let label = strongSelf.label
                label.attributedText = text
                label.isHidden = text.length == 0
                label.sizeToFit()
                label.center.y = containerView.frame.minY - 21 - highlightLabelOffsetY
                label.center.x = chartPointModel.screenLoc.x
                let visibleX = strongSelf.visibleXRange(of: chart)
                label.frame.origin.x = min(max(label.frame.origin.x, visibleX.lowerBound), visibleX.upperBound - label.frame.size.width)
                label.frame.origin.makeIntegralInPlaceWithDisplayScale(chart.view.traitCollection.displayScale)

                if label.superview == nil {
                    containerView.addSubview(label)
                }

                return containerView
            }
        )
    }

    /// The horizontal stretch of the chart's content view that is on screen: the content view's own width, narrowed
    /// to the first ancestor that clips (the scroll view of a chart wider than the screen), so the label stays in view.
    private func visibleXRange(of chart: Chart) -> ClosedRange<CGFloat> {
        let contentBounds = chart.contentView.bounds
        var ancestor = chart.contentView.superview
        while let view = ancestor {
            if view.clipsToBounds {
                let clip = view.convert(view.bounds, to: chart.contentView)
                let minX = max(contentBounds.minX, clip.minX)
                let maxX = min(contentBounds.maxX, clip.maxX)
                return minX < maxX ? minX...maxX : contentBounds.minX...contentBounds.maxX
            }
            ancestor = view.superview
        }
        return contentBounds.minX...contentBounds.maxX
    }
}
