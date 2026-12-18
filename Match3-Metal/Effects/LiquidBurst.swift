//
//  LiquidBurst.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/18/26.
//

import simd

/// The "Liquid" removal effect: each removed piece runs out of its cell as one unbroken stream of liquid of its own color. The stream
/// falls under gravity and runs over and around whatever pieces are in its way, down to the floor, where it spreads into a flat,
/// glossy puddle that stays a while and then fades. A stream's whole path is worked out when the burst begins, so drawing needs only
/// the time.
final class LiquidBurst {
    private static let Gravity: Float = 24
    /// Seconds (at Removal Speed 1) the piece takes to run out.
    static let SourceTime: Float = 0.55
    /// The longest a stream is followed, in seconds.
    private static let LongestFall: Float = 3
    /// The steps the fall is worked out in.
    private static let Step: Float = 1.0 / 50
    /// How far a stream's middle stays off what it runs over.
    private static let StreamClearance: Float = 0.15
    /// The slowing of a stream where it runs along a surface, as a share each second.
    private static let SurfaceDrag: Float = 1
    /// More pieces than this and the streams fall straight, without working out what they run over.
    private static let MostChecked = 30
    private static let PuddleRadius: ClosedRange<Float> = 0.7...1.1
    /// How deep a puddle is at its middle, when it has spread out.
    private static let PuddleDepth: Float = 0.03
    /// Seconds a puddle takes to spread after the stream reaches it, besides the time the stream keeps feeding it.
    private static let SpreadTime: Float = 0.3
    private static let HoldTime: Float = 1.2
    private static let FadeTime: Float = 1.2
    /// How many directions around a puddle's edge are given a reach.
    private static let EdgePoints = 40
    private static let StreamSurface = SIMD4<Float>(0.08, 0, 1, 0.9)
    private static let PuddleSurface = SIMD4<Float>(0.03, 0, 1, 1)
    private static let MeshRadius = Looks.BlockSize / 2

    /// A place on a stream's path.
    struct Sample {
        /// Where the stream's middle is.
        let Position: SIMD3<Float>
        /// How fast it is moving.
        let Speed: Float
        /// When the front of the stream gets here, in seconds after it leaves.
        let Time: Float
    }

    /// One piece's stream and puddle.
    private struct Stream {
        /// Where the piece stood.
        let Source: SIMD3<Float>
        /// The path from the piece to the floor.
        let Path: [Sample]
        /// How far the puddle spreads, in each direction around it.
        let Edge: [Float]
        /// Its color (sRGB).
        let Color: SIMD3<Float>
        /// A little height, so that puddles of the same color lying over each other do not flicker.
        let Lift: Float
        /// When the front of the stream reaches the floor.
        var Landing: Float { Path.last?.Time ?? 0 }
        /// Where it lands.
        var Spot: SIMD3<Float> { Path.last?.Position ?? Source }
    }

    /// Seconds the burst lasts, on the clock of the screen.
    let Life: Float
    /// Seconds since it began, on the clock of the screen.
    var Age: Float = 0
    /// How much faster than normal the burst plays.
    private let Speed: Float
    private var Streams: [Stream] = []

    /// The path of every stream, for checking where they run.
    var Paths: [[Sample]] { Streams.map(\.Path) }

    /// `Pieces` are where each piece stood, its color (sRGB) and the way out of its face. `Surface` says how far a ball at a point
    /// in the world is inside something solid, if it is.
    ///
    /// - Parameters:
    ///   - Pieces: The position, color and way out of each piece.
    ///   - RemovalSpeed: A multiplier for how fast removed pieces leave.
    ///   - Surface: Finds the solid thing a ball overlaps, given its center and radius.
    init?(Pieces: [(Position: SIMD3<Float>, Color: SIMD3<Float>, Out: SIMD3<Float>)], RemovalSpeed: Float,
          Surface: ((SIMD3<Float>, Float) -> Contact?)? = nil) {
        if Pieces.isEmpty { return nil }
        Speed = max(RemovalSpeed, 0.1)
        let Checked = Pieces.count <= Self.MostChecked ? Surface : nil
        var Last: Float = 0
        for (Index, Piece) in Pieces.enumerated() {
            let Out = simd_length(Piece.Out) > 0.001 ? simd_normalize(Piece.Out) : SIMD3<Float>(0, 0, 1)
            let Path = Self.Fall(From: Piece.Position, Out: Out, Surface: Checked)
            Streams.append(Stream(Source: Piece.Position, Path: Path, Edge: Self.RandomEdge(Float.random(in: Self.PuddleRadius)),
                                  Color: Piece.Color, Lift: Float(Index % 16) * 0.0006))
            Last = max(Last, Path.last?.Time ?? 0)
        }
        Life = (Last + Self.SourceTime + Self.SpreadTime + Self.HoldTime + Self.FadeTime) / Speed
    }

