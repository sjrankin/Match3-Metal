//
//  FlyerSystem.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The pieces taken off a board. A removed piece pops out of the board's front face, falls under gravity to the floor, bounces off the
/// board and the other fallen pieces, and fades. It lives in the world, so it does not turn with the board once it has left.
final class FlyerSystem {
    private static let MaxFlyers = 24
    private static let MaxFragments = 900
    /// The most shards a whole-board explosion makes in all.
    private static let ShardBudget = 800
    /// The most small copies a whole board breaks into in all.
    private static let MiniMeBudget = 700
    /// How much faster the small copies leave in a game over than when one piece is removed.
    private static let BlowApartSpeedFactor: Float = 1.5
    /// How many fragments a popped piece breaks into.
    static let FragmentsPerPiece = 10...14
    /// How many shards a shattered piece breaks into.
    static let ShardsPerPiece = 14...20
    private static let FragmentScale: Float = 0.34
    private static let ShardSize: ClosedRange<Float> = 0.24...0.4
    private static let ExplodeSpeedFactor: Float = 2.5
    private static let MiniMeSpeed: ClosedRange<Float> = (9 * 1.0724)...(18 * 1.0724)
    /// The share of its speed a superball keeps at each bounce: all of it.
    static let SuperballBounce: Float = 1
    /// Seconds a superball bounces before it fades.
    private static let SuperballLife: Float = 9
    /// How much faster than a Mini Me fragment a superball leaves.
    private static let SuperballSpeedFactor: Float = 1.7
    /// How much lighter gravity is for a superball, so it climbs higher and stays up longer.
    private static let SuperballGravityFactor: Float = 0.6
    /// A flying piece ignores the board for this long after it pops out.
    private static let LaunchClearTime: Float = 0.25
    /// The longest a refill waits for removed pieces to clear, in seconds.
    static let VacateTimeout: Float = 2
    /// The same wait while the whole board is exploding.
    static let ExplodeVacateTimeout: Float = 0.35
    /// Seconds a piece takes to fade away.
    static let FadeDuration: Float = 0.5
    private static let MaxAge: Float = 4
    private static let RestAge: Float = 1.2
    private static let RemovalGravity: Float = 2.5
    private static let ContactAngularDamping: Float = 14
    private static let Step: Float = 1.0 / 120
    /// The most steps one frame may take. A slow frame then plays a little slow instead of taking ever longer.
    private static let MaxStepsPerFrame: Float = 4
    /// How many steps a body must lie still on the floor before it is left alone.
    private static let SleepSteps = 30

    /// The shared piece shapes and colors.
    let Styles: Looks
    /// How fast removed pieces leave, as a multiple of the base launch speed.
    var RemovalSpeed: Float = 1
    /// Where the camera is, which flying pieces bounce off; nil for no camera.
    var Eye: SIMD3<Float>?
    /// Where the camera was on the last advance.
    private var LastEye: SIMD3<Float>?
    /// How fast the camera is moving.
    private var EyeVelocity = SIMD3<Float>.zero
    /// A camera that moves faster than this has jumped, not flown.
    private static let FastestCamera: Float = 60
    /// The bodies in flight.
    private(set) var Flyers: [FlyingBody] = []
    private var SeenEpoch = 0
    /// The puffs of smoke in the air.
    var SmokeBursts: [SmokeBurst] = []
    /// The splashes of liquid on their way down or spread out on the floor.
    var PuddlingBursts: [PuddlingBurst] = []
    /// The streams of liquid falling, and the puddles they leave.
    var LiquidBursts: [LiquidBurst] = []
    /// Time not yet simulated.
    private var Accumulated: Float = 0

    /// An empty system drawing with `Styles`.
    ///
    /// - Parameter Styles: The piece shapes and colors.
    init(Styles: Looks) {
        self.Styles = Styles
    }

    /// Whether nothing is in flight.
    var IsEmpty: Bool { Flyers.isEmpty }

