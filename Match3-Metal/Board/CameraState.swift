import simd

/// Where the camera is and which way it looks, as the boards and effects need it.
struct CameraState {
    var Position = SIMD3<Float>(0, 10, 20)
    var Right = SIMD3<Float>(1, 0, 0)
    var Up = SIMD3<Float>(0, 1, 0)
    /// The way from what is looked at back to the camera.
    var Toward = SIMD3<Float>(0, 0, 1)
}
