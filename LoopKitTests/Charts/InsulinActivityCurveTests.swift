//
//  InsulinActivityCurveTests.swift
//  LoopKitTests
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import XCTest
import LoopKit
import SwiftCharts
@testable import LoopKitUI

/// The insulin delivery chart colors each bolus by how strongly it acts now.
class InsulinActivityCurveTests: XCTestCase {

    /// 10 minutes delay, strongest 75 minutes after that, over 370 minutes after the bolus.
    private let adult = InsulinActivityCurve(model: ExponentialInsulinModelPreset.rapidActingAdult)

    private func share(_ phase: InsulinActivityPhase) -> Double? {
        switch phase {
        case .rising(let share), .falling(let share):
            return share
        case .finished:
            return nil
        }
    }

    private func isRising(_ phase: InsulinActivityPhase) -> Bool {
        if case .rising = phase { return true }
        return false
    }

    private func isFalling(_ phase: InsulinActivityPhase) -> Bool {
        if case .falling = phase { return true }
        return false
    }

    // MARK: Phase

    func testABolusJustDeliveredDoesNotActYet() {
        XCTAssertEqual(adult.phase(at: 0), .rising(0))
        XCTAssertEqual(adult.phase(at: .minutes(5)), .rising(0))
        // The clock can be slightly behind the pump's
        XCTAssertEqual(adult.phase(at: .minutes(-1)), .rising(0))
    }

    func testTheEffectRisesToItsPeakAndFallsAfterIt() throws {
        XCTAssertTrue(isRising(adult.phase(at: .minutes(80))))
        XCTAssertTrue(isFalling(adult.phase(at: .minutes(90))))
        XCTAssertEqual(try XCTUnwrap(share(adult.phase(at: .minutes(85)))), 1, accuracy: 0.001)

        let rising = try stride(from: 15.0, through: 80, by: 5).map { try XCTUnwrap(share(adult.phase(at: .minutes($0)))) }
        XCTAssertEqual(rising, rising.sorted())
        let falling = try stride(from: 90.0, through: 365, by: 5).map { try XCTUnwrap(share(adult.phase(at: .minutes($0)))) }
        XCTAssertEqual(falling, falling.sorted(by: >))
    }

    func testTheEffectIsOverAtTheEndOfTheModel() {
        XCTAssertTrue(isFalling(adult.phase(at: .minutes(369))))
        XCTAssertEqual(adult.phase(at: .minutes(370)), .finished)
        XCTAssertEqual(adult.phase(at: .hours(24)), .finished)
    }

    func testAFasterInsulinPeaksEarlier() {
        let fiasp = InsulinActivityCurve(model: ExponentialInsulinModelPreset.fiasp)

        XCTAssertTrue(isRising(adult.phase(at: .minutes(70))))
        XCTAssertTrue(isFalling(fiasp.phase(at: .minutes(70))))
    }

    // MARK: Color

    private func assertColor(_ phase: InsulinActivityPhase, _ hex: Int, line: UInt = #line) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        phase.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        XCTAssertEqual(Double(red), Double((hex >> 16) & 0xFF) / 255, accuracy: 0.003, line: line)
        XCTAssertEqual(Double(green), Double((hex >> 8) & 0xFF) / 255, accuracy: 0.003, line: line)
        XCTAssertEqual(Double(blue), Double(hex & 0xFF) / 255, accuracy: 0.003, line: line)
        XCTAssertEqual(alpha, 1, line: line)
    }

    func testColorsRunFromGreenThroughRedToPaleViolet() {
        assertColor(.rising(0), 0x7BC96F)
        assertColor(.rising(1.0 / 3), 0xE8D41C)
        assertColor(.rising(1), 0xF0281E)
        assertColor(.falling(1), 0xF0281E)
        assertColor(.falling(1.0 / 3), 0xA98AD0)
        assertColor(.falling(0), 0xD9CCE6)
    }

    func testAFinishedBolusIsGray() {
        XCTAssertEqual(InsulinActivityPhase.finished.color, .systemGray2)
    }

    // MARK: Chart

    /// Draws both markers, with and without a curve for the insulin.
    func testTheDoseChartDrawsBolusesWithAndWithoutACurve() throws {
        let now = Date()
        let bolus = { (hoursAgo: Double, automatic: Bool) in
            DoseEntry(type: .bolus, startDate: now.addingTimeInterval(-.hours(hoursAgo)), value: 1, unit: .units, insulinType: .novolog, automatic: automatic)
        }
        for curves: [InsulinType?: InsulinActivityCurve] in [[:], [.novolog: adult]] {
            let doseChart = DoseChart()
            doseChart.doseEntries = [bolus(2, false), bolus(1, true)]
            doseChart.activityCurves = curves
            doseChart.activityDate = now
            let colors = ChartColorPalette(axisLine: .clear, axisLabel: .gray, grid: .gray, presetTint: .gray, glucoseTint: .gray, insulinTint: .orange, carbTint: .gray)
            let manager = ChartsManager(colors: colors, settings: ChartSettings(), charts: [doseChart], traitCollection: UITraitCollection())
            manager.startDate = now.addingTimeInterval(-.hours(3))
            manager.prerender()

            let chart = try XCTUnwrap(manager.chart(atIndex: 0, frame: CGRect(x: 0, y: 0, width: 402, height: 150)))
            let image = UIGraphicsImageRenderer(bounds: chart.view.bounds).image { chart.view.layer.render(in: $0.cgContext) }
            XCTAssertEqual(image.size, chart.view.bounds.size)
        }
    }
}
