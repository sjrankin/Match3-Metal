//
//  FlyingBody.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import simd

/// A removed piece (or a fragment or shard of one) as a rigid body: its collision shape is a set of points, each with a radius.
struct FlyingBody {
    /// The center, in world space.
    var Position: SIMD3<Float>
    /// Velocity, in units a second.
    var Velocity: SIMD3<Float> = .zero
    /// Orientation.
    var Rotation = simd_quatf.Identity
    /// Angular velocity, in radians a second.
    var Spin: SIMD3<Float> = .zero
    /// One over the mass.
    var InverseMass: Float = 1
    /// One over the moment of inertia.
    var InverseInertia: Float = 7
    /// The points that collide, relative to the center and unturned.
    var Points: [SIMD3<Float>] = [.zero]
    /// The radius around each of those points.
    var PointRadius: Float = 0.46
    /// The radius used between flying pieces; 0 for shards, which do not bump into each other.
    var BallRadius: Float = 0.46
    /// A multiplier on gravity.
    var GravityScale: Float = 1
    /// The share of velocity lost each second.
    var LinearDamping: Float = 0.05
    /// The share of spin lost each second.
    var AngularDamping: Float = 2.5
    /// How much of its speed comes back when it hits something hard.
    var Bounce: Float = 0.15
    /// How little speed into a surface still bounces, instead of just stopping.
    var BounceThreshold: Float = 1.5
    /// How much sliding along a surface is resisted.
    var Friction: Float = 0.9
    /// Seconds after which it fades whether or not it has settled.
    var MaxAge: Float = 4
    /// Whether it bounces off the pieces still on the board (a popped piece ignores them for a moment).
    var CollidesBoard = false
    /// Whether it stops spinning once it touches something.
    var StopsSpinning = false
    /// Whether it touched something this step.
    var Touching = false
    /// Set by `Collide`: the body had a piece of the board within reach on its last step.
    var NearBoard = false
    /// A body lying still on the floor away from the board is left alone until something hits it.
    var Asleep = false
    /// How many steps in a row it has been nearly still.
    var RestSteps = 0

    /// The color group.
    var Kind = 0
    /// The piece shape it is drawn as.
    var Shape = BlockShape.Cube
    /// Its size, as a multiple of a whole piece.
    var Scale: Float = 1
    /// Where the drawn mesh sits from the center of mass (a cone's weight is down by its base).
    var VisualOffset: SIMD3<Float> = .zero
    /// A shard's mesh, or nil for a whole piece or fragment.
    var Shard: MeshKey?
    /// Where its cell was, which it must get clear of.
    var Home: SIMD3<Float> = .zero
    /// Seconds since it was launched.
    var Age: Float = 0
    /// Whether it is fading away.
    var Fading = false
    /// Seconds spent fading.
    var FadeAge: Float = 0

    /// Gives the body the collision points of a piece of `Shape`, `Factor` times as big.
    ///
    /// - Parameters:
    ///   - Shape: The piece shape.
    ///   - Factor: The body's size, as a multiple of a whole piece.
    mutating func SetCollider(_ Shape: BlockShape, Factor: Float) {
        let Half = Looks.BlockSize / 2 * Factor
        let Side = Looks.BlockSize * Factor
        BallRadius = Half
        InverseInertia = 6 / (Side * Side) * InverseMass
        switch Shape {
        case .Cube, .JoinedCubes, .RoundedCube, .Wireframe:
            let Round = Shape == .RoundedCube ? Side * 0.25 : 0.02 * Factor
            let Inner = Half - Round
            PointRadius = Round
            // The corners, the middles of the edges and the middles of the faces: with the corners alone, the edge of a piece on the
            // board could push into the middle of a face without touching any point, and the block sat sunk into the board.
            let Steps: [Float] = [-Inner, 0, Inner]
            Points = Steps.flatMap { X in Steps.flatMap { Y in Steps.map { Z in SIMD3(X, Y, Z) } } }.filter { $0 != .zero }
        case .Sphere, .JoinedSpheres, .Glow, .JoinedGlow:
            PointRadius = Half
            Points = [.zero]
            InverseInertia = 2.5 / (Half * Half) * InverseMass
        case .Cone:
            PointRadius = 0
            let Shift = Side / 4
            VisualOffset = [0, Shift / Factor, 0]
            var Ring = Self.Ring(Half, Y: -Half + Shift)
            Ring.append([0, Half + Shift, 0])
            Points = Ring
        case .Torus:
            // Balls around the tube.
            PointRadius = Looks.TorusTube * Factor
            Points = Self.Ring(Looks.TorusRadius * Factor, Y: 0).map { SIMD3($0.x, $0.z, 0) }
        case .TriangularPrism, .HexagonalPyramid, .HexagonalPrism, .Tetrahedron, .Icosidodecahedron, .Octahedron, .Dodecahedron,
             .SmallStellatedDodecahedron:
            PointRadius = 0.02 * Factor
            Points = (Polyhedron.All[Shape]?.CollisionPoints ?? []).map { $0 * Factor }
        case .Egg:
            PointRadius = 0
            InverseInertia = 2.5 / (Half * Half) * InverseMass
            // Rings down the shell, and the two ends.
            Points = (1..<6).flatMap { Step in
                let Spot = Looks.EggProfile(Float.pi * Float(Step) / 6)
                return Self.Ring(Spot.x * Factor, Y: Spot.y * Factor)
            } + [[0, Looks.EggProfile(0).y * Factor, 0], [0, Looks.EggProfile(.pi).y * Factor, 0]]
        case .Cylinder, .JoinedCylinders:
            PointRadius = 0
            Points = Self.Ring(Half, Y: -Half) + Self.Ring(Half, Y: Half)
        }
    }

