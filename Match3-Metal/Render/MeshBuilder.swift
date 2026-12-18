//
//  MeshBuilder.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The layout matches `MeshVertex` in `Shaders.metal`.
struct MeshVertex {
    /// The vertex position.
    var Position: SIMD4<Float>
    /// The surface normal.
    var Normal: SIMD4<Float>
}

/// An indexed triangle mesh being put together. Triangles are wound counter-clockwise as seen from the side their normals point to.
struct MeshBuilder {
    /// The vertices built so far.
    private(set) var Vertices: [MeshVertex] = []
    /// Three indices for each triangle.
    private(set) var Indices: [UInt32] = []

    /// Adds a vertex and returns its index.
    ///
    /// - Parameters:
    ///   - Position: The vertex position.
    ///   - Normal: The surface normal.
    mutating func AddVertex(_ Position: SIMD3<Float>, _ Normal: SIMD3<Float>) -> UInt32 {
        Vertices.append(MeshVertex(Position: SIMD4(Position, 1), Normal: SIMD4(Normal, 0)))
        return UInt32(Vertices.count - 1)
    }

    /// Adds a triangle of vertices already added, turning it to face the way its normals do.
    ///
    /// - Parameters:
    ///   - A: The first corner's index.
    ///   - B: The second corner's index.
    ///   - C: The third corner's index.
    mutating func AddTriangle(_ A: UInt32, _ B: UInt32, _ C: UInt32) {
        let Corners = [A, B, C].map { Vertices[Int($0)] }
        let P = Corners.map { SIMD3($0.Position.x, $0.Position.y, $0.Position.z) }
        let Facing = simd_cross(P[1] - P[0], P[2] - P[0])
        let Normal = Corners.reduce(SIMD3<Float>.zero) { $0 + SIMD3($1.Normal.x, $1.Normal.y, $1.Normal.z) }
        Indices.append(contentsOf: simd_dot(Facing, Normal) >= 0 ? [A, B, C] : [A, C, B])
    }

    /// Adds a triangle just as given, wound counter-clockwise seen from the side it faces: quicker than `AddTriangle` for surfaces
    /// whose winding is known, such as ones made afresh each frame.
    ///
    /// - Parameters:
    ///   - A: The first corner's index.
    ///   - B: The second corner's index.
    ///   - C: The third corner's index.
    mutating func AppendTriangle(_ A: UInt32, _ B: UInt32, _ C: UInt32) {
        Indices.append(contentsOf: [A, B, C])
    }

    /// Adds a four-cornered face as two triangles, just as given (see `AppendTriangle`).
    ///
    /// - Parameters:
    ///   - A: The first corner's index.
    ///   - B: The second corner's index.
    ///   - C: The third corner's index.
    ///   - D: The fourth corner's index.
    mutating func AppendQuad(_ A: UInt32, _ B: UInt32, _ C: UInt32, _ D: UInt32) {
        Indices.append(contentsOf: [A, B, C, A, C, D])
    }

    /// Adds a four-cornered face as two triangles.
    ///
    /// - Parameters:
    ///   - A: The first corner's index.
    ///   - B: The second corner's index.
    ///   - C: The third corner's index.
    ///   - D: The fourth corner's index.
    mutating func AddQuad(_ A: UInt32, _ B: UInt32, _ C: UInt32, _ D: UInt32) {
        AddTriangle(A, B, C)
        AddTriangle(A, C, D)
    }

    // MARK: Boxes and cylinders

