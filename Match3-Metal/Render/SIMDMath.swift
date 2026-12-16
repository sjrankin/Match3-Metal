//
//  SIMDMath.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import simd

extension simd_float4x4 {
    /// The transform that changes nothing.
    static let Identity = matrix_identity_float4x4

    /// A move by `T`.
    ///
    /// - Parameter T: How far to move.
    init(Translation T: SIMD3<Float>) {
        self = matrix_identity_float4x4
        columns.3 = SIMD4(T, 1)
    }

    /// A scaling by `S`.
    ///
    /// - Parameter S: The scale along each axis.
    init(Scale S: SIMD3<Float>) {
        self.init(diagonal: SIMD4(S, 1))
    }

    /// A turn by `Q`.
    ///
    /// - Parameter Q: The turn.
    init(Rotation Q: simd_quatf) {
        self.init(Q)
    }

    /// Translation, then rotation, then scale.
    ///
    /// - Parameters:
    ///   - Position: Where to put it.
    ///   - Rotation: How to turn it.
    ///   - Scale: The scale along each axis.
    init(Position: SIMD3<Float>, Rotation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), Scale: SIMD3<Float> = .one) {
        let R = simd_float3x3(Rotation)
        self.init(columns: (
            SIMD4(R.columns.0 * Scale.x, 0),
            SIMD4(R.columns.1 * Scale.y, 0),
            SIMD4(R.columns.2 * Scale.z, 0),
            SIMD4(Position, 1)
        ))
    }

    /// `P` as a point, moved and turned.
    ///
    /// - Parameter P: The point.
    func TransformPoint(_ P: SIMD3<Float>) -> SIMD3<Float> {
        let R = self * SIMD4(P, 1)
        return SIMD3(R.x, R.y, R.z)
    }

    /// `V` as a direction, turned but not moved.
    ///
    /// - Parameter V: The direction.
    func TransformVector(_ V: SIMD3<Float>) -> SIMD3<Float> {
        let R = self * SIMD4(V, 0)
        return SIMD3(R.x, R.y, R.z)
    }

    /// The move part of the transform.
    var Translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }

    /// A right-handed perspective projection with depth 0 to 1. `FovY` is in radians.
    ///
    /// - Parameters:
    ///   - FovY: The vertical field of view, in radians.
    ///   - Aspect: Width over height.
    ///   - Near: The nearest distance drawn.
    ///   - Far: The farthest distance drawn.
    static func Perspective(FovY: Float, Aspect: Float, Near: Float, Far: Float) -> simd_float4x4 {
        let Y = 1 / tan(FovY / 2)
        let X = Y / Aspect
        let Z = Far / (Near - Far)
        return simd_float4x4(columns: (
            SIMD4(X, 0, 0, 0),
            SIMD4(0, Y, 0, 0),
            SIMD4(0, 0, Z, -1),
            SIMD4(0, 0, Z * Near, 0)
        ))
    }

    /// A projection with no perspective covering `Half` each way, with depth 0 to 1.
    ///
    /// - Parameters:
    ///   - Half: Half the width and height covered.
    ///   - Near: The nearest distance drawn.
    ///   - Far: The farthest distance drawn.
    static func Orthographic(Half: Float, Near: Float, Far: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(1 / Half, 0, 0, 0),
            SIMD4(0, 1 / Half, 0, 0),
            SIMD4(0, 0, 1 / (Near - Far), 0),
            SIMD4(0, 0, Near / (Near - Far), 1)
        ))
    }

    /// A view from `Eye` looking at `Target`.
    ///
    /// - Parameters:
    ///   - Eye: Where the viewer is.
    ///   - Target: What the viewer looks at.
    ///   - Up: Which way is up.
    static func LookAt(Eye: SIMD3<Float>, Target: SIMD3<Float>, Up: SIMD3<Float> = [0, 1, 0]) -> simd_float4x4 {
        let Z = simd_normalize(Eye - Target)
        let X = simd_normalize(simd_cross(Up, Z))
        let Y = simd_cross(Z, X)
        return simd_float4x4(columns: (
            SIMD4(X.x, Y.x, Z.x, 0),
            SIMD4(X.y, Y.y, Z.y, 0),
            SIMD4(X.z, Y.z, Z.z, 0),
            SIMD4(-simd_dot(X, Eye), -simd_dot(Y, Eye), -simd_dot(Z, Eye), 1)
        ))
    }
}

extension simd_quatf {
    /// The quaternion that turns nothing.
    static let Identity = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

    /// A turn of `Angle` radians about `Axis`.
    ///
    /// - Parameters:
    ///   - Angle: The angle, in radians.
    ///   - Axis: The axis to turn about, of any length.
    init(Angle: Float, Axis: SIMD3<Float>) {
        self.init(angle: Angle, axis: simd_normalize(Axis))
    }
}

extension SIMD3 where Scalar == Float {
    /// An sRGB color taken into linear light.
    var Linear: SIMD3<Float> {
        /// One channel converted from sRGB to linear.
        ///
        /// - Parameter C: The sRGB channel, from 0 to 1.
        func Convert(_ C: Float) -> Float {
            C <= 0.04045 ? C / 12.92 : pow((C + 0.055) / 1.055, 2.4)
        }
        return SIMD3(Convert(x), Convert(y), Convert(z))
    }

    /// How bright the color looks.
    var Luminance: Float { 0.2126 * x + 0.7152 * y + 0.0722 * z }

    /// The blend from this color toward `Other` by `Amount`.
    ///
    /// - Parameters:
    ///   - Other: The color to blend toward.
    ///   - Amount: How far to go, from 0 to 1.
    func Mixed(_ Other: SIMD3<Float>, _ Amount: Float) -> SIMD3<Float> {
        self + (Other - self) * Amount
    }

    /// A vector with each part chosen at random from `Range`.
    ///
    /// - Parameter Range: The values each part may take.
    static func RandomIn(_ Range: ClosedRange<Float>) -> SIMD3<Float> {
        SIMD3(Float.random(in: Range), Float.random(in: Range), Float.random(in: Range))
    }

    /// A random unit vector (straight up if the random pick is too short to have a direction).
    static func RandomDirection() -> SIMD3<Float> {
        let V = RandomIn(-1...1)
        return simd_length(V) < 0.05 ? [0, 1, 0] : simd_normalize(V)
    }
}

extension Float {
    /// The signed shortest way round from this angle to `Other` (radians).
    ///
    /// - Parameter Other: The angle to measure to, in radians.
    func AngleDifference(to Other: Float) -> Float {
        let Difference = (Other - self).truncatingRemainder(dividingBy: 2 * .pi)
        return (2 * Difference).truncatingRemainder(dividingBy: 2 * .pi) - Difference
    }

    /// Wraps an angle into -pi..<pi.
    var WrappedAngle: Float {
        let Turn = 2 * Float.pi
        var Result = (self + .pi).truncatingRemainder(dividingBy: Turn)
        if Result < 0 { Result += Turn }
        return Result - .pi
    }
}
