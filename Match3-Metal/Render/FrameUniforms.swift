//
//  FrameUniforms.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import simd

/// The layout matches `FrameUniforms` in `Shaders.metal`.
struct FrameUniforms {
    /// World space to the camera's clip space.
    var ViewProjection: simd_float4x4
    /// World space to the sun's clip space, for shadows.
    var LightViewProjection: simd_float4x4
    /// The camera's position.
    var CameraPosition: SIMD4<Float>
    /// The camera's right vector.
    var CameraRight: SIMD4<Float>
    /// The camera's up vector.
    var CameraUp: SIMD4<Float>
    /// The direction toward the sun.
    var SunDirection: SIMD4<Float>
    /// The ambient light.
    var Ambient: SIMD4<Float>
    /// Glossiness, background, aspect ratio and number of point lights.
    var Params: SIMD4<Float>
}
