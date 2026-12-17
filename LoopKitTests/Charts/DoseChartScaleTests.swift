//
//  DoseChartScaleTests.swift
//  LoopKitTests
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import XCTest
import LoopKit
@testable import LoopKitUI

/// The insulin delivery chart draws boluses in U above its zero line and reduced basal in U/hour below it.
class DoseChartScaleTests: XCTestCase {

    private let start = ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z")!

    private func tempBasal(rate: Double, scheduled: Double?) -> DoseEntry {
        DoseEntry(
            type: .tempBasal,
            startDate: start,
            endDate: start.addingTimeInterval(.minutes(30)),
            value: rate,
            unit: .unitsPerHour,
            scheduledBasalRate: scheduled.map { LoopQuantity(unit: .internationalUnitsPerHour, doubleValue: $0) }
        )
    }

    // MARK: Reduced basal

    func testReducedBasalDepthFollowsTheRateNotTheShareOfTheSchedule() {
        // Both deliver nothing, from different scheduled rates: they reach different depths.
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [], maximumScheduledBasalRate: 1.0)

        XCTAssertEqual(scale.position(basalReduction: 0.2), -0.2, accuracy: 1e-9)
        XCTAssertEqual(scale.position(basalReduction: 0.7), -0.7, accuracy: 1e-9)
        XCTAssertEqual(scale.position(basalReduction: 1.0), DoseChartScale.bottom, accuracy: 1e-9)
    }

    func testBottomIsTheHighestScheduledBasalRate() {
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [0.2, 0.7], maximumScheduledBasalRate: 1.4)

        XCTAssertEqual(scale.bottomBasalReduction, 1.4)
        XCTAssertEqual(scale.position(basalReduction: 0.7), -0.5, accuracy: 1e-9)
    }

    func testBottomStretchesToAReductionDeeperThanTheSchedulesHighestRate() {
        // A preset raised the scheduled rate to 1.3 U/hour, above the schedule's highest 1 U/hour.
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [1.3, 0.5], maximumScheduledBasalRate: 1.0)

        XCTAssertEqual(scale.bottomBasalReduction, 1.3)
        XCTAssertEqual(scale.position(basalReduction: 1.3), DoseChartScale.bottom, accuracy: 1e-9)
    }

    func testBottomIsRoundedUpToATenthOfAUnitPerHour() {
        // -0.85 would not fit the axis column, -0.9 does
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [0.85], maximumScheduledBasalRate: 0.85)

        XCTAssertEqual(scale.bottomBasalReduction, 0.9, accuracy: 1e-9)
        XCTAssertEqual(scale.position(basalReduction: 0.85), -0.85 / 0.9, accuracy: 1e-9)
        XCTAssertEqual(scale.position(basalReduction: 0.9), DoseChartScale.bottom, accuracy: 1e-9)
    }

    func testBottomOfAWholeTenthIsThatTenth() {
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [], maximumScheduledBasalRate: 1.4000000001)

        XCTAssertEqual(scale.bottomBasalReduction, 1.4, accuracy: 1e-9)
    }

    func testBottomIsAtLeastATenthOfAUnitPerHour() {
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [1e-7], maximumScheduledBasalRate: nil)

        XCTAssertEqual(scale.bottomBasalReduction, 0.1, accuracy: 1e-9)
        XCTAssertEqual(scale.position(basalReduction: 1e-7), -1e-6, accuracy: 1e-9)
    }

    func testBottomWithoutScheduleOrReductionsIsOneUnitPerHour() {
        let scale = DoseChartScale(bolusUnits: [], basalReductions: [], maximumScheduledBasalRate: nil)

        XCTAssertEqual(scale.bottomBasalReduction, 1)
    }

    func testBasalReductionIsTheRateBelowTheSchedule() throws {
        XCTAssertEqual(try XCTUnwrap(tempBasal(rate: 0.5, scheduled: 0.7).basalReduction), 0.2, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(tempBasal(rate: 0, scheduled: 0.7).basalReduction), 0.7, accuracy: 1e-9)
    }

    func testBasalAtOrAboveTheScheduleOrWithoutOneIsNotAReduction() {
        XCTAssertNil(tempBasal(rate: 0.7, scheduled: 0.7).basalReduction)
        XCTAssertNil(tempBasal(rate: 1.5, scheduled: 0.7).basalReduction)
        XCTAssertNil(tempBasal(rate: 0, scheduled: nil).basalReduction)
    }

    // MARK: Boluses

    func testTopIsTheLargestBolusRoundedUpToAWholeUnit() {
        let scale = DoseChartScale(bolusUnits: [0.1, 4.3, 2], basalReductions: [], maximumScheduledBasalRate: 1.0)

        XCTAssertEqual(scale.topBolusUnits, 5)
        XCTAssertEqual(scale.position(bolusUnits: 5), DoseChartScale.top, accuracy: 1e-9)
        XCTAssertEqual(scale.position(bolusUnits: 2.5), 1, accuracy: 1e-9)
    }

    func testTopOfAWholeUnitBolusIsThatBolus() {
        let scale = DoseChartScale(bolusUnits: [3.0000000001], basalReductions: [], maximumScheduledBasalRate: nil)

        XCTAssertEqual(scale.topBolusUnits, 3)
    }

    func testTopIsAtLeastOneUnit() {
        XCTAssertEqual(DoseChartScale(bolusUnits: [0.05, 0.3], basalReductions: [], maximumScheduledBasalRate: nil).topBolusUnits, 1)
        XCTAssertEqual(DoseChartScale(bolusUnits: [], basalReductions: [], maximumScheduledBasalRate: nil).topBolusUnits, 1)
    }
}
