//
//  InsulinActivityCurve.swift
//  LoopKitUI
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import Foundation
import LoopKit
import UIKit

/// How strongly a bolus acts at one moment, as a share of its own strongest effect (0 to 1).
enum InsulinActivityPhase: Equatable {
    case rising(Double)
    case falling(Double)
    /// The effect is over.
    case finished
}

/// How strongly insulin acts over the time since its delivery: the slope of an insulin model's remaining effect.
/// For display only.
public struct InsulinActivityCurve {
    private let effectDuration: TimeInterval
    /// The activity at each full minute after delivery, as a share of the strongest one.
    private let shares: [Double]
    private let peakMinute: Int

    public init(model: InsulinModel) {
        effectDuration = model.effectDuration
        let lastMinute = max(0, Int((model.effectDuration / 60).rounded(.up)))
        // What takes effect within the minute around each full minute
        let activity = (0...lastMinute).map { minute -> Double in
            let time = TimeInterval(minute) * 60
            return max(0, model.percentEffectRemaining(at: time - 30) - model.percentEffectRemaining(at: time + 30))
        }
        let peak = activity.max() ?? 0
        shares = peak > 0 ? activity.map { $0 / peak } : []
        peakMinute = activity.firstIndex(of: peak) ?? 0
    }

    /// - Parameter elapsed: The time since the start of the bolus.
    func phase(at elapsed: TimeInterval) -> InsulinActivityPhase {
        guard elapsed < effectDuration, let last = shares.indices.last else {
            return .finished
        }
        let minutes = min(max(0, elapsed / 60), Double(last))
        let minute = Int(minutes)
        let next = min(minute + 1, last)
        let share = shares[minute] + (shares[next] - shares[minute]) * (minutes - Double(minute))
        return minutes < Double(peakMinute) ? .rising(share) : .falling(share)
    }
}

extension InsulinActivityPhase {
    /// Weakest to strongest while the effect rises: green, yellow, orange, red.
    private static let risingColors: [UInt32] = [0x7BC96F, 0xE8D41C, 0xFF8A00, 0xF0281E]
    /// Weakest to strongest while it falls: pale violet, violet, purple, and the red both share at the peak.
    private static let fallingColors: [UInt32] = [0xD9CCE6, 0xA98AD0, 0x9A3FA8, 0xF0281E]

    var color: UIColor {
        switch self {
        case .rising(let share):
            return Self.color(at: share, in: Self.risingColors)
        case .falling(let share):
            return Self.color(at: share, in: Self.fallingColors)
        case .finished:
            return .systemGray2
        }
    }

    /// The phase in words, for example "80% rising".
    var localizedDescription: String {
        switch self {
        case .rising(let share):
            return String(format: LocalizedString("%1$@ rising", comment: "Effect of a bolus on its way to its strongest (1: current share of the strongest effect, in percent)"), Self.percentString(share))
        case .falling(let share):
            return String(format: LocalizedString("%1$@ falling", comment: "Effect of a bolus past its strongest (1: current share of the strongest effect, in percent)"), Self.percentString(share))
        case .finished:
            return LocalizedString("worn off", comment: "Describes a bolus that no longer has an effect")
        }
    }

    private static func percentString(_ share: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: share)) ?? ""
    }

    /// The color at `share` (0 to 1) of evenly spaced sRGB colors.
    private static func color(at share: Double, in colors: [UInt32]) -> UIColor {
        let position = min(max(share, 0), 1) * Double(colors.count - 1)
        let index = min(Int(position), colors.count - 2)
        let fraction = position - Double(index)

        func component(_ shift: UInt32) -> CGFloat {
            let lower = Double((colors[index] >> shift) & 0xFF)
            let upper = Double((colors[index + 1] >> shift) & 0xFF)
            return CGFloat((lower + (upper - lower) * fraction) / 255)
        }

        return UIColor(red: component(16), green: component(8), blue: component(0), alpha: 1)
    }
}
