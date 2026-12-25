//
//  BolusMarkerLayer.swift
//  LoopKitUI
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import SwiftCharts
import UIKit

/// Draws the boluses of the insulin delivery chart, each in its own color. A gap in the background color separates
/// overlapping markers, and a thin outline keeps pale colors visible on the background.
final class BolusMarkerLayer: ChartPointsScatterLayer<ChartPoint> {
    enum Shape {
        /// An automatic bolus.
        case circle
        /// A manual bolus: the two stacked arrows of "dose-chart-bolus-icon".
        case arrows
    }

    private let shape: Shape
    /// The color of each chart point, in the same order.
    private let colors: [UIColor]

    init(xAxis: ChartAxis, yAxis: ChartAxis, chartPoints: [ChartPoint], colors: [UIColor], shape: Shape, itemSize: CGSize) {
        self.shape = shape
        self.colors = colors
        super.init(xAxis: xAxis, yAxis: yAxis, chartPoints: chartPoints, displayDelay: 0, itemSize: itemSize, itemFillColor: .clear, optimized: false, tapSettings: nil)
    }

    required init(xAxis: ChartAxis, yAxis: ChartAxis, chartPoints: [ChartPoint], displayDelay: Float, itemSize: CGSize, itemFillColor: UIColor, optimized: Bool, tapSettings: ChartPointsTapSettings<ChartPoint>?) {
        self.shape = .circle
        self.colors = Array(repeating: itemFillColor, count: chartPoints.count)
        super.init(xAxis: xAxis, yAxis: yAxis, chartPoints: chartPoints, displayDelay: displayDelay, itemSize: itemSize, itemFillColor: itemFillColor, optimized: optimized, tapSettings: tapSettings)
    }

    override func drawChartPointModel(_ context: CGContext, chartPointModel: ChartPointLayerModel<ChartPoint>, view: UIView) {
        let center = modelLocToScreenLoc(x: chartPointModel.chartPoint.x.scalar, y: chartPointModel.chartPoint.y.scalar)
        let color = colors.indices.contains(chartPointModel.index) ? colors[chartPointModel.index] : itemFillColor

        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        switch shape {
        case .circle:
            let bounds = CGRect(x: -itemSize.width / 2, y: -itemSize.height / 2, width: itemSize.width, height: itemSize.height)
            draw(CGPath(ellipseIn: bounds.insetBy(dx: 0.5, dy: 0.5), transform: nil), color: color, scale: 1, in: context)
        case .arrows:
            let scale = itemSize.height / Self.arrowsSize.height
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -Self.arrowsSize.width / 2, y: -Self.arrowsSize.height / 2)
            // The upper arrow lies on top of the lower one
            draw(Self.lowerArrow, color: color, scale: scale, in: context)
            draw(Self.upperArrow, color: color, scale: scale, in: context)
        }
        context.restoreGState()
    }

    /// - Parameter scale: The points per unit of the path, so gap and outline are equally wide on both shapes.
    private func draw(_ path: CGPath, color: UIColor, scale: CGFloat, in context: CGContext) {
        context.setLineJoin(.round)

        context.addPath(path)
        context.setStrokeColor(UIColor.systemBackground.cgColor)
        context.setLineWidth(3 / scale)
        context.strokePath()

        context.addPath(path)
        context.setFillColor(color.cgColor)
        context.fillPath()

        context.addPath(path)
        context.setStrokeColor(UIColor.label.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(0.8 / scale)
        context.strokePath()
    }

    // MARK: Arrows, in the coordinates of "dose-chart-bolus-icon"

    private static let arrowsSize = CGSize(width: 21, height: 29)

    private static let upperArrow: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 3.4, y: 1))
        path.addLine(to: CGPoint(x: 17.6, y: 1))
        path.addQuadCurve(to: CGPoint(x: 19.6, y: 4.7), control: CGPoint(x: 21, y: 1.6))
        path.addLine(to: CGPoint(x: 12.5, y: 15.9))
        path.addQuadCurve(to: CGPoint(x: 8.5, y: 15.9), control: CGPoint(x: 10.5, y: 18.1))
        path.addLine(to: CGPoint(x: 1.4, y: 4.7))
        path.addQuadCurve(to: CGPoint(x: 3.4, y: 1), control: CGPoint(x: 0, y: 1.6))
        path.closeSubpath()
        return path
    }()

    private static let lowerArrow: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 4.9, y: 12))
        path.addLine(to: CGPoint(x: 10.2, y: 20.3))
        path.addLine(to: CGPoint(x: 16.1, y: 12))
        path.addLine(to: CGPoint(x: 17.6, y: 12))
        path.addQuadCurve(to: CGPoint(x: 19.6, y: 15.7), control: CGPoint(x: 21, y: 12.6))
        path.addLine(to: CGPoint(x: 12.5, y: 26.9))
        path.addQuadCurve(to: CGPoint(x: 8.5, y: 26.9), control: CGPoint(x: 10.5, y: 29.1))
        path.addLine(to: CGPoint(x: 1.4, y: 15.7))
        path.addQuadCurve(to: CGPoint(x: 3.4, y: 12), control: CGPoint(x: 0, y: 12.6))
        path.closeSubpath()
        return path
    }()
}