    /// A box with the given opposite corners and flat faces, leaving out the faces in `Skip` (bits: +X 1, -X 2, +Y 4, -Y 8,
    /// +Z 16, -Z 32).
    ///
    /// - Parameters:
    ///   - Low: The corner with the smallest coordinates.
    ///   - High: The corner with the largest coordinates.
    ///   - Skip: Which faces to leave out, one bit each.
    mutating func AddBox(Low: SIMD3<Float>, High: SIMD3<Float>, Skip: Int = 0) {
        let Center = (Low + High) / 2
        let Half = (High - Low) / 2
        let Faces: [(Normal: SIMD3<Float>, U: SIMD3<Float>, V: SIMD3<Float>)] = [
            ([1, 0, 0], [0, 1, 0], [0, 0, 1]), ([-1, 0, 0], [0, 1, 0], [0, 0, -1]),
            ([0, 1, 0], [0, 0, 1], [1, 0, 0]), ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
            ([0, 0, 1], [0, 1, 0], [-1, 0, 0]), ([0, 0, -1], [0, 1, 0], [1, 0, 0]),
        ]
        for (Index, Face) in Faces.enumerated() where Skip & (1 << Index) == 0 {
            let Corners: [UInt32] = [(-1, -1), (1, -1), (1, 1), (-1, 1)].map { Corner in
                let Spot = Center + (Face.Normal + Face.U * Float(Corner.0) + Face.V * Float(Corner.1)) * Half
                return AddVertex(Spot, Face.Normal)
            }
            AddQuad(Corners[0], Corners[1], Corners[2], Corners[3])
        }
    }

    /// A cylinder (or, with a smaller `TopRadius`, a cone) standing on the y axis, with smooth sides and flat caps.
    ///
    /// - Parameters:
    ///   - Radius: The bottom radius.
    ///   - TopRadius: The top radius, or nil for the same as the bottom.
    ///   - YLow: The bottom's height.
    ///   - YHigh: The top's height.
    ///   - CapUp: Whether to close the top.
    ///   - CapDown: Whether to close the bottom.
    ///   - Segments: How many sides go around.
    mutating func AddCylinder(Radius: Float, TopRadius: Float? = nil, YLow: Float, YHigh: Float, CapUp: Bool = true,
                              CapDown: Bool = true, Segments: Int = 48) {
        let Top = TopRadius ?? Radius
        let Slope = (Radius - Top) / (YHigh - YLow)
        for Index in 0..<Segments {
            let A = 2 * Float.pi * Float(Index) / Float(Segments)
            let B = 2 * Float.pi * Float(Index + 1) / Float(Segments)
            let DirA = SIMD3<Float>(cos(A), 0, sin(A))
            let DirB = SIMD3<Float>(cos(B), 0, sin(B))
            let NormalA = simd_normalize(DirA + [0, Slope, 0])
            let NormalB = simd_normalize(DirB + [0, Slope, 0])
            let P0 = AddVertex(DirA * Radius + [0, YLow, 0], NormalA)
            let P1 = AddVertex(DirB * Radius + [0, YLow, 0], NormalB)
            let P2 = AddVertex(DirB * Top + [0, YHigh, 0], NormalB)
            let P3 = AddVertex(DirA * Top + [0, YHigh, 0], NormalA)
            AddTriangle(P0, P1, P2)
            if Top > 0 {
                AddTriangle(P0, P2, P3)
                if CapUp {
                    let Up = SIMD3<Float>(0, 1, 0)
                    AddTriangle(AddVertex([0, YHigh, 0], Up), AddVertex(DirA * Top + [0, YHigh, 0], Up),
                                AddVertex(DirB * Top + [0, YHigh, 0], Up))
                }
            }
            if CapDown {
                let Down = SIMD3<Float>(0, -1, 0)
                AddTriangle(AddVertex([0, YLow, 0], Down), AddVertex(DirA * Radius + [0, YLow, 0], Down),
                            AddVertex(DirB * Radius + [0, YLow, 0], Down))
            }
        }
    }

    /// Adds a sphere centered on the origin.
    ///
    /// - Parameters:
    ///   - Radius: The sphere's radius.
    ///   - Segments: How many slices go around.
    ///   - Rings: How many bands go from top to bottom.
    mutating func AddSphere(Radius: Float, Segments: Int = 32, Rings: Int = 16) {
        let First = UInt32(Vertices.count)
        for Ring in 0...Rings {
            let Down = Float.pi * Float(Ring) / Float(Rings)
            for Segment in 0...Segments {
                let Round = 2 * Float.pi * Float(Segment) / Float(Segments)
                let Normal = SIMD3<Float>(sin(Down) * sin(Round), cos(Down), sin(Down) * cos(Round))
                _ = AddVertex(Normal * Radius, Normal)
            }
        }
        let Row = UInt32(Segments + 1)
        for Ring in 0..<UInt32(Rings) {
            for Segment in 0..<UInt32(Segments) {
                let A = First + Ring * Row + Segment
                if Ring > 0 { AddTriangle(A, A + Row, A + 1) }
                if Ring < UInt32(Rings) - 1 { AddTriangle(A + 1, A + Row, A + Row + 1) }
            }
        }
    }

