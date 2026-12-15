import simd

/// The layout matches `FrameUniforms` in `Shaders.metal`.
struct FrameUniforms {
    var ViewProjection: simd_float4x4
    var LightViewProjection: simd_float4x4
    var CameraPosition: SIMD4<Float>
    var CameraRight: SIMD4<Float>
    var CameraUp: SIMD4<Float>
    var SunDirection: SIMD4<Float>
    var Ambient: SIMD4<Float>
    var Params: SIMD4<Float>
}
