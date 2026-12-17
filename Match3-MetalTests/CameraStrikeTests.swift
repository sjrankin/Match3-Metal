//
//  CameraStrikeTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct CameraStrikeTests {
    /// A piece flying at the camera bounces back and is left outside it.
    @Test func AFlyingPieceBouncesOff() {
        var Body = FlyingBody(Position: [0, 5, 1.2])
        Body.Velocity = [0, 0, -10]
        Body.Strike(Camera: [0, 5, 0], Moving: .zero)
        #expect(Body.Velocity.z > 0)
        #expect(Body.Position.z >= FlyingBody.CameraRadius + Body.BallRadius - 0.001)
        #expect(!Body.Touching)
    }

    /// A camera flying into a resting piece knocks it away; one out of reach leaves it alone.
    @Test func TheMovingCameraKnocksPiecesAway() {
        var Body = FlyingBody(Position: [0, 0.46, 0])
        Body.Asleep = true
        Body.Strike(Camera: [0, 0.6, 5], Moving: [0, 0, -8])
        #expect(Body.Asleep && Body.Velocity == .zero)
        Body.Strike(Camera: [0, 0.6, 1.2], Moving: [0, 0, -8])
        #expect(!Body.Asleep)
        #expect(Body.Velocity.z < -4)
    }
}
