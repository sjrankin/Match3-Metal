//
//  PuddlingBurstTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/18/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct PuddlingBurstTests {
    private let Pieces: [(Position: SIMD3<Float>, Color: SIMD3<Float>, Out: SIMD3<Float>)] = [
        ([0, 6, 0], [0.9, 0.1, 0.1], [0, 0, 1]), ([1, 6, 0], [0.9, 0.1, 0.1], [0, 0, 1]),
    ]

    /// The whole of a burst's parts that are drawn at `Age`.
    ///
    /// - Parameter Age: Seconds since the burst began.
    private func Drawn(_ Burst: PuddlingBurst, At Age: Float) -> [MeshInstance] {
        Burst.Age = Age
        var List = RenderList()
        Burst.Draw(Into: &List)
        return (List.Opaque[.Sphere] ?? []) + List.Transparent.map(\.Instance)
    }

    /// The piece is drawn as liquid at the start, with its drops to come; at the end nothing is left.
    @Test func StartsAsABlobAndEndsEmpty() throws {
        let Burst = try #require(PuddlingBurst(Pieces: Pieces, RemovalSpeed: 1))
        #expect(Burst.DropCount == 2 * PuddlingBurst.DropsFor(2))
        #expect(Drawn(Burst, At: 0).count == Pieces.count)
        #expect(Drawn(Burst, At: Burst.Life).isEmpty)
        #expect(PuddlingBurst(Pieces: [], RemovalSpeed: 1) == nil)
    }

    /// Once the drops have landed, what is left lies flat on the floor and then fades.
    @Test func PuddlesLieOnTheFloorAndFade() throws {
        let Burst = try #require(PuddlingBurst(Pieces: Pieces, RemovalSpeed: 1))
        // Just after the last drop lands, every drop is a puddle on the floor, and the last is not yet fading.
        let Settled = Drawn(Burst, At: Burst.Life - 2)
        #expect(Settled.count == Burst.DropCount)
        #expect(Settled.allSatisfy { $0.Model.columns.3.y == 0 })
        #expect(Settled.contains { $0.Color.w == 1 })
        let Fading = Drawn(Burst, At: Burst.Life - 0.4)
        #expect(!Fading.isEmpty && Fading.allSatisfy { $0.Color.w < 1 })
    }

    /// A drop falls: it is lower later and never below the floor on the way.
    @Test func DropsFallToTheFloor() throws {
        let Burst = try #require(PuddlingBurst(Pieces: Pieces, RemovalSpeed: 1))
        var Lowest: Float = .infinity
        for Step in 1..<40 {
            for Part in Drawn(Burst, At: Float(Step) * 0.02) where Part.Model.columns.3.y > 0 {
                Lowest = min(Lowest, Part.Model.columns.3.y)
            }
        }
        #expect(Lowest < 6)
        #expect(Lowest >= 0)
    }

    /// A bigger group makes fewer drops for each piece.
    @Test func BigGroupsMakeFewerDrops() {
        #expect(PuddlingBurst.DropsFor(3) == 6)
        #expect(PuddlingBurst.DropsFor(60) < PuddlingBurst.DropsFor(3))
        #expect(PuddlingBurst.DropsFor(1000) == 3)
    }
}