    /// Forgets every flyer and puff of smoke.
    func Reset() {
        Flyers.removeAll()
        SmokeBursts.removeAll()
        PuddlingBursts.removeAll()
        LiquidBursts.removeAll()
        Accumulated = 0
    }

    /// A body for one piece, or part of one, of group `Kind`.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - Position: Where the body starts, in world space.
    private func NewBody(Kind: Int, At Position: SIMD3<Float>) -> FlyingBody {
        var Body = FlyingBody(Position: Position)
        Body.Kind = Kind
        Body.Shape = Styles.CurrentShape
        Body.Home = Position
        // Launch speed times S needs gravity times S squared for the same arc, just played faster (or slower).
        Body.GravityScale = RemovalSpeed * RemovalSpeed * Self.RemovalGravity
        return Body
    }

    /// Pops a piece of color `Kind` out from `From` (world space): `Basis` carries the pop, given in the board's own axes (x
    /// sideways, y up, z out of the face), into the world.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - From: Where the piece was, in world space.
    ///   - Basis: The launch directions: its Z axis is the way out.
    func Launch(Kind: Int, From: SIMD3<Float>, Basis: simd_float3x3) {
        if Flyers.count >= Self.MaxFlyers { return }
        var Body = NewBody(Kind: Kind, At: From)
        Body.SetCollider(Body.Shape, Factor: 1)
        Body.StopsSpinning = Body.Shape.IsCubeLike
        let Pop = SIMD3<Float>(.random(in: -1...1), .random(in: 2...6), .random(in: 8...13))
        Body.Velocity = Basis * Pop * RemovalSpeed
        Body.Spin = .RandomIn(-6...6)
        Body.Position -= Body.VisualOffset
        Flyers.append(Body)
    }

    /// Breaks a removed piece into small copies of itself that fly off at high speed in every direction.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - From: Where the piece was, in world space.
    ///   - Count: How many small copies to make.
    ///   - SpeedFactor: A multiplier on how fast they fly.
    ///   - Unlimited: Whether to ignore the limit on how many there may be.
    func MiniMe(Kind: Int, From: SIMD3<Float>, Count: Int, SpeedFactor: Float = 1, Unlimited: Bool = false) {
        if !Unlimited && Flyers.count >= Self.MaxFragments { return }
        for _ in 0..<Count {
            var Body = NewBody(Kind: Kind, At: From)
            Body.InverseMass = 5
            Body.SetCollider(Body.Shape, Factor: Self.FragmentScale)
            Body.Scale = Self.FragmentScale
            Body.AngularDamping = 1
            Body.CollidesBoard = true
            Body.Position = From + .RandomIn(-0.25...0.25)
            Body.Velocity = .RandomDirection() * Float.random(in: Self.MiniMeSpeed) * SpeedFactor * RemovalSpeed
            Body.Spin = .RandomIn(-14...14)
            Flyers.append(Body)
        }
    }

    /// Breaks a removed piece into small copies of itself that fly off like those of Mini Me, but are superballs: each bounces off
    /// everything it hits with almost all of its speed, and goes on bouncing for a long time.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - From: Where the piece was, in world space.
    ///   - Count: How many small copies to make.
    func Superball(Kind: Int, From: SIMD3<Float>, Count: Int) {
        if Flyers.count >= Self.MaxFragments { return }
        for _ in 0..<Count {
            var Body = NewBody(Kind: Kind, At: From)
            Body.InverseMass = 5
            Body.SetCollider(Body.Shape, Factor: Self.FragmentScale)
            Body.Scale = Self.FragmentScale
            Body.AngularDamping = 0.3
            Body.LinearDamping = 0
            Body.Bounce = Self.SuperballBounce
            Body.BounceThreshold = 0.3
            Body.Friction = 0.15
            Body.MaxAge = Self.SuperballLife
            Body.CollidesBoard = true
            Body.Position = From + .RandomIn(-0.25...0.25)
            Body.Velocity = .RandomDirection() * Float.random(in: Self.MiniMeSpeed) * Self.SuperballSpeedFactor * RemovalSpeed
            Body.GravityScale *= Self.SuperballGravityFactor
            Body.Spin = .RandomIn(-14...14)
            Flyers.append(Body)
        }
    }