    /// Works out the path of liquid let go in a cell: it runs out of the face, falls, and runs over and around whatever it meets.
    ///
    /// - Parameters:
    ///   - From: The middle of the piece's cell.
    ///   - Out: The way out of the piece's face.
    ///   - Surface: Finds the solid thing a ball overlaps, or nil to fall clear.
    private static func Fall(From Start: SIMD3<Float>, Out: SIMD3<Float>, Surface: ((SIMD3<Float>, Float) -> Contact?)?) -> [Sample] {
        let Radius = StreamClearance
        var Position = Start
        // Enough sideways speed to get off the top of the piece below and over its edge.
        var Velocity = Out * Float.random(in: 1.6...2.2) + SIMD3<Float>.RandomIn(-0.3...0.3)
        var Time: Float = 0
        var Path = [Sample(Position: Position, Speed: simd_length(Velocity), Time: 0)]
        while Time < LongestFall {
            Velocity.y -= Gravity * Step
            Position += Velocity * Step
            Time += Step
            if let Hit = Surface?(Position, Radius) {
                Position += Hit.Normal * Hit.Depth
                // What runs against a surface loses the speed into it, and some along it.
                let Into = simd_dot(Velocity, Hit.Normal)
                if Into < 0 { Velocity -= Hit.Normal * Into }
                Velocity *= 1 - SurfaceDrag * Step
            }
            if Position.y <= Radius {
                // Where the liquid is at the floor, between this step and the last.
                let Before = Path[Path.count - 1]
                let Share = (Before.Position.y - Radius) / max(Before.Position.y - Position.y, 0.0001)
                let Spot = SIMD3<Float>(simd_mix(Before.Position.x, Position.x, min(max(Share, 0), 1)), Radius,
                                        simd_mix(Before.Position.z, Position.z, min(max(Share, 0), 1)))
                Path.append(Sample(Position: Spot, Speed: simd_length(Velocity), Time: Before.Time + Step * min(max(Share, 0), 1)))
                return Path
            }
            Path.append(Sample(Position: Position, Speed: simd_length(Velocity), Time: Time))
        }
        // Held up for good (resting on something): let it drop from where it is.
        let Above = max(Position.y - Radius, 0)
        let Drop = (Velocity.y + (Velocity.y * Velocity.y + 2 * Gravity * Above).squareRoot()) / Gravity
        Path.append(Sample(Position: [Position.x, Radius, Position.z], Speed: abs(Velocity.y) + Gravity * Drop, Time: Time + Drop))
        return Path
    }

    /// How far out an uneven puddle reaches in each direction: a circle with a few slow wobbles, so the edge is smooth but not round.
    ///
    /// - Parameter Radius: The average radius.
    private static func RandomEdge(_ Radius: Float) -> [Float] {
        let Waves = (2...4).map { Order in
            (Order: Float(Order), Strength: Float.random(in: 0.04...0.16) / Float(Order - 1), Phase: Float.random(in: 0...(2 * .pi)))
        }
        let Stretch = Float.random(in: 0...(2 * .pi))
        return (0..<EdgePoints).map { Index in
            let Angle = 2 * Float.pi * Float(Index) / Float(EdgePoints)
            var Reach: Float = 1 + 0.12 * cos(Angle - Stretch)
            for Wave in Waves {
                Reach += Wave.Strength * cos(Wave.Order * Angle + Wave.Phase)
            }
            return Radius * Reach
        }
    }

    /// The radius of the stream where it is going `Speed`: thick when slow, thin when fast, as a steady flow of one piece's worth of
    /// liquid is.
    ///
    /// - Parameter Speed: How fast the liquid is moving.
    static func StreamRadius(_ Speed: Float) -> Float {
        min(max((0.2 / max(Speed, 0.6)).squareRoot(), 0.06), 0.2)
    }

    /// Where the front of a stream is after `Time`, along its path.
    ///
    /// - Parameters:
    ///   - Path: The path.
    ///   - Time: Seconds since the front left.
    private static func Point(_ Path: [Sample], At Time: Float) -> Sample {
        guard let Last = Path.last, let First = Path.first else { return Sample(Position: .zero, Speed: 0, Time: 0) }
        if Time <= First.Time { return First }
        if Time >= Last.Time { return Last }
        var Index = 1
        while Path[Index].Time < Time { Index += 1 }
        let Before = Path[Index - 1]
        let After = Path[Index]
        let Share = (Time - Before.Time) / max(After.Time - Before.Time, 0.0001)
        return Sample(Position: simd_mix(Before.Position, After.Position, SIMD3(repeating: Share)),
                      Speed: simd_mix(Before.Speed, After.Speed, Share), Time: Time)
    }

