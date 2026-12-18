//
//  LiquidBurstTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/18/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct LiquidBurstTests {
    private let Pieces: [(Position: SIMD3<Float>, Color: SIMD3<Float>, Out: SIMD3<Float>)] = [([0, 6, 0], [0.1, 0.3, 0.9], [0, 0, 1])]
    /// A block 3 tall and 3 square standing on the floor under the piece.
    private let Block: (SIMD3<Float>, Float) -> Contact? = { Point, Radius in
        Contact.Box(Point - [0, 1.5, 0], Radius: Radius, Half: 1.5)
    }

    /// What is drawn `Age` seconds in: the corners of each surface.
    ///
    /// - Parameters:
    ///   - Burst: The burst.
    ///   - Age: Seconds since it began.
    private func Drawn(_ Burst: LiquidBurst, At Age: Float) -> RenderList {
        Burst.Age = Age
        var List = RenderList()
        Burst.Draw(Into: &List)
        return List
    }

    /// A stream with nothing in its way falls straight to the floor.
    @Test func FallsToTheFloor() throws {
        let Burst = try #require(LiquidBurst(Pieces: Pieces, RemovalSpeed: 1))
        let Path = try #require(Burst.Paths.first)
        #expect(Path.count > 5)
        #expect(Path.last.map { $0.Position.y < 0.2 } == true)
        #expect(zip(Path, Path.dropFirst()).allSatisfy { $0.Time < $1.Time })
    }

    /// A stream runs over a block in its way, and never goes into it.
    @Test func RunsOverWhatIsInTheWay() throws {
        for _ in 0..<20 {
            let Burst = try #require(LiquidBurst(Pieces: Pieces, RemovalSpeed: 1, Surface: Block))
            let Path = try #require(Burst.Paths.first)
            #expect(Path.allSatisfy { Block($0.Position, 0.0) == nil || ($0.Position.y > 2.9) })
            // It reaches the floor beside the block, not under it.
            let End = try #require(Path.last).Position
            #expect(max(abs(End.x), abs(End.z)) > 1.4)
        }
    }

    /// The stream is one mesh in one piece, and the puddle appears when it lands, lies on the floor and fades away.
    @Test func OneStreamThenAPuddleThatFades() throws {
        let Burst = try #require(LiquidBurst(Pieces: Pieces, RemovalSpeed: 1))
        let Landing = try #require(Burst.Paths.first?.last).Time
        let Falling = Drawn(Burst, At: Landing / 2)
        #expect(Falling.Surfaces.count == 1)
        #expect(Falling.Surfaces[0].Vertices.allSatisfy { $0.Position.x.isFinite && abs($0.Normal.y) <= 1.0001 })
        let Puddled = Drawn(Burst, At: Landing + 1)
        let Puddle = try #require(Puddled.Surfaces.last)
        #expect(Puddle.Vertices.allSatisfy { $0.Position.y >= 0 && $0.Position.y < 0.05 })
        #expect(!Puddle.Fading)
        let Fading = Drawn(Burst, At: Burst.Life - 0.3)
        #expect(Fading.Surfaces.last?.Fading == true)
        #expect(Drawn(Burst, At: Burst.Life).Surfaces.isEmpty)
    }

    /// Slow liquid makes a thicker stream than fast.
    @Test func SlowLiquidIsThicker() {
        #expect(LiquidBurst.StreamRadius(1) > LiquidBurst.StreamRadius(12))
        #expect(LiquidBurst.StreamRadius(0) <= 0.2)
    }

    /// Every face of a stream and of a puddle is wound to face the way its corners' normals point, or it would be culled.
    @Test func FacesAreWoundOutward() throws {
        let Burst = try #require(LiquidBurst(Pieces: Pieces, RemovalSpeed: 1))
        let Landing = try #require(Burst.Paths.first?.last).Time
        for Age in [Landing / 2, Landing + 0.5] {
            for Surface in Drawn(Burst, At: Age).Surfaces {
                for Corner in stride(from: 0, to: Surface.Indices.count, by: 3) {
                    let Three = (0..<3).map { Surface.Vertices[Int(Surface.Indices[Corner + $0])] }
                    let P = Three.map { SIMD3($0.Position.x, $0.Position.y, $0.Position.z) }
                    let Facing = simd_cross(P[1] - P[0], P[2] - P[0])
                    let Normal = Three.reduce(SIMD3<Float>.zero) { $0 + SIMD3($1.Normal.x, $1.Normal.y, $1.Normal.z) }
                    #expect(simd_dot(Facing, Normal) >= 0)
                }
            }
        }
    }
}