    /// Shatters a removed piece into thin flat shards, some square and some triangular.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - From: Where the piece was, in world space.
    ///   - Count: How many shards to make.
    func Explode(Kind: Int, From: SIMD3<Float>, Count: Int) {
        if Flyers.count >= Self.MaxFragments { return }
        for _ in 0..<Count {
            let Size = Float.random(in: Self.ShardSize)
            var Body = NewBody(Kind: Kind, At: From + .RandomIn(-0.3...0.3))
            Body.Home = From
            Body.InverseMass = 20
            Body.InverseInertia = 6 / (Size * Size) * 20
            Body.Scale = Size
            Body.Shard = Bool.random() ? .ShardSquare : .ShardTriangle
            let Half = Size / 2
            Body.Points = [[-Half, -Half, 0], [Half, -Half, 0], [Half, Half, 0], [-Half, Half, 0]]
            Body.PointRadius = 0.02
            Body.BallRadius = 0
            Body.AngularDamping = 0.4
            Body.CollidesBoard = true
            Body.Velocity = .RandomDirection() * Float.random(in: Self.MiniMeSpeed) * Self.ExplodeSpeedFactor * RemovalSpeed
            Body.Spin = .RandomIn(-30...30)
            Flyers.append(Body)
        }
    }

    /// Blows a whole board apart the way a game over is set to.
    ///
    /// - Parameters:
    ///   - Entries: The color group and world position of each piece.
    ///   - Effect: How the board is to be blown apart.
    func BlowApart(_ Entries: [(Kind: Int, Position: SIMD3<Float>)], Effect: GameOverEffect) {
        switch Effect {
        case .Explosion: ExplodeAll(Entries)
        case .MiniMeExplosion: MiniMeAll(Entries)
        }
    }

    /// Breaks every piece of a board into small copies of itself that fly away at once. Pieces already removed and still flying
    /// are broken up too, where they are; the small ones already flying are left to finish.
    ///
    /// - Parameter Entries: The color group and world position of each piece.
    func MiniMeAll(_ Entries: [(Kind: Int, Position: SIMD3<Float>)]) {
        var All = Entries
        for Body in Flyers where Body.Shard == nil && Body.Scale >= 1 {
            All.append((Body.Kind, Body.Position))
        }
        Flyers.removeAll { $0.Shard == nil && $0.Scale >= 1 }
        let Each = min(max(Self.MiniMeBudget / max(All.count, 1), 1), Self.FragmentsPerPiece.upperBound)
        for Entry in All {
            MiniMe(Kind: Entry.Kind, From: Entry.Position, Count: Each, SpeedFactor: Self.BlowApartSpeedFactor, Unlimited: true)
        }
    }

    /// Shatters a whole board at once. Pieces already removed and still flying are shattered too, where they are.
    ///
    /// - Parameter Entries: The color group and world position of each piece.
    func ExplodeAll(_ Entries: [(Kind: Int, Position: SIMD3<Float>)]) {
        var All = Entries
        for Body in Flyers where Body.Shard == nil {
            All.append((Body.Kind, Body.Position))
        }
        Flyers.removeAll { $0.Shard == nil }
        let Each = min(max(Self.ShardBudget / max(All.count, 1), 1), Self.ShardsPerPiece.upperBound)
        for Entry in All {
            Explode(Kind: Entry.Kind, From: Entry.Position, Count: Each)
        }
    }

    /// Whether every flyer has left its cell: a full block away, fading, or past the timeout.
    var AllVacated: Bool {
        Flyers.allSatisfy { $0.Fading || simd_distance($0.Position, $0.Home) >= Looks.Pitch || $0.Age >= Self.VacateTimeout }
    }