    /// A cube `Size` wide whose edges and corners have radius `Radius`: every point of a grid on each face of the plain cube is
    /// pulled to the smaller inner box and pushed back out by the radius.
    ///
    /// - Parameters:
    ///   - Size: The width of the box.
    ///   - Radius: How round its edges are.
    ///   - Steps: How finely the round parts are divided.
    mutating func AddRoundedBox(Size: Float, Radius: Float, Steps: Int = 6) {
        let Half = Size / 2
        let Inner = Half - Radius
        var Lines: [Float] = []
        for Index in 0...Steps {
            Lines.append(-Half + Radius * Float(Index) / Float(Steps))
        }
        for Index in 0...Steps {
            Lines.append(Inner + Radius * Float(Index) / Float(Steps))
        }
        let Faces: [(Normal: SIMD3<Float>, U: SIMD3<Float>, V: SIMD3<Float>)] = [
            ([1, 0, 0], [0, 0, 1], [0, 1, 0]), ([-1, 0, 0], [0, 1, 0], [0, 0, 1]),
            ([0, 1, 0], [1, 0, 0], [0, 0, 1]), ([0, -1, 0], [0, 0, 1], [1, 0, 0]),
            ([0, 0, 1], [0, 1, 0], [1, 0, 0]), ([0, 0, -1], [1, 0, 0], [0, 1, 0]),
        ]
        for Face in Faces {
            let First = UInt32(Vertices.count)
            for Row in Lines {
                for Column in Lines {
                    let Spot = Face.Normal * Half + Face.U * Column + Face.V * Row
                    let Core = simd_clamp(Spot, SIMD3(repeating: -Inner), SIMD3(repeating: Inner))
                    let Away = simd_normalize(Spot - Core)
                    _ = AddVertex(Core + Away * Radius, Away)
                }
            }
            let Across = UInt32(Lines.count)
            for Row in 0..<(Across - 1) {
                for Column in 0..<(Across - 1) {
                    let A = First + Row * Across + Column
                    AddQuad(A, A + 1, A + Across + 1, A + Across)
                }
            }
        }
    }

    /// The flat faces of a solid, each lit as one plane. Every face must look away from the origin.
    ///
    /// - Parameter Solid: The solid.
    mutating func AddSolid(_ Solid: Polyhedron) {
        for Face in Solid.Faces {
            let Points = Face.map { Solid.Corners[$0] }
            var Normal = simd_normalize(simd_cross(Points[1] - Points[0], Points[2] - Points[0]))
            if simd_dot(Normal, Points[0]) < 0 { Normal = -Normal }
            let Added = Points.map { AddVertex($0, Normal) }
            for Index in 1..<(Added.count - 1) {
                AddTriangle(Added[0], Added[Index], Added[Index + 1])
            }
        }
    }

    /// A smooth ring around the z axis.
    ///
    /// - Parameters:
    ///   - Radius: From the middle of the ring to the middle of its tube.
    ///   - Tube: The tube's radius.
    ///   - Segments: How many slices go around the ring.
    ///   - Sides: How many go around the tube.
    mutating func AddTorus(Radius: Float, Tube: Float, Segments: Int = 48, Sides: Int = 24) {
        let First = UInt32(Vertices.count)
        for Segment in 0...Segments {
            let Round = 2 * Float.pi * Float(Segment) / Float(Segments)
            let Out = SIMD3<Float>(cos(Round), sin(Round), 0)
            for Side in 0...Sides {
                let Around = 2 * Float.pi * Float(Side) / Float(Sides)
                let Normal = Out * cos(Around) + SIMD3<Float>(0, 0, sin(Around))
                _ = AddVertex(Out * Radius + Normal * Tube, Normal)
            }
        }
        let Row = UInt32(Sides + 1)
        for Segment in 0..<UInt32(Segments) {
            for Side in 0..<UInt32(Sides) {
                let A = First + Segment * Row + Side
                AddQuad(A, A + Row, A + Row + 1, A + 1)
            }
        }
    }

