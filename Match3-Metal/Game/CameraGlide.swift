//
//  CameraGlide.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd

/// The camera easing from where it was to where it now belongs, so that it never jumps. Where it belongs may move meanwhile.
struct CameraGlide {
    /// How long the glide takes, in seconds.
    static let Duration: Float = 1.5

    /// Where the camera set off from.
    let FromEye: SIMD3<Float>
    /// What it was looking at.
    let FromTarget: SIMD3<Float>
    /// Seconds since it set off.
    private(set) var Elapsed: Float = 0

    /// Whether the camera has arrived.
    var IsDone: Bool { Elapsed >= Self.Duration }

    /// Moves the glide on.
    ///
    /// - Parameter Delta: Seconds since the last step.
    mutating func Advance(_ Delta: Float) {
        Elapsed += Delta
    }

    /// Where the camera is now, and what it looks at, on the way to `Eye` and `Target`.
    ///
    /// - Parameters:
    ///   - Eye: Where the camera belongs.
    ///   - Target: What it belongs looking at.
    func View(Toward Eye: SIMD3<Float>, _ Target: SIMD3<Float>) -> (Eye: SIMD3<Float>, Target: SIMD3<Float>) {
        let Share = min(Elapsed / Self.Duration, 1)
        // Starts and ends gently.
        let Eased = Share * Share * (3 - 2 * Share)
        return (simd_mix(FromEye, Eye, SIMD3(repeating: Eased)), simd_mix(FromTarget, Target, SIMD3(repeating: Eased)))
    }
}