    /// Moves every flyer on by `Delta` seconds, in fixed steps.
    ///
    /// - Parameters:
    ///   - Delta: Seconds since the last step.
    ///   - Board: The solid things to bounce off, if any.
    func Advance(_ Delta: Float, Board: StaticCollider?) {
        for Burst in SmokeBursts {
            Burst.Age += Delta
        }
        SmokeBursts.removeAll { $0.Age >= $0.Life }
        for Splash in PuddlingBursts {
            Splash.Age += Delta
        }
        PuddlingBursts.removeAll { $0.Age >= $0.Life }
        for Stream in LiquidBursts {
            Stream.Age += Delta
        }
        LiquidBursts.removeAll { $0.Age >= $0.Life }
        if let Eye, let LastEye, Delta > 0, simd_distance(Eye, LastEye) < Self.FastestCamera * Delta {
            EyeVelocity = (Eye - LastEye) / Delta
        } else {
            EyeVelocity = .zero
        }
        LastEye = Eye
        if Flyers.isEmpty {
            Accumulated = 0
            return
        }
        Board?.PrepareCollision()
        if let Board, Board.CollisionEpoch != SeenEpoch {
            SeenEpoch = Board.CollisionEpoch
            for Index in Flyers.indices {
                Flyers[Index].Asleep = false
                Flyers[Index].RestSteps = 0
            }
        }
        Accumulated = min(Accumulated + Delta, Self.Step * Self.MaxStepsPerFrame)
        while Accumulated >= Self.Step {
            Accumulated -= Self.Step
            Simulate(Self.Step, Board: Board)
        }
    }

    /// Moves every waking body one fixed step and settles its collisions.
    ///
    /// - Parameters:
    ///   - Delta: The length of the fixed step.
    ///   - Board: The solid things to bounce off, if any.
    private func Simulate(_ Delta: Float, Board: StaticCollider?) {
        for Index in Flyers.indices where !Flyers[Index].Asleep {
            Flyers[Index].Touching = false
            Flyers[Index].Integrate(Delta)
        }
        // Pieces push each other first, and the board has the last word: pressed by a heap, one must not end up inside it.
        CollidePairs()
        if let Eye {
            for Index in Flyers.indices {
                Flyers[Index].Strike(Camera: Eye, Moving: EyeVelocity)
            }
        }
        for Index in Flyers.indices where !Flyers[Index].Asleep {
            Flyers[Index].Collide(Board)
        }
        for Index in Flyers.indices.reversed() {
            var Body = Flyers[Index]
            // Timers run on the pieces' own clock.
            Body.Age += Delta * RemovalSpeed
            if Body.Age > Self.LaunchClearTime { Body.CollidesBoard = true }
            if Body.Touching {
                if Body.StopsSpinning { Body.AngularDamping = Self.ContactAngularDamping }
                // Settle: a resting piece must not creep or buzz.
                if simd_length_squared(Body.Velocity) < 0.25 { Body.Spin *= 0.97 }
            }
            if Body.Asleep, Board?.MovesNear(Body.Position, Margin: Body.BallRadius * 1.75) ?? false {
                Body.Asleep = false
                Body.RestSteps = 0
            }
            let AtRest = simd_length(Body.Velocity) < 0.3 && simd_length(Body.Spin) < 0.5
            if !Body.Asleep {
                Body.RestSteps = Body.Touching && AtRest ? Body.RestSteps + 1 : 0
                if Body.RestSteps >= Self.SleepSteps {
                    Body.Asleep = true
                    Body.Velocity = .zero
                    Body.Spin = .zero
                }
            }
            if !Body.Fading && ((Body.Age > Self.RestAge && AtRest) || Body.Age > Body.MaxAge) {
                Body.Fading = true
            }
            if Body.Fading { Body.FadeAge += Delta }
            if Body.FadeAge >= Self.FadeDuration || Body.Position.y < -20 {
                Flyers.remove(at: Index)
            } else {
                Flyers[Index] = Body
            }
        }
    }