    /// An egg standing on its broader end.
    ///
    /// - Parameters:
    ///   - Segments: How many slices go around.
    ///   - Rings: How many bands go from top to bottom.
    mutating func AddEgg(Segments: Int = 40, Rings: Int = 24) {
        let First = UInt32(Vertices.count)
        for Ring in 0...Rings {
            let Down = Float.pi * Float(Ring) / Float(Rings)
            let Spot = Looks.EggProfile(Down)
            // The normal is across the profile's direction at this point.
            let Ahead = Looks.EggProfile(Down + 0.001) - Looks.EggProfile(Down - 0.001)
            let Across = simd_normalize(SIMD2(-Ahead.y, Ahead.x))
            for Segment in 0...Segments {
                let Round = 2 * Float.pi * Float(Segment) / Float(Segments)
                let Out = SIMD3<Float>(sin(Round), 0, cos(Round))
                _ = AddVertex(Out * Spot.x + [0, Spot.y, 0], Out * Across.x + [0, Across.y, 0])
            }
        }
        let Row = UInt32(Segments + 1)
        for Ring in 0..<UInt32(Rings) {
            for Segment in 0..<UInt32(Segments) {
                let A = First + Ring * Row + Segment
                if Ring > 0 { AddTriangle(A, A + Row, A + 1) }
                if Ring < UInt32(Rings) - 1 { AddTriangle(A + 1, A + Row, A + Row + 1) }
            }
        }
    }

    /// A flat polygon facing +z, seen from both sides.
    ///
    /// - Parameter Corners: The corners of the shard's outline.
    mutating func AddFlatShard(_ Corners: [SIMD2<Float>]) {
        for Side: Float in [1, -1] {
            let Added = Corners.map { AddVertex([$0.x, $0.y, 0], [0, 0, Side]) }
            for Index in 1..<(Added.count - 1) {
                AddTriangle(Added[0], Added[Index], Added[Index + 1])
            }
        }
    }
}

extension MeshBuilder {
    private static let BlockSize = Looks.BlockSize
    private static let RoundedRadius: Float = 0.25
    /// Half the thickness of a wireframe bar.
    private static let WireRadius: Float = 0.02
    /// How much thicker than the wire its black edge is, on each side.
    private static let WireEdge: Float = 0.01

    /// The mesh a key stands for.
    ///
    /// - Parameter Key: The shape to build.
    init(_ Key: MeshKey) {
        self.init()
        let Size = Self.BlockSize
        let Half = Size / 2
        switch Key {
        case .Cube:
            AddBox(Low: .init(repeating: -Half), High: .init(repeating: Half))
        case .Sphere:
            AddSphere(Radius: Half)
        case .Cone:
            AddCylinder(Radius: Half, TopRadius: 0, YLow: -Half, YHigh: Half)
        case .Cylinder:
            AddCylinder(Radius: Half, YLow: -Half, YHigh: Half)
        case .RoundedCube:
            AddRoundedBox(Size: Size, Radius: Size * Self.RoundedRadius)
        case .Wireframe(let Shell):
            AddWireframe(Shell: Shell)
        case .JoinedCube(let Mask, let Shell):
            AddJoinedCube(Mask: Mask, Shell: Shell)
        case .JoinedCylinder(let Mask, let Shell):
            AddJoinedCylinder(Mask: Mask, Shell: Shell)
        case .Solid(let Shape):
            if let Solid = Polyhedron.All[Shape] { AddSolid(Solid) }
        case .Torus(let Shell):
            AddTorus(Radius: Looks.TorusRadius, Tube: Looks.TorusTube + (Shell ? Size * (Looks.OutlineScale - 1) / 2 : 0))
        case .Egg:
            AddEgg()
        case .Rod:
            AddCylinder(Radius: 0.5, YLow: -0.5, YHigh: 0.5)
        case .ShardSquare:
            AddFlatShard([[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]])
        case .ShardTriangle:
            AddFlatShard([[-0.5, -0.5], [0.5, -0.5], [-0.5, 0.5]])
        case .Floor:
            let Reach: Float = 40
            let Up = SIMD3<Float>(0, 1, 0)
            AddQuad(AddVertex([-Reach, 0, -Reach], Up), AddVertex([Reach, 0, -Reach], Up),
                    AddVertex([Reach, 0, Reach], Up), AddVertex([-Reach, 0, Reach], Up))
        case .Quad:
            AddFlatShard([[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]])
        }
    }

