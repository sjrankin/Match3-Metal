//
//  ColorblindPaletteTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd
import Testing
@testable import Match3_Metal

struct ColorblindPaletteTests {
    /// Normal sight, then protanopia, deuteranopia and tritanopia (Machado et al. 2009, full strength), as linear RGB matrices.
    private static let Sights: [simd_float3x3] = [
        matrix_identity_float3x3,
        simd_float3x3(rows: [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]),
        simd_float3x3(rows: [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]),
        simd_float3x3(rows: [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]),
    ]

    /// A color as it looks with one kind of sight, in OKLab, where distance follows how different colors look.
    ///
    /// - Parameters:
    ///   - Color: The sRGB color.
    ///   - Sight: The linear RGB matrix of that sight.
    private func Seen(_ Color: SIMD3<Float>, _ Sight: simd_float3x3) -> SIMD3<Float> {
        let Linear = SIMD3<Float>(Lineared(Color.x), Lineared(Color.y), Lineared(Color.z))
        let Changed = simd_clamp(Sight * Linear, .zero, .one)
        let Cones = simd_float3x3(rows: [[0.41222147, 0.53633254, 0.05144599], [0.21190350, 0.68069955, 0.10739696],
                                         [0.08830246, 0.28171884, 0.62997870]]) * Changed
        let Roots = SIMD3<Float>(cbrt(Cones.x), cbrt(Cones.y), cbrt(Cones.z))
        return simd_float3x3(rows: [[0.21045426, 0.79361779, -0.00407205], [1.97799850, -2.42859221, 0.45059371],
                                    [0.02590404, 0.78277177, -0.80867577]]) * Roots
    }

    /// An sRGB channel as linear light.
    ///
    /// - Parameter Channel: The channel, from 0 to 1.
    private func Lineared(_ Channel: Float) -> Float {
        Channel <= 0.04045 ? Channel / 12.92 : pow((Channel + 0.055) / 1.055, 2.4)
    }

    /// However many groups are in play, every two of them look clearly different with any of those kinds of sight.
    ///
    /// - Parameters:
    ///   - Groups: How many groups are in play.
    ///   - Apart: The least distance wanted between two of them.
    @Test(arguments: zip(3...8, [Float(0.3), 0.27, 0.17, 0.17, 0.15, 0.14]))
    func GroupsStayApart(Groups: Int, Apart: Float) {
        let Colors = Looks.ColorblindPalette.prefix(Groups)
        for Sight in Self.Sights {
            for (Index, First) in Colors.enumerated() {
                for Second in Colors.dropFirst(Index + 1) {
                    #expect(simd_distance(Seen(First, Sight), Seen(Second, Sight)) > Apart)
                }
            }
        }
    }

    /// The setting changes the colors the pieces are drawn in, and changes them back.
    @Test func TheSettingRecolorsPieces() {
        let Styles = Looks()
        Styles.Colorblind = true
        Styles.RefreshColors()
        #expect(Styles.Shown == Looks.ColorblindPalette)
        Styles.Colorblind = false
        Styles.RefreshColors()
        #expect(Styles.Shown == Looks.Palette)
    }
}
