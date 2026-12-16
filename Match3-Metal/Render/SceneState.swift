//
//  SceneState.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import CoreGraphics
import simd

/// What the renderer needs to know about the scene besides the things in it.
struct SceneState {
    /// The camera's position.
    var Eye = SIMD3<Float>(0, 10, 25)
    /// What the camera looks at.
    var Target = SIMD3<Float>(0, 4, 0)
    /// Vertical field of view in radians.
    var FieldOfView: Float = .pi / 4
    /// The direction toward the sun.
    var SunDirection = SIMD3<Float>(0.324, 0.643, 0.694)
    /// How much ambient light there is.
    var AmbientEnergy: Float = 0.55
    /// What is drawn behind everything.
    var Background = BackgroundKind.Gray
    /// Whether surfaces have shiny highlights.
    var Specular = false
    /// Whether surfaces look metallic.
    var Metallic = false
    /// True while the spinning light is on: no reflections, so the sun's shadow side stays dark.
    var DarkSides = false
    /// Seconds the scene has run, for moving backgrounds.
    var Time: Float = 0

    /// The vertical field of view for a view of this shape: kept across the narrower way, so a tall window still shows the whole
    /// board's width.
    ///
    /// - Parameter Aspect: Width over height of the view.
    func VerticalFieldOfView(Aspect: Float) -> Float {
        Aspect < 1 ? 2 * atan(tan(FieldOfView / 2) / Aspect) : FieldOfView
    }

    /// How high the camera sits for each unit it stands back.
    static let CameraRise: Float = 0.34

    /// The nearest the camera can stand (the `Distance` of an eye at `[0, CameraRise, 1] * Distance` from where it looks) and
    /// still see every point, given relative to where it looks, within the given shares of the view's width and height.
    ///
    /// - Parameters:
    ///   - Points: What must be in view, relative to where the camera looks.
    ///   - Aspect: Width over height of the view.
    ///   - WidthShare: The share of the width that may be used.
    ///   - HeightShare: The share of the height that may be used.
    func FittingDistance(Points: [SIMD3<Float>], Aspect: Float, WidthShare: Float, HeightShare: Float) -> Float {
        let Half = tan(VerticalFieldOfView(Aspect: Aspect) / 2)
        let Back = simd_normalize(SIMD3<Float>(0, Self.CameraRise, 1))
        let Up = simd_cross(Back, [1, 0, 0])
        let Length = simd_length(SIMD3<Float>(0, Self.CameraRise, 1))
        return Points.reduce(0) { Nearest, Point in
            let Across = abs(Point.x) / (Half * Aspect * WidthShare)
            let Upward = abs(simd_dot(Point, Up)) / (Half * HeightShare)
            return max(Nearest, (max(Across, Upward) + simd_dot(Point, Back)) / Length)
        }
    }

    /// The world-space ray from the camera through a point of the view (origin at the top left).
    ///
    /// - Parameters:
    ///   - Point: The point in the view, from its top left.
    ///   - ViewSize: The size of the view.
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
