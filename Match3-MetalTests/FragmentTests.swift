//
//  FragmentTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/15/26.
//

import simd
import Testing
@testable import Match3_Metal

/// A flat slab of piece-sized blocks standing in the plane z = 0, tilted back, with one cell missing.
private final class SlabCollider: StaticCollider {
    /// The one cell of the slab with no piece in it.
    let Hole = SIMD2<Int>(5, 5)
    /// How far the slab is tipped, in radians.
    let Tilt: Float

    /// A slab tipped by `Tilt`.
    ///
    /// - Parameter Tilt: How far the slab is tipped, in radians.
    init(Tilt: Float) { self.Tilt = Tilt }

    private var Turn: simd_quatf { simd_quatf(angle: Tilt, axis: [1, 0, 0]) }

    /// How a ball overlaps the slab's pieces.
    ///
    /// - Parameters:
    ///   - Point: The ball's center, in world space.
    ///   - Radius: The ball's radius.
    func Penetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        let Local = Turn.inverse.act(Point)
        var Best: Contact?
        for Col in 0..<11 {
            for Row in 0..<11 where SIMD2(Col, Row) != Hole {
                let Offset = Local - SIMD3(Float(Col) - 5, Float(Row) - 5, 0)
                if let Hit = Contact.Box(Offset, Radius: Radius, Half: Looks.BlockSize / 2), Hit.Depth > (Best?.Depth ?? 0) {
                    Best = Contact(Normal: Turn.act(Hit.Normal), Depth: Hit.Depth)
                }
            }
        }
        return Best
    }

    /// The world position of a cell's middle.
    ///
    /// - Parameters:
    ///   - Col: The cell's column.
    ///   - Row: The cell's row.
    func Center(_ Col: Int, _ Row: Int) -> SIMD3<Float> {
        Turn.act([Float(Col) - 5, Float(Row) - 5, 0]) + [0, 3, 0]
    }
}

@MainActor
struct FragmentTests {
    /// Small cubes thrown out of a hole in a tilted board must rest on it, never sunk into it.
    ///
    /// - Parameter Tilt: How far the slab is tipped, in radians.
    @Test(arguments: [Float(-0.9), -0.4, 0.0, 0.5])
    func MiniMeCubesDoNotSinkIntoTheBoard(Tilt: Float) {
        let Board = SlabCollider(Tilt: Tilt)
        // The board is raised so its pieces are in world space; shift the collider's frame with the same offset.
        let System = FlyerSystem(Styles: Looks())
        System.MiniMe(Kind: 0, From: Board.Center(5, 5), Count: 14)
        var Worst: Float = 0
        for _ in 0..<360 {
            System.Advance(1.0 / 60, Board: ShiftedCollider(Board))
            // Only bodies lying still: one caught in the middle of a bounce is out again the next step.
            for Body in System.Flyers where Body.Asleep || Body.RestSteps >= 12 {
                for Point in Body.Points {
                    let World = Body.Position + Body.Rotation.act(Point)
                    if let Hit = ShiftedCollider(Board).Penetration(World, Radius: 0) { Worst = max(Worst, Hit.Depth) }
                }
            }
        }
        #expect(Worst < 0.02, "deepest overlap \(Worst)")
    }
}

/// The slab above, moved up 3 so the floor does not cut through it.
private final class ShiftedCollider: StaticCollider {
    /// The slab being raised.
    let Inner: SlabCollider
    /// Holds `Inner` above the floor.
    ///
    /// - Parameter Inner: The slab to raise.
    init(_ Inner: SlabCollider) { self.Inner = Inner }
    /// How a ball overlaps the raised slab.
    ///
    /// - Parameters:
    ///   - Point: The ball's center, in world space.
    ///   - Radius: The ball's radius.
    func Penetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        Inner.Penetration(Point - [0, 3, 0], Radius: Radius)
    }
}
