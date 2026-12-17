//
//  TourFlight.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd

/// The camera's tour of the board: it circles, rising and falling, and every so often dives in among the pieces and comes back
/// out. It starts exactly where the camera normally stands, so there is no jump.
struct TourFlight {
    /// The middle of the board.
    let Middle: SIMD3<Float>
    /// How far the normal camera is from the middle.
    let Distance: Float
    /// How high the normal camera looks down from, in radians.
    let Elevation: Float
    /// The radius of the board.
    let Radius: Float

    /// Seconds for one turn around the board.
    private static let TurnTime: Float = 26
    /// Seconds from one dive into the board to the next.
    static let DiveTime: Float = 22
    /// Seconds for one rise and fall.
    private static let BobTime: Float = 17
    /// The closest the camera comes to the middle, as a share of the board's radius.
    private static let Closest: Float = 0.2
    /// The lowest the camera flies, above the floor.
    static let FloorClearance: Float = 0.6

    /// Where the camera is and what it looks at, `Time` seconds into the tour.
    ///
    /// - Parameter Time: Seconds since the tour began.
    func View(At Time: Float) -> (Eye: SIMD3<Float>, Target: SIMD3<Float>) {
        let Around = 2 * Float.pi * Time / Self.TurnTime
        let Up = Elevation + 0.35 * sin(2 * Float.pi * Time / Self.BobTime)
        // 0 far out, 1 deepest in.
        let Dive = (1 - cos(2 * Float.pi * Time / Self.DiveTime)) / 2
        let Away = Distance + (Radius * Self.Closest - Distance) * Dive
        var Eye = Middle + SIMD3(sin(Around) * cos(Up), sin(Up), cos(Around) * cos(Up)) * Away
        Eye.y = max(Eye.y, Self.FloorClearance)
        // Far out it watches the middle; deep in it looks ahead, the way it is flying.
        let Ahead = SIMD3<Float>(cos(Around), 0, -sin(Around))
        return (Eye, Middle + Ahead * (Radius * Dive * Dive))
    }
}
