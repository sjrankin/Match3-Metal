//
//  PuddlingBurst.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/18/26.
//

import simd

/// The "Puddling" removal effect: each removed piece turns into a glossy blob of its own color that runs apart into drops. The drops
/// fall to the floor and spread into puddles, which stay a moment and then fade away. Every drop's flight is worked out when the
/// burst begins, so drawing needs only the time.
final class PuddlingBurst {
    /// How many drops each piece makes; fewer when a big group is removed.
    private static let DropsPerPiece = 6
    private static let MinDropsPerPiece = 3
    private static let FullDensityPieces = 6
    private static let DropRadius: ClosedRange<Float> = 0.14...0.24
    private static let PuddleRadius: ClosedRange<Float> = 0.35...0.7
    /// How high a puddle stands, at the middle.
    private static let PuddleHeight: Float = 0.04
    private static let Gravity: Float = 24
    /// Seconds (at Removal Speed 1) for the piece to melt away into drops.
    private static let MeltTime: Float = 0.35
    /// Seconds for a landed drop to spread out.
    private static let SpreadTime: Float = 0.3
    /// Seconds a puddle stays whole before it begins to fade.
    private static let HoldTime: Float = 1
    /// Seconds a puddle takes to fade.
    private static let FadeTime: Float = 1
    /// A falling drop is a little longer than it is wide.
    private static let Stretch: Float = 1.25
    /// The shine of the liquid: roughness, metallic, specular, clear coat.
    private static let Surface = SIMD4<Float>(0.08, 0, 1, 0.9)
    /// The radius of the mesh every part is made from.
    private static let MeshRadius = Looks.BlockSize / 2

    /// One drop: where it flies from and to, and the puddle it leaves.
    private struct Drop {
        /// Where it leaves the piece.
        let Start: SIMD3<Float>
        /// Its velocity as it leaves.
        let Velocity: SIMD3<Float>
        /// Its radius in the air.
        let Radius: Float
        /// When it reaches the floor, in seconds after the burst began.
        let Landing: Float
        /// The radius its puddle spreads to.
        let PuddleRadius: Float
        /// Its color (sRGB).
        let Color: SIMD3<Float>
    }

    /// A removed piece's melting body.
    private struct Blob {
        /// Where the piece stood.
        let Position: SIMD3<Float>
        /// Its color (sRGB).
        let Color: SIMD3<Float>
    }

    /// Seconds the burst lasts, on the clock of the screen.
    let Life: Float
    /// Seconds since it began, on the clock of the screen.
    var Age: Float = 0
    /// How much faster than normal the burst plays.
    private let Speed: Float
    private var Drops: [Drop] = []
    private var Blobs: [Blob] = []

    /// How many drops each piece of a group of `Pieces` makes: fewer for a big group.
    ///
    /// - Parameter Pieces: How many pieces are being removed.
    static func DropsFor(_ Pieces: Int) -> Int {
        min(max(DropsPerPiece - max(Pieces - FullDensityPieces, 0) / 6, MinDropsPerPiece), DropsPerPiece)
    }

    /// How many drops the burst holds.
    var DropCount: Int { Drops.count }

    /// `Pieces` are where each piece stood, its color (sRGB) and the way out of its face.
    ///
    /// - Parameters:
    ///   - Pieces: The position, color and way out of each piece.
    ///   - RemovalSpeed: A multiplier for how fast removed pieces leave.
    init?(Pieces: [(Position: SIMD3<Float>, Color: SIMD3<Float>, Out: SIMD3<Float>)], RemovalSpeed: Float) {
        if Pieces.isEmpty { return nil }
        Speed = max(RemovalSpeed, 0.1)
        let Each = Self.DropsFor(Pieces.count)
        var Last: Float = 0
        for Piece in Pieces {
            Blobs.append(Blob(Position: Piece.Position, Color: Piece.Color))
            let Out = simd_length(Piece.Out) > 0.001 ? simd_normalize(Piece.Out) : SIMD3<Float>(0, 0, 1)
            for _ in 0..<Each {
                let Radius = Float.random(in: Self.DropRadius)
                // Out of the piece's face, so the drops clear the pieces below, and a little up and sideways.
                let Start = Piece.Position + Out * 0.5 + SIMD3<Float>.RandomIn(-0.25...0.25)
                var Sideways = SIMD3<Float>.RandomIn(-1.5...1.5)
                Sideways -= Out * simd_dot(Sideways, Out)
                var Velocity = Out * Float.random(in: 1.5...3.5) + Sideways
                Velocity.y += Float.random(in: 0...2)
                // The time to fall to where the drop's lowest point touches the floor.
                let Above = max(Start.y - Radius, 0)
                let Landing = (Velocity.y + (Velocity.y * Velocity.y + 2 * Self.Gravity * Above).squareRoot()) / Self.Gravity
                let Size = Float.random(in: Self.PuddleRadius)
                Drops.append(Drop(Start: Start, Velocity: Velocity, Radius: Radius, Landing: Landing, PuddleRadius: Size,
                                  Color: Piece.Color))
                Last = max(Last, Landing)
            }
        }
        Life = (Last + Self.SpreadTime + Self.HoldTime + Self.FadeTime) / Speed
    }