    /// Twelve points around a circle at height `Y`, for round shapes.
    ///
    /// - Parameters:
    ///   - Radius: The circle's radius.
    ///   - Y: The circle's height.
    private static func Ring(_ Radius: Float, Y: Float) -> [SIMD3<Float>] {
        (0..<12).map { Index in
            let Angle = 2 * Float.pi * Float(Index) / 12
            return SIMD3(cos(Angle) * Radius, Y, sin(Angle) * Radius)
        }
    }

    /// The matrix its mesh is drawn with.
    var Matrix: simd_float4x4 {
        simd_float4x4(Position: Position, Rotation: Rotation)
            * simd_float4x4(Translation: VisualOffset * Scale)
            * simd_float4x4(Scale: .init(repeating: Scale))
    }

    // MARK: Simulation


    /// Moves and turns the body for one step.
    ///
    /// - Parameter Delta: The length of the step.
    mutating func Integrate(_ Delta: Float) {
        Velocity.y -= 9.8 * GravityScale * Delta
        Velocity *= max(1 - LinearDamping * Delta, 0)
        Spin *= max(1 - AngularDamping * Delta, 0)
        Position += Velocity * Delta
        let Rate = simd_length(Spin)
        if Rate > 0.0001 {
            Rotation = simd_normalize(simd_quatf(angle: Rate * Delta, axis: Spin / Rate) * Rotation)
        }
    }

    /// An impulse at the contact of one collision point, and a push out of what it is in.
    ///
    /// - Parameters:
    ///   - Hit: The overlap to undo.
    ///   - Arm: The touching point relative to the body's center.
    mutating func Resolve(_ Hit: Contact, At Arm: SIMD3<Float>) {
        Touching = true
        let PointVelocity = Velocity + simd_cross(Spin, Arm)
        let Approach = simd_dot(PointVelocity, Hit.Normal)
        guard Approach < 0 else { return }
        let Lever = simd_cross(Arm, Hit.Normal)
        let Restitution: Float = Approach < -BounceThreshold ? Bounce : 0
        let Impulse = -(1 + Restitution) * Approach / (InverseMass + InverseInertia * simd_length_squared(Lever))
        var Push = Hit.Normal * Impulse
        let Slide = PointVelocity - Hit.Normal * Approach
        let Speed = simd_length(Slide)
        if Speed > 0.0001 {
            let Along = Slide / Speed
            let Twist = simd_cross(Arm, Along)
            let Wanted = Speed / (InverseMass + InverseInertia * simd_length_squared(Twist))
            Push -= Along * min(Wanted, Friction * Impulse)
        }
        Velocity += Push * InverseMass
        Spin += simd_cross(Arm, Push) * InverseInertia
    }

    /// How big the camera is to a flying piece.
    static let CameraRadius: Float = 1

    /// Bounces off the camera as off anything else solid, taking the camera's own movement into account.
    ///
    /// - Parameters:
    ///   - Eye: Where the camera is.
    ///   - Moving: How fast it is moving.
    mutating func Strike(Camera Eye: SIMD3<Float>, Moving: SIMD3<Float>) {
        // Shards have no ball of their own.
        let Size = BallRadius > 0 ? BallRadius : Scale / 2
        guard let Hit = Contact.Ball(Position - Eye, Radius: Size, Size: Self.CameraRadius) else { return }
        Asleep = false
        RestSteps = 0
        // The camera is not something to come to rest on.
        let WasTouching = Touching
        Velocity -= Moving
        Resolve(Hit, At: -Hit.Normal * Size)
        Velocity += Moving
        Touching = WasTouching
        Position += Hit.Normal * Hit.Depth
    }

    /// The deepest overlap of each collision point with the floor and, if wanted, the board.
    ///
    /// - Parameter Board: The solid things to bounce off, if any.
    mutating func Collide(_ Board: StaticCollider?) {
        var Correction = SIMD3<Float>.zero
        var BoardPush = SIMD3<Float>.zero
        // Most of the time a body is nowhere near the board; one test then spares all its points.
        let Reach = BallRadius * 1.75 + PointRadius
        // Then one test of a ball around the whole body: only a body with a piece within its reach needs every point tried.
        let NearBoard = CollidesBoard && (Board?.MayReach(Position, Margin: Reach) ?? false)
            && Board?.Penetration(Position, Radius: Reach) != nil
        self.NearBoard = NearBoard
        // A body in the air, clear of the board, has nothing to test: that is most of them most of the time.
        let NearFloor = Position.y < Reach + PointRadius
        if !NearBoard && !NearFloor { return }
        for Point in Points {
            let Arm = Rotation.act(Point)
            let World = Position + Arm
            if World.y < PointRadius && abs(World.x) < 40 && abs(World.z) < 40 {
                let Hit = Contact(Normal: [0, 1, 0], Depth: PointRadius - World.y)
                Resolve(Hit, At: Arm - Hit.Normal * PointRadius)
                Correction.y = max(Correction.y, Hit.Depth)
            }
            if NearBoard, let Hit = Board?.Penetration(World, Radius: PointRadius) {
                Resolve(Hit, At: Arm - Hit.Normal * PointRadius)
                // Every point that is in the board must come out, so the deepest push along each axis wins. (Sharing the push
                // between the points left a block sunk into the board.)
                let Push = Hit.Normal * Hit.Depth
                for Axis in 0..<3 where abs(Push[Axis]) > abs(BoardPush[Axis]) { BoardPush[Axis] = Push[Axis] }
            }
        }
        Position += Correction * 0.8 + BoardPush
    }
}
