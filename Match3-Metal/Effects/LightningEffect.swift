//
//  LightningEffect.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// Electric arcs between a set of points: a jagged, crackling network of bolts that re-jitter every frame, with a flash of blue
/// light, then fade. Each bolt is three ribbons turned to face the camera - a wide faint glow, a faint yellow outline, and a thin
/// bright core. On the cube they are depth-tested, so the blocks hide the bolts on the far side.
final class LightningEffect {
    private static let Duration: Float = 0.17
    private static let FadeTime: Float = 0.07
    private static let Roughness: Float = 0.22
    private static let GlowWidth: Float = 0.6
    private static let OutlineWidth: Float = 0.26
    private static let CoreWidth: Float = 0.11
    private static let BranchChance: Float = 0.85
    private static let BranchLength: Float = 0.4
    private static let FlashEnergy: Float = 5
    private static let FlashRange: Float = 9
    private static let CoreBrightness: Float = 4
    private static let OutlineColor = SIMD3<Float>(1, 0.85, 0.2)
    private static let OutlineOpacity: Float = 0.75
    private static let CoreTint = SIMD3<Float>(1, 0.96, 0.7)
    private static let StubsPerPoint = 2
    private static let StubLength: ClosedRange<Float> = 0.6...1.3

    private let Points: [SIMD3<Float>]
    private let Bolts: [(SIMD3<Float>, SIMD3<Float>)]
    /// sRGB.
    private let BaseColor: SIMD3<Float>
    private let DepthTest: Bool
    private var Age: Float = 0

    /// Nil for fewer than two points.
    ///
    /// - Parameters:
    ///   - Points: The points the bolts join, in world space.
    ///   - Tint: The bolts' color.
    ///   - DepthTest: Whether they hide behind solid things.
    init?(Points: [SIMD3<Float>], Tint: SIMD3<Float>, DepthTest: Bool = false) {
        guard Points.count >= 2 else { return nil }
        self.Points = Points
        BaseColor = Tint
        self.DepthTest = DepthTest
        Bolts = Self.JoinPoints(Points)
    }

    /// Whether the bolts have finished fading.
    var IsFinished: Bool { Age > Self.Duration + Self.FadeTime }

    /// Ages the bolts and redraws their jagged paths.
    ///
    /// - Parameter Delta: Seconds since the last step.
    func Advance(_ Delta: Float) {
        Age += Delta
    }

    /// A network joining every point: each new bolt connects the nearest point not yet joined to the ones that are, plus a couple
    /// of extra random links.
    ///
    /// - Parameter Points: The points to join.
    private static func JoinPoints(_ Points: [SIMD3<Float>]) -> [(SIMD3<Float>, SIMD3<Float>)] {
        var Links: [(SIMD3<Float>, SIMD3<Float>)] = []
        var Joined = [Points[0]]
        var Remaining = Array(Points.dropFirst())
        while !Remaining.isEmpty {
            var Best = (Index: 0, Anchor: Joined[0], Distance: Float.infinity)
            for (Index, Point) in Remaining.enumerated() {
                for Anchor in Joined {
                    let Distance = simd_distance_squared(Anchor, Point)
                    if Distance < Best.Distance { Best = (Index, Anchor, Distance) }
                }
            }
            let Next = Remaining.remove(at: Best.Index)
            Links.append((Best.Anchor, Next))
            Joined.append(Next)
        }
        for _ in 0..<min(4, Points.count / 2) {
            let A = Points.randomElement() ?? Points[0]
            let B = Points.randomElement() ?? Points[0]
            if simd_distance(A, B) > 0.5 { Links.append((A, B)) }
        }
        return Links
    }

    /// Adds the bolts and their glow to `List`.
    ///
    /// - Parameters:
    ///   - Camera: The camera's position.
    ///   - List: The render list to add to.
    func Draw(Camera: SIMD3<Float>, Into List: inout RenderList) {
        let Strength = min(max((Self.Duration + Self.FadeTime - Age) / Self.FadeTime, 0), 1)
        guard Strength > 0 else { return }
        var Paths: [(Path: [SIMD3<Float>], Width: Float)] = []
        for (From, To) in Bolts {
            let Path = RibbonBatch.JaggedPath(From, To, Spread: Self.Roughness)
            Paths.append((Path, 1))
            if Float.random(in: 0..<1) < Self.BranchChance {
                let Start = Path[Int.random(in: 4...(Path.count - 5))]
                let Away = SIMD3<Float>.RandomDirection() * simd_distance(From, To) * Self.BranchLength
                Paths.append((RibbonBatch.JaggedPath(Start, Start + Away, Spread: Self.Roughness * 1.4), 0.55))
            }
        }
        for Point in Points {
            for _ in 0..<Self.StubsPerPoint {
                let Out = SIMD3<Float>.RandomDirection() * Float.random(in: Self.StubLength)
                Paths.append((RibbonBatch.JaggedPath(Point, Point + Out, Spread: 0.3), 0.5))
            }
        }
        let Layers: [(Color: SIMD4<Float>, Width: Float)] = [
            (SIMD4(BaseColor.Linear, 0.4 * Strength), Self.GlowWidth),
            (SIMD4(Self.OutlineColor.Linear, Self.OutlineOpacity * Strength), Self.OutlineWidth),
            (SIMD4((Self.CoreTint * Self.CoreBrightness).Linear, Strength), Self.CoreWidth),
        ]
        for Layer in Layers {
            var Batch = RibbonBatch(Additive: true, DepthTest: DepthTest)
            for Item in Paths {
                Batch.AddRibbon(Item.Path, Width: Layer.Width * Item.Width, Camera: Camera, Color: Layer.Color)
            }
            List.Ribbons.append(Batch)
        }
        let Center = Points.reduce(SIMD3<Float>.zero, +) / Float(Points.count)
        let Light = BaseColor.Mixed([0.5, 0.7, 1], 0.5).Linear
        let Energy = Self.FlashEnergy * Strength * Float.random(in: 0.6...1)
        List.Lights.append(PointLight(PositionRange: SIMD4(Center, Self.FlashRange), Color: SIMD4(Light * Energy, 0)))
    }
}