    /// The stream between its tail and its front, as one tube.
    ///
    /// - Parameters:
    ///   - Item: The stream.
    ///   - Tail: Seconds on its path at which the stream ends behind.
    ///   - Front: Seconds on its path at which the stream ends ahead.
    private func StreamMesh(_ Item: Stream, Tail: Float, Front: Float) -> MeshBuilder {
        var Points: [Sample] = [Self.Point(Item.Path, At: Tail)]
        Points += Item.Path.filter { $0.Time > Tail + 0.001 && $0.Time < Front - 0.001 }
        Points.append(Self.Point(Item.Path, At: Front))
        var Builder = MeshBuilder()
        // Once it has let go of the piece, the tail thins away.
        let Thin: (Float) -> Float = { Time in
            Tail > 0 ? 0.35 + 0.65 * min((Time - Tail) / 0.15, 1) : 1
        }
        Builder.AddTube(Path: Points.map(\.Position), Radii: Points.map { Self.StreamRadius($0.Speed) * Thin($0.Time) })
        return Builder
    }

    /// How much of a puddle there is, and how see-through, `Since` seconds after the stream reached it.
    ///
    /// - Parameter Since: Seconds since the front of the stream reached the floor.
    static func PuddleState(_ Since: Float) -> (Spread: Float, Opacity: Float) {
        let Growing = min(max(Since / (SourceTime + SpreadTime), 0), 1)
        let Fading = (Since - SourceTime - SpreadTime - HoldTime) / FadeTime
        return (1 - (1 - Growing) * (1 - Growing), 1 - min(max(Fading, 0), 1))
    }

    /// Adds the melting pieces, the streams and the puddles to `List`.
    ///
    /// - Parameter List: The render list to add to.
    func Draw(Into List: inout RenderList) {
        let Time = Age * Speed
        for Item in Streams {
            if Time < Self.SourceTime {
                // The piece sags and shrinks as it runs out.
                let Melt = Time / Self.SourceTime
                let Radius = Self.MeshRadius * (1 - Melt * Melt)
                let Model = simd_float4x4(Translation: Item.Source - [0, Melt * 0.3, 0]) * simd_float4x4(Scale: SIMD3(1, 1 - 0.3 * Melt, 1) * Radius / Self.MeshRadius)
                List.AddOpaque(.Sphere, MeshInstance(Model: Model, Color: SIMD4(Item.Color.Linear, 1), Surface: Self.StreamSurface))
            }
            let Front = min(Time, Item.Landing)
            let Tail = min(max(Time - Self.SourceTime, 0), Item.Landing)
            if Front - Tail > 0.005 && Time > 0.01 {
                let Built = StreamMesh(Item, Tail: Tail, Front: Front)
                List.Surfaces.append(SurfaceMesh(Vertices: Built.Vertices, Indices: Built.Indices,
                                                 Instance: MeshInstance(Model: .Identity, Color: SIMD4(Item.Color.Linear, 1),
                                                                        Surface: Self.StreamSurface)))
            }
            let Since = Time - Item.Landing
            if Since > 0 {
                let State = Self.PuddleState(Since)
                if State.Opacity <= 0.01 || State.Spread <= 0.001 { continue }
                // It thins and shrinks a little as it fades.
                let Gone = 1 - State.Opacity
                let Reach = State.Spread * (1 - 0.1 * Gone)
                var Builder = MeshBuilder()
                Builder.AddPuddle(Outline: Item.Edge.map { $0 * Reach }, Thickness: Self.PuddleDepth * (0.4 + 0.6 * State.Spread) * (1 - 0.6 * Gone))
                var Corners = Builder.Vertices
                let Spot = Item.Spot
                for Index in Corners.indices {
                    Corners[Index].Position += SIMD4(Spot.x, Item.Lift, Spot.z, 0)
                }
                List.Surfaces.append(SurfaceMesh(Vertices: Corners, Indices: Builder.Indices,
                                                 Instance: MeshInstance(Model: .Identity, Color: SIMD4(Item.Color.Linear, State.Opacity),
                                                                        Surface: Self.PuddleSurface),
                                                 Fading: State.Opacity < 1, CastsShadow: false))
            }
        }
    }
}
