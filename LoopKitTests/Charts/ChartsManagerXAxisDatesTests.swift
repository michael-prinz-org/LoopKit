//
//  ChartsManagerXAxisDatesTests.swift
//  LoopKitTests
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import XCTest
@testable import LoopKitUI

/// The time axis of a chart that shows many hours: its first and last date, and the clock hours between them that get a label and a grid line.
class ChartsManagerXAxisDatesTests: XCTestCase {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return calendar
    }()

    private func date(_ string: String) -> Date {
        ISO8601DateFormatter().date(from: string)!
    }

    func testOneHourStepMarksEveryHour() {
        let dates = ChartsManager.xAxisDates(from: date("2026-12-09T10:00:00+01:00"), to: date("2026-12-09T13:00:00+01:00"), everyHours: 1, calendar: calendar)

        XCTAssertEqual(dates, [
            date("2026-12-09T10:00:00+01:00"),
            date("2026-12-09T11:00:00+01:00"),
            date("2026-12-09T12:00:00+01:00"),
            date("2026-12-09T13:00:00+01:00"),
        ])
    }

    func testThreeHourStepKeepsStartAndEndAndMarksClockHoursDivisibleByThree() {
        let dates = ChartsManager.xAxisDates(from: date("2026-12-09T05:00:00+01:00"), to: date("2026-12-09T17:00:00+01:00"), everyHours: 3, calendar: calendar)

        XCTAssertEqual(dates, [
            date("2026-12-09T05:00:00+01:00"),
            date("2026-12-09T06:00:00+01:00"),
            date("2026-12-09T09:00:00+01:00"),
            date("2026-12-09T12:00:00+01:00"),
            date("2026-12-09T15:00:00+01:00"),
            date("2026-12-09T17:00:00+01:00"),
        ])
    }

    func testSixHourStepFollowsTheLocalClockNotUTC() {
        let dates = ChartsManager.xAxisDates(from: date("2026-12-08T19:00:00+01:00"), to: date("2026-12-10T02:00:00+01:00"), everyHours: 6, calendar: calendar)

        XCTAssertEqual(dates, [
            date("2026-12-08T19:00:00+01:00"),
            date("2026-12-09T00:00:00+01:00"),
            date("2026-12-09T06:00:00+01:00"),
            date("2026-12-09T12:00:00+01:00"),
            date("2026-12-09T18:00:00+01:00"),
            date("2026-12-10T00:00:00+01:00"),
            date("2026-12-10T02:00:00+01:00"),
        ])
    }

    func testStepSkipsTheHourMissingWhenClocksGoForward() {
        // 2026-03-29 in Vienna: 02:00 becomes 03:00.
        let dates = ChartsManager.xAxisDates(from: date("2026-03-29T00:00:00+01:00"), to: date("2026-03-29T08:00:00+02:00"), everyHours: 2, calendar: calendar)

        XCTAssertEqual(dates, [
            date("2026-03-29T00:00:00+01:00"),
            date("2026-03-29T04:00:00+02:00"),
            date("2026-03-29T06:00:00+02:00"),
            date("2026-03-29T08:00:00+02:00"),
        ])
    }

    func testStepMarksTheRepeatedHourOnceWhenClocksGoBack() {
        // 2026-10-25 in Vienna: 03:00 becomes 02:00, so 02:00 happens twice.
        let dates = ChartsManager.xAxisDates(from: date("2026-10-25T00:00:00+02:00"), to: date("2026-10-25T06:00:00+01:00"), everyHours: 2, calendar: calendar)

        XCTAssertEqual(dates, [
            date("2026-10-25T00:00:00+02:00"),
            date("2026-10-25T02:00:00+02:00"),
            date("2026-10-25T04:00:00+01:00"),
            date("2026-10-25T06:00:00+01:00"),
        ])
    }
}
