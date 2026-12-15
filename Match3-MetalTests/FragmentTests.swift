import simd
import Testing
@testable import Match3_Metal

/// A flat slab of piece-sized blocks standing in the plane z = 0, tilted back, with one cell missing.
private final class SlabCollider: StaticCollider {
    let Hole = SIMD2<Int>(5, 5)
    let Tilt: Float

    init(Tilt: Float) { self.Tilt = Tilt }

    private var Turn: simd_quatf { simd_quatf(angle: Tilt, axis: [1, 0, 0]) }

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

    func Center(_ Col: Int, _ Row: Int) -> SIMD3<Float> {
        Turn.act([Float(Col) - 5, Float(Row) - 5, 0]) + [0, 3, 0]
    }
}

@MainActor
struct FragmentTests {
    /// Small cubes thrown out of a hole in a tilted board must rest on it, never sunk into it.
    @Test(arguments: [Float(-0.9), -0.4, 0.0, 0.5])
    func MiniMeCubesDoNotSinkIntoTheBoard(Tilt: Float) {
        let Board = SlabCollider(Tilt: Tilt)
        // The board is raised so its pieces are in world space; shift the collider's frame with the same offset.
        let System = FlyerSystem(Styles: Looks())
        System.MiniMe(Kind: 0, From: Board.Center(5, 5), Count: 14)
        var Worst: Float = 0
        for _ in 0..<360 {
            System.Advance(1.0 / 60, Board: ShiftedCollider(Board))
            for Body in System.Flyers where Body.Age > 0.5 {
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
    let Inner: SlabCollider
    init(_ Inner: SlabCollider) { self.Inner = Inner }
    func Penetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        Inner.Penetration(Point - [0, 3, 0], Radius: Radius)
    }
}
