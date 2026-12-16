//
//  CameraState.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import simd

/// Where the camera is and which way it looks, as the boards and effects need it.
struct CameraState {
    /// The camera's world position.
    var Position = SIMD3<Float>(0, 10, 20)
    /// The unit vector pointing right on screen.
    var Right = SIMD3<Float>(1, 0, 0)
    /// The unit vector pointing up on screen.
    var Up = SIMD3<Float>(0, 1, 0)
    /// The way from what is looked at back to the camera.
    var Toward = SIMD3<Float>(0, 0, 1)
}