    /// Whole pieces and fragments bump into each other as balls, found through a grid of one-cell buckets.
    private func CollidePairs() {
        var Buckets: [SIMD3<Int32>: [Int]] = [:]
        for Index in Flyers.indices where Flyers[Index].BallRadius > 0 {
            let Cell = SIMD3<Int32>(Flyers[Index].Position.rounded(.down))
            for X in -1...1 {
                for Y in -1...1 {
                    for Z in -1...1 {
                        for Other in Buckets[Cell &+ SIMD3(Int32(X), Int32(Y), Int32(Z))] ?? [] {
                            CollidePair(Index, Other)
                        }
                    }
                }
            }
            Buckets[Cell, default: []].append(Index)
        }
    }


    /// Bounces two overlapping flying bodies apart.
    ///
    /// - Parameters:
    ///   - A: The index of one body.
    ///   - B: The index of the other.
    private func CollidePair(_ A: Int, _ B: Int) {
        let Between = Flyers[A].Position - Flyers[B].Position
        let Reach = Flyers[A].BallRadius + Flyers[B].BallRadius
        let DistanceSquared = simd_length_squared(Between)
        guard DistanceSquared < Reach * Reach, DistanceSquared > 0.000001 else { return }
        if Flyers[A].Asleep && Flyers[B].Asleep { return }
        // Something hitting a body that lies still wakes it.
        if Flyers[A].Asleep && simd_length_squared(Flyers[B].Velocity) > 0.25 { Flyers[A].Asleep = false; Flyers[A].RestSteps = 0 }
        if Flyers[B].Asleep && simd_length_squared(Flyers[A].Velocity) > 0.25 { Flyers[B].Asleep = false; Flyers[B].RestSteps = 0 }
        let Distance = DistanceSquared.squareRoot()
        let Normal = Between / Distance
        // A body left asleep does not give way: pushed, it would stay wherever the push left it, which may be inside the board.
        let MassA = Flyers[A].Asleep ? 0 : Flyers[A].InverseMass
        let MassB = Flyers[B].Asleep ? 0 : Flyers[B].InverseMass
        let Share = MassA + MassB
        let Approach = simd_dot(Flyers[A].Velocity - Flyers[B].Velocity, Normal)
        if Approach < 0 {
            let Impulse = -1.15 * Approach / Share
            Flyers[A].Velocity += Normal * Impulse * MassA
            Flyers[B].Velocity -= Normal * Impulse * MassB
        }
        let Push = Normal * (Reach - Distance) * 0.5
        Flyers[A].Position += Push * (MassA / Share)
        Flyers[B].Position -= Push * (MassB / Share)
    }

    // MARK: Drawing

    /// Adds the flying bodies and smoke to `List`.
    ///
    /// - Parameter List: The render list to add to.
    func Draw(Into List: inout RenderList) {
        for Body in Flyers {
            let Progress = Body.FadeAge / Self.FadeDuration
            if let Shard = Body.Shard {
                var Material = Styles.Surface
                let Color = Styles.Shown[Body.Kind].Linear
                if Body.Fading {
                    Material.x = 1
                    Material.w = 0
                }
                let Instance = MeshInstance(Model: Body.Matrix, Color: SIMD4(Color, max(1 - Progress, 0)), Surface: Material)
                if Body.Fading {
                    List.Transparent.append((Shard, Instance, false, 1))
                } else {
                    List.Shards[Shard, default: []].append(Instance)
                }
                continue
            }
            var Fade: Looks.Fade?
            if Body.Fading {
                // The black edge fades quickly, and the shine goes early, so neither is left on a thinning piece.
                Fade = Looks.Fade(Body: max(1 - Progress, 0), Edge: max(1 - Progress / 0.3, 0), Shine: max(1 - Progress / 0.4, 0))
            }
            Styles.Draw(Kind: Body.Kind, Model: Body.Matrix, Fading: Fade, Into: &List)
        }
        for Burst in SmokeBursts {
            Burst.Draw(Into: &List)
        }
        for Splash in PuddlingBursts {
            Splash.Draw(Into: &List)
        }
        for Stream in LiquidBursts {
            Stream.Draw(Into: &List)
        }
    }
}
