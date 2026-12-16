//
//  SmokeBurst.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The "Puff of Smoke" removal effect: the pieces are gone at once and a few soft, gray puffs are left where each stood. The puffs
/// swell, drift up and sideways, and thin out to nothing, all from a single progress value.
final class SmokeBurst {
    private static let PuffsPerPiece = 6
    private static let FullDensityPieces = 6
    private static let MinPuffsPerPiece = 3
    private static let StartSize: ClosedRange<Float> = 0.6...0.9
    private static let EndSize: ClosedRange<Float> = 1.5...2.4
    private static let Rise: ClosedRange<Float> = 0.4...1.2
    private static let Drift: Float = 0.5
    private static let Scatter: Float = 0.25
    private static let FrontLift: Float = 0.75
    private static let Billow: ClosedRange<Float> = 0.3...0.8
    /// How long the smoke takes to clear, in seconds at Removal Speed 1.
    static let DissipationTime: Float = 1.9
    private static let FadeInShare: Float = 0.03
    private static let Opacity: Float = 0.95
    private static let MinStrength: Float = 0.85
    private static let Gray = SIMD3<Float>(0.84, 0.85, 0.88)
    private static let TintShare: Float = 0.3

    private struct Puff {
        /// Where the puff starts.
        let Start: SIMD3<Float>
        /// How far and which way it travels.
        let Path: SIMD3<Float>
        /// Its size at the start.
        let StartSize: Float
        /// Its size at the end.
        let EndSize: Float
        /// Its color.
        let Color: SIMD3<Float>
        /// How opaque it is at most.
        let Strength: Float
    }

    /// Seconds the burst lasts.
    let Life: Float
    /// Seconds since it began.
    var Age: Float = 0
    private var Puffs: [Puff] = []

    /// How many puffs each piece of a group of `Pieces` gets: fewer for a big group.
    ///
    /// - Parameter Pieces: How many pieces are being removed.
    static func PuffsFor(_ Pieces: Int) -> Int {
        min(max(PuffsPerPiece - max(Pieces - FullDensityPieces, 0) / 6, MinPuffsPerPiece), PuffsPerPiece)
    }

    /// How many puffs the burst holds.
    var PuffCount: Int { Puffs.count }

    /// `Pieces` are where each piece stood, its color (sRGB) and the way out of its face. `Up` is the way the smoke rises.
    ///
    /// - Parameters:
    ///   - Pieces: The position, color and way out of each piece.
    ///   - RemovalSpeed: A multiplier for how fast removed pieces leave.
    ///   - Up: The direction smoke drifts.
    init?(Pieces: [(Position: SIMD3<Float>, Color: SIMD3<Float>, Out: SIMD3<Float>)], RemovalSpeed: Float, Up: SIMD3<Float>) {
        if Pieces.isEmpty { return nil }
        Life = max(Self.DissipationTime / max(RemovalSpeed, 0.1), 0.05)
        let Rising = simd_length(Up) > 0.001 ? simd_normalize(Up) : SIMD3<Float>(0, 1, 0)
        let Across = simd_normalize(simd_cross(Rising, abs(simd_dot(Rising, [0, 0, -1])) < 0.9 ? [0, 0, -1] : [1, 0, 0]))
        let Along = simd_cross(Rising, Across)
        let Each = Self.PuffsFor(Pieces.count)
        for Piece in Pieces {
            let Base = Self.Gray.Mixed(Piece.Color, Self.TintShare)
            let Out = Piece.Out
            for _ in 0..<Each {
                let Start = Piece.Position + Out * Self.FrontLift + .RandomIn(-Self.Scatter...Self.Scatter)
                var Sideways = Across * Float.random(in: -Self.Drift...Self.Drift) + Along * Float.random(in: -Self.Drift...Self.Drift)
                Sideways -= Out * simd_dot(Sideways, Out)
                Sideways -= Rising * simd_dot(Sideways, Rising)
                let Path = Sideways + Rising * Float.random(in: Self.Rise) + Out * Float.random(in: Self.Billow)
                let Shade = Float.random(in: 0.88...1.08)
                Puffs.append(Puff(Start: Start, Path: Path, StartSize: .random(in: Self.StartSize), EndSize: .random(in: Self.EndSize),
                                  Color: simd_min(Base * Shade, .one), Strength: .random(in: Self.MinStrength...1)))
            }
        }
    }

    /// How opaque the smoke is `Progress` of the way through its life: it fades in quickly, then thins out smoothly to nothing.
    ///
    /// - Parameter Progress: How far through its life the burst is, from 0 to 1.
    static func OpacityAt(_ Progress: Float) -> Float {
        min(max(Progress / FadeInShare, 0), 1) * pow(1 - min(max(Progress, 0), 1), 1.5) * Opacity
    }

    /// How far a puff has swelled and risen: quick at first, then settling.
    ///
    /// - Parameter Progress: How far through its life the burst is, from 0 to 1.
    static func SpreadAt(_ Progress: Float) -> Float {
        let Left = 1 - min(max(Progress, 0), 1)
        return 1 - Left * Left
    }

    /// Adds the puffs to `List`.
    ///
    /// - Parameter List: The render list to add to.
    func Draw(Into List: inout RenderList) {
        let Progress = min(max(Age / Life, 0), 1)
        let Strength = Self.OpacityAt(Progress)
        let Spread = Self.SpreadAt(Progress)
        for Item in Puffs {
            let Width = Item.StartSize + (Item.EndSize - Item.StartSize) * Spread
            List.BlendedSprites.append(SpriteInstance(
                PositionSize: SIMD4(Item.Start + Item.Path * Spread, Width),
                Color: SIMD4(Item.Color.Linear, Item.Strength * Strength),
                Params: [SpriteFalloff.Smoke.rawValue, 0, 0, 0]))
        }
    }
}
