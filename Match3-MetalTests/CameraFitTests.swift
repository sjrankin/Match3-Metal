//
//  CameraFitTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/16/26.
//

import simd
import Testing
@testable import Match3_Metal

struct CameraFitTests {
    /// Portrait phone, folded Duo, unfolded Duo and landscape phone.
    ///
    /// - Parameter Aspect: Width over height of the view.
    @Test(arguments: [Float(0.46), 0.69, 1.42, 2.17])
    func EveryPointIsInViewAndOneReachesTheLimit(Aspect: Float) {
        let Scene = SceneState()
        let Points = [SIMD3<Float>(-5.5, -5.5, 0.5), [5.5, -5.5, 0.5], [-5.5, 5.5, -0.5], [5.5, 5.5, 0.5]]
        let Distance = Scene.FittingDistance(Points: Points, Aspect: Aspect, WidthShare: 0.96, HeightShare: 0.72)
        let Eye = SIMD3<Float>(0, SceneState.CameraRise, 1) * Distance
        let View = simd_float4x4.LookAt(Eye: Eye, Target: .zero)
        let Projection = simd_float4x4.Perspective(FovY: Scene.VerticalFieldOfView(Aspect: Aspect), Aspect: Aspect,
                                                   Near: 0.1, Far: 500)
        var Fullest: Float = 0
        for Point in Points {
            let Clip = Projection * View * SIMD4(Point, 1)
            let Across = abs(Clip.x / Clip.w) / 0.96
            let Upward = abs(Clip.y / Clip.w) / 0.72
            Fullest = max(Fullest, Across, Upward)
        }
        #expect(abs(Fullest - 1) < 0.001)
    }
}
