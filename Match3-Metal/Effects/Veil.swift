//
//  Veil.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The Malicious veil: one flat sheet facing the screen, over the whole board, that works like a colored filter. It multiplies what is
/// behind it by the filter color, chosen so the hidden piece color comes out nearly black.
final class Veil {
    /// Seconds the veil takes to drop or lift.
    static let AnimationTime: Float = 0.5
    private static let Margin: Float = 0.4

    /// sRGB.
    let Filter: SIMD3<Float>
    private var Amount: Float = 0
    /// Whether the veil is on its way up.
    private(set) var Lifting = false

    /// A veil that filters out the color `Hidden`.
    ///
    /// - Parameter Hidden: The color the veil filters out.
    init(Hidden: SIMD3<Float>) {
        Filter = Self.FilterColor(Hidden)
    }

    /// The complement of `Hidden`, scaled so the brightest channel is full. (A color with next to no hue is just dimmed.)
    ///
    /// - Parameter Hidden: The color to be filtered out.
    static func FilterColor(_ Hidden: SIMD3<Float>) -> SIMD3<Float> {
        if Hidden.max() - Hidden.min() < 0.2 { return [0.4, 0.45, 0.5] }
        let Inverse = SIMD3<Float>.one - Hidden
        return Inverse / max(Inverse.max(), 0.001)
    }

    /// Whether the veil has lifted completely.
    var IsGone: Bool { Lifting && Amount <= 0 }

    /// Starts lifting the veil.
    func Lift() {
        Lifting = true
    }

    /// Moves the veil down or up.
    ///
    /// - Parameter Delta: Seconds since the last step.
    func Advance(_ Delta: Float) {
        Amount = min(max(Amount + (Lifting ? -Delta : Delta) / Self.AnimationTime, 0), 1)
    }

    /// The filter color as far as the veil has dropped, with how far that is in the fourth part.
    private var CurrentColor: SIMD4<Float> {
        let Eased = 0.5 - 0.5 * cos(.pi * Amount)
        return SIMD4(SIMD3<Float>.one.Mixed(Filter, Eased).Linear, Eased)
    }

    /// A sheet that faces the camera and stays put however the board is turned: large enough to cover, on the screen, the whole
    /// ball the board turns within.
    ///
    /// - Parameters:
    ///   - Center: The point the board turns about, in world space.
    ///   - Radius: The distance from there to the board's farthest corner.
    ///   - Camera: The camera's position.
    ///   - CameraUp: The camera's up vector.
    ///   - List: The render list to add to.
    func Draw(Center: SIMD3<Float>, Radius: Float, Camera: SIMD3<Float>, CameraUp: SIMD3<Float>, Into List: inout RenderList) {
        let Offset = Camera - Center
        let Distance = simd_length(Offset)
        let ToEye = Offset / max(Distance, 0.001)
        let Right = simd_normalize(simd_cross(CameraUp, ToEye))
        let Up = simd_cross(ToEye, Right)
        // The ball's outline is a little wider than the ball where it crosses the sheet, more so the nearer the camera is.
        let Outline = Radius * Distance / max(Distance * Distance - Radius * Radius, Radius * Radius / 4).squareRoot()
        let Side = 2 * (Outline + Self.Margin)
        let Model = simd_float4x4(columns: (SIMD4(Right * Side, 0), SIMD4(Up * Side, 0), SIMD4(ToEye, 0), SIMD4(Center, 1)))
        List.Veils.append(MeshInstance(Model: Model, Color: CurrentColor))
    }
}
