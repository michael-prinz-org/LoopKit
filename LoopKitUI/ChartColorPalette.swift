//
//  ChartColorPalette.swift
//  LoopKitUI
//
//  Created by Bharat Mediratta on 3/29/17.
//  Copyright © 2017 LoopKit Authors. All rights reserved.
//

import UIKit

/// A palette of colors for displaying charts
public struct ChartColorPalette {
    public let axisLine: UIColor
    public let axisLabel: UIColor
    public let grid: UIColor
    public let presetTint: UIColor
    public let glucoseTint: UIColor
    public let insulinTint: UIColor
    public let carbTint: UIColor
    /// Insulin that was delivered but never arrived. Must differ from `insulinTint`: both are drawn as
    /// points in the dose chart that differ only in size, so the same color makes the two hard to tell apart.
    /// Defaults to system red, as Loop's own palette uses; the default `insulinTint` is orange.
    public let lostInsulinTint: UIColor
    /// The chart's surface color, used to cover axis labels while scrubbing.
    public let background: UIColor

    public init(axisLine: UIColor, axisLabel: UIColor, grid: UIColor, presetTint: UIColor, glucoseTint: UIColor, insulinTint: UIColor, carbTint: UIColor, lostInsulinTint: UIColor = .systemRed, background: UIColor = .systemBackground) {
        self.axisLine = axisLine
        self.axisLabel = axisLabel
        self.grid = grid
        self.presetTint = presetTint
        self.glucoseTint = glucoseTint
        self.insulinTint = insulinTint
        self.carbTint = carbTint
        self.lostInsulinTint = lostInsulinTint
        self.background = background
    }
}