    /// Twelve bars along the edges of a piece-sized cube. The edge shell has thicker bars, a little longer.
    ///
    /// - Parameter Shell: Whether the outline shell is wanted.
    private mutating func AddWireframe(Shell: Bool) {
        let Grow = Shell ? Self.WireEdge : 0
        let Half = Self.BlockSize / 2 + Grow
        let Bar = Self.WireRadius + Grow
        for Axis in 0..<3 {
            for Sign in 0..<4 {
                // The two coordinates across the bar sit at the cube's edge; the bar runs the whole length of the axis.
                var Low = SIMD3<Float>(repeating: -Half)
                var High = SIMD3<Float>(repeating: Half)
                let Across = [0, 1, 2].filter { $0 != Axis }
                for (Turn, Direction) in Across.enumerated() {
                    if Sign & (1 << Turn) == 0 {
                        High[Direction] = -Half + 2 * Bar
                    } else {
                        Low[Direction] = Half - 2 * Bar
                    }
                }
                AddBox(Low: Low, High: High)
            }
        }
    }

    /// A box as big as a piece, reaching out to the cell's edge on every joined side. The edge shell is a little bigger on every
    /// side but the joined ones, which it leaves open.
    ///
    /// - Parameters:
    ///   - Mask: Which sides are joined to neighbors, one bit each.
    ///   - Shell: Whether the outline shell is wanted.
    private mutating func AddJoinedCube(Mask: Int, Shell: Bool) {
        let Grow = Shell ? Self.BlockSize * (Looks.OutlineScale - 1) / 2 : 0
        let Half = Self.BlockSize / 2 + Grow
        let Reach = Looks.Pitch / 2
        let High = SIMD3<Float>(Mask & 1 != 0 ? Reach : Half, Mask & 4 != 0 ? Reach : Half, Mask & 16 != 0 ? Reach : Half)
        let Low = -SIMD3<Float>(Mask & 2 != 0 ? Reach : Half, Mask & 8 != 0 ? Reach : Half, Mask & 32 != 0 ? Reach : Half)
        AddBox(Low: Low, High: High, Skip: Shell ? Mask : 0)
    }

    /// A drum standing on its end, grown up or down to the cell's edge toward a joined neighbor (its cap left off there), with a
    /// flat wing out to the cell's edge toward a joined neighbor beside it.
    ///
    /// - Parameters:
    ///   - Mask: Which sides are joined to neighbors, one bit each.
    ///   - Shell: Whether the outline shell is wanted.
    private mutating func AddJoinedCylinder(Mask: Int, Shell: Bool) {
        let Grow = Shell ? Self.BlockSize * (Looks.OutlineScale - 1) / 2 : 0
        let Radius = Self.BlockSize / 2 + Grow
        let Reach = Looks.Pitch / 2
        let Up = Mask & 4 != 0 ? Reach : Radius
        let Down = Mask & 8 != 0 ? Reach : Radius
        AddCylinder(Radius: Radius, YLow: -Down, YHigh: Up, CapUp: Mask & 4 == 0, CapDown: Mask & 8 == 0)
        let Ends = Mask & (4 | 8)
        let SideSkip = Shell ? 1 | 2 | Ends : 0
        let DepthSkip = Shell ? 16 | 32 | Ends : 0
        if Mask & 1 != 0 {
            AddBox(Low: [0, -Down, -Radius], High: [Reach, Up, Radius], Skip: SideSkip)
        }
        if Mask & 2 != 0 {
            AddBox(Low: [-Reach, -Down, -Radius], High: [0, Up, Radius], Skip: SideSkip)
        }
        if Mask & 16 != 0 {
            AddBox(Low: [-Radius, -Down, 0], High: [Radius, Up, Reach], Skip: DepthSkip)
        }
        if Mask & 32 != 0 {
            AddBox(Low: [-Radius, -Down, -Reach], High: [Radius, Up, 0], Skip: DepthSkip)
        }
    }
}