    /// How opaque a puddle is `Time` seconds after it landed.
    ///
    /// - Parameter Time: Seconds since the drop reached the floor, on the burst's own clock.
    static func PuddleOpacity(_ Time: Float) -> Float {
        let Fading = (Time - SpreadTime - HoldTime) / FadeTime
        return 1 - min(max(Fading, 0), 1)
    }

    /// Adds one part of the liquid: a ball squashed or stretched to fit.
    ///
    /// - Parameters:
    ///   - Position: Where its middle is.
    ///   - Size: Its width, height and depth.
    ///   - Color: Its color (sRGB).
    ///   - Opacity: How opaque it is.
    ///   - List: The render list to add to.
    private func Add(_ Position: SIMD3<Float>, Size: SIMD3<Float>, Color: SIMD3<Float>, Opacity: Float, Into List: inout RenderList) {
        let Model = simd_float4x4(Translation: Position) * simd_float4x4(Scale: Size / Self.MeshRadius)
        var Material = Self.Surface
        if Opacity < 1 { Material.w = 0 }
        let Instance = MeshInstance(Model: Model, Color: SIMD4(Color.Linear, Opacity), Surface: Material)
        if Opacity < 1 {
            List.Transparent.append((.Sphere, Instance, false, 1))
        } else {
            List.AddOpaque(.Sphere, Instance)
        }
    }

    /// Adds the melting pieces, the drops and the puddles to `List`.
    ///
    /// - Parameter List: The render list to add to.
    func Draw(Into List: inout RenderList) {
        let Time = Age * Speed
        if Time < Self.MeltTime {
            // The piece sags and shrinks as its drops leave.
            let Melt = Time / Self.MeltTime
            for Item in Blobs {
                let Radius = Self.MeshRadius * (1 - Melt * Melt)
                Add(Item.Position - [0, Melt * 0.3, 0], Size: SIMD3(repeating: Radius) * [1, 1 - 0.3 * Melt, 1], Color: Item.Color,
                    Opacity: 1, Into: &List)
            }
        }
        for Item in Drops {
            if Time < Item.Landing {
                let Position = Item.Start + Item.Velocity * Time - [0, Self.Gravity * Time * Time / 2, 0]
                // A drop grows out of the melting piece, so it is small at first.
                let Grown = min(Time / Self.MeltTime, 1)
                let Radius = Item.Radius * Grown
                if Radius > 0.01 {
                    Add(Position, Size: [Radius, Radius * Self.Stretch, Radius], Color: Item.Color, Opacity: 1, Into: &List)
                }
                continue
            }
            let Since = Time - Item.Landing
            let Opacity = Self.PuddleOpacity(Since)
            if Opacity <= 0.01 { continue }
            let Spread = min(Since / Self.SpreadTime, 1)
            let Width = Item.PuddleRadius * (1 - (1 - Spread) * (1 - Spread))
            let Spot = Item.Start + Item.Velocity * Item.Landing
            Add([Spot.x, 0, Spot.z], Size: [max(Width, 0.001), Self.PuddleHeight, max(Width, 0.001)], Color: Item.Color,
                Opacity: Opacity, Into: &List)
        }
    }
}
