import CoreGraphics
import simd

/// What the renderer needs to know about the scene besides the things in it.
struct SceneState {
    var Eye = SIMD3<Float>(0, 10, 25)
    var Target = SIMD3<Float>(0, 4, 0)
    /// Vertical field of view in radians.
    var FieldOfView: Float = .pi / 4
    var SunDirection = SIMD3<Float>(0.324, 0.643, 0.694)
    /// How much ambient light there is.
    var AmbientEnergy: Float = 0.55
    var Background = BackgroundKind.Gray
    var Specular = false
    var Metallic = false
    /// True while the spinning light is on: no reflections, so the sun's shadow side stays dark.
    var DarkSides = false
    var Time: Float = 0

    /// The vertical field of view for a view of this shape: kept across the narrower way, so a tall window still shows the whole
    /// board's width.
    func VerticalFieldOfView(Aspect: Float) -> Float {
        Aspect < 1 ? 2 * atan(tan(FieldOfView / 2) / Aspect) : FieldOfView
    }

    /// The world-space ray from the camera through a point of the view (origin at the top left).
    func Ray(At Point: CGPoint, ViewSize: CGSize) -> (Origin: SIMD3<Float>, Direction: SIMD3<Float>) {
        let Width = Float(max(ViewSize.width, 1))
        let Height = Float(max(ViewSize.height, 1))
        let Aspect = Width / Height
        let Half = tan(VerticalFieldOfView(Aspect: Aspect) / 2)
        let X = (2 * Float(Point.x) / Width - 1) * Half * Aspect
        let Y = (1 - 2 * Float(Point.y) / Height) * Half
        let View = simd_float4x4.LookAt(Eye: Eye, Target: Target).inverse
        return (Eye, simd_normalize(View.TransformVector([X, Y, -1])))
    }
}
