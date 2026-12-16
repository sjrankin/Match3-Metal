//
//  DyingPiece.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// A removed piece playing one of the effects that happen where it stands: Spin and Shrink, Spin then Vanish, or Glowing Hot
/// (a red glow with flames, held briefly, then faded away).
final class DyingPiece {
    /// Seconds the Spin and Shrink effects take.
    static let Duration: Float = 0.5
    private static let Turns: Float = 1.5
    private static let HotHold: Float = 0.3
    private static let HotFade: Float = 0.2
    /// Glowing Hot lets the refill start this long after the glow begins, while the piece is still fading out.
    private static let HotRelease: Float = 0.35
    private static let HotColor = SIMD3<Float>(1, 0.1, 0)
    private static let HotEnergy: Float = 3
    private static let FlameCount: Float = 12
    private static let FlameLife: Float = 0.22

    private struct Flame {
        /// Where the flame is, in board space.
        var Position: SIMD3<Float>
        /// How it moves, per second.
        let Velocity: SIMD3<Float>
        /// How big it is.
        let Size: Float
        /// Seconds since it appeared.
        var Age: Float = 0
    }

    private let Node: PieceNode
    private let Effect: RemovalEffect
    private let Axis = SIMD3<Float>.RandomDirection()
    private var Age: Float = 0
    private var Flames: [Flame] = []
    private var FlameDebt: Float = 0
    /// Called once, when the board no longer needs to wait for this piece.
    private var Done: (() -> Void)?

    /// Plays `Effect` on a removed piece, calling `Done` when the refill may start.
    ///
    /// - Parameters:
    ///   - Node: The removed piece.
    ///   - Effect: The effect to play.
    ///   - Done: Called when the refill may start.
    init(Node: PieceNode, Effect: RemovalEffect, Done: @escaping () -> Void) {
        self.Node = Node
        self.Effect = Effect
        self.Done = Done
    }

    private var PieceDuration: Float {
        Effect == .GlowingHot ? Self.HotHold + Self.HotFade : Self.Duration
    }

    /// Whether the effect is over and can be discarded.
    var IsFinished: Bool {
        Age >= PieceDuration && Flames.isEmpty && Done == nil
    }

    /// Calls `Done`, once.
    private func Release() {
        Done?()
        Done = nil
    }

    /// Advances the effect by `Delta` seconds.
    ///
    /// - Parameters:
    ///   - Delta: Seconds since the last step.
    ///   - Board: The board-to-world transform.
    func Advance(_ Delta: Float, Board: simd_float4x4) {
        Age += Delta
        if Effect == .GlowingHot {
            if Age >= Self.HotRelease { Release() }
            AdvanceFlames(Delta, Board: Board)
        } else if Age >= Self.Duration {
            Release()
        }
    }

    /// Flames lick up from the piece for as long as it glows, rising against world gravity.
    ///
    /// - Parameters:
    ///   - Delta: Seconds since the last step.
    ///   - Board: The board-to-world transform.
    private func AdvanceFlames(_ Delta: Float, Board: simd_float4x4) {
        for Index in Flames.indices {
            Flames[Index].Age += Delta
            Flames[Index].Position += Flames[Index].Velocity * Delta
        }
        Flames.removeAll { $0.Age >= Self.FlameLife }
        guard Age < PieceDuration else { return }
        FlameDebt += Delta * Self.FlameCount / Self.FlameLife
        let Center = Board.TransformPoint(Node.Position)
        let Extent = Looks.BlockSize * 0.4
        while FlameDebt >= 1 {
            FlameDebt -= 1
            let Lean = SIMD3<Float>(.random(in: -0.4...0.4), 1, .random(in: -0.4...0.4))
            Flames.append(Flame(Position: Center + Board.TransformVector(.RandomIn(-Extent...Extent)),
                                Velocity: simd_normalize(Lean) * Float.random(in: 0.8...1.6),
                                Size: .random(in: 0.7...1.2)))
        }
    }

    /// Adds the piece and its flames to `List`.
    ///
    /// - Parameters:
    ///   - Styles: The piece shapes and colors.
    ///   - Board: The board-to-world transform.
    ///   - List: The render list to add to.
    func Draw(Styles: Looks, Board: simd_float4x4, Into List: inout RenderList) {
        if Age < PieceDuration {
            var Model = Node.LocalMatrix
            var Fade: Looks.Fade?
            var Emission = SIMD3<Float>.zero
            if Effect == .GlowingHot {
                let Gone = min(max((Age - Self.HotHold) / Self.HotFade, 0), 1)
                Emission = Self.HotColor.Linear * Self.HotEnergy
                Fade = Looks.Fade(Body: 1 - Gone, Edge: max(1 - Gone / 0.3, 0), Shine: max(1 - Gone / 0.4, 0))
            } else {
                let Progress = Age / Self.Duration
                let Size = Effect == .SpinShrink ? max(1 - Progress, 0.001) : 1
                let Turn = simd_quatf(angle: 2 * .pi * Self.Turns * Progress, axis: Axis)
                Model = simd_float4x4(Position: Node.Position, Rotation: Turn, Scale: .init(repeating: Size * Node.Scale))
            }
            Styles.Draw(Kind: Node.Kind, Model: Board * Model, Fading: Fade, Emission: Emission, Into: &List)
        }
        for Item in Flames {
            let T = Item.Age / Self.FlameLife
            // Swells then shrinks, and goes from white-yellow through orange to red.
            let Swell = T < 0.3 ? 0.6 + 0.4 * T / 0.3 : 1 - (T - 0.3) / 0.7
            let Color: SIMD4<Float>
            if T < 0.45 {
                let K = T / 0.45
                Color = simd_mix(SIMD4(1, 0.95, 0.5, 1), SIMD4(1, 0.45, 0.05, 0.9), SIMD4(repeating: K))
            } else {
                let K = (T - 0.45) / 0.55
                Color = simd_mix(SIMD4(1, 0.45, 0.05, 0.9), SIMD4(0.8, 0.05, 0, 0), SIMD4(repeating: K))
            }
            List.AdditiveSprites.append(SpriteInstance(
                PositionSize: SIMD4(Item.Position, Looks.BlockSize * 0.6 * Item.Size * Swell),
                Color: SIMD4(SIMD3(Color.x, Color.y, Color.z).Linear, Color.w),
                Params: [SpriteFalloff.Flame.rawValue, 0, 0, 0]))
        }
    }
}
