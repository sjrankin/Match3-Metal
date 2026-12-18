//
//  SuperballTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/18/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct SuperballTests {
    /// The speed a ball dropped onto the floor leaves with, as a share of the speed it arrived with.
    ///
    /// - Parameter Body: The ball, a small sphere.
    private func Rebound(_ Body: FlyingBody) -> Float {
        var Ball = Body
        Ball.Velocity = [0, -10, 0]
        Ball.Position = [0, Ball.PointRadius - 0.01, 0]
        Ball.Collide(nil)
        return Ball.Velocity.y / 10
    }

    /// A superball keeps far more of its speed than an ordinary fragment.
    @Test func BouncesHarderThanMiniMe() throws {
        let Normal = FlyerSystem(Styles: Looks())
        let Super = FlyerSystem(Styles: Looks())
        Normal.MiniMe(Kind: 0, From: [0, 5, 0], Count: 1)
        Super.Superball(Kind: 0, From: [0, 5, 0], Count: 1)
        var Plain = try #require(Normal.Flyers.first)
        var Fast = try #require(Super.Flyers.first)
        Plain.Points = [.zero]; Fast.Points = [.zero]
        Plain.Spin = .zero; Fast.Spin = .zero
        #expect(Rebound(Fast) > 0.8)
        #expect(Rebound(Plain) < 0.3)
        #expect(Fast.MaxAge > Plain.MaxAge)
    }
}
