//
//  AxisSweep.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// One slow turn of the cube about one axis in Attract Mode: a random angle over a random time, eased at both ends.
struct AxisSweep {
    /// The whole angle this sweep turns through, in radians; the sign is the direction.
    let Delta: Float
    /// How long the sweep takes, in seconds.
    let Duration: Float
    /// Seconds of the sweep gone by.
    var Elapsed: Float = 0
    /// How much of `Delta` has been handed out so far.
    var Applied: Float = 0

    /// A sweep with a random direction, angle and duration.
    static func Random() -> AxisSweep {
        let Direction: Float = Bool.random() ? 1 : -1
        return AxisSweep(Delta: Direction * .random(in: 0.5...1.5), Duration: .random(in: 6...14))
    }

    /// The turn to add for this frame.
    ///
    /// - Parameter Seconds: The time since the last step.
    mutating func Step(_ Seconds: Float) -> Float {
        Elapsed += Seconds
        let Progress = min(max(Elapsed / Duration, 0), 1)
        let Eased = Progress * Progress * (3 - 2 * Progress) * Delta
        let Turn = Eased - Applied
        Applied = Eased
        return Turn
    }

    /// Whether the sweep has run its full duration.
    var IsDone: Bool { Elapsed >= Duration }
}
