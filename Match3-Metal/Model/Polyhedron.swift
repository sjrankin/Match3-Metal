//
//  Polyhedron.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd

/// A solid with flat faces, described by its corners and faces. It is sized and placed to stand in for one piece.
struct Polyhedron {
    /// The corners, around the piece's middle.
    private(set) var Corners: [SIMD3<Float>]
    /// Each face as the indices of its corners, in order around it.
    let Faces: [[Int]]

    /// The golden ratio, which the dodecahedron family is built on.
    private static let Golden: Float = (1 + Float(5).squareRoot()) / 2

    /// The convex solid with these corners.
    ///
    /// - Parameter Corners: The solid's corners, around the origin; each must be a corner of the hull.
    init(Hull Corners: [SIMD3<Float>]) {
        self.Corners = Corners
        var Found: [[Int]] = []
        var Seen: Set<[Int]> = []
        // A plane through three corners holds a face when every other corner is on one side of it.
        for A in Corners.indices {
            for B in Corners.indices where B > A {
                for C in Corners.indices where C > B {
                    var Normal = simd_cross(Corners[B] - Corners[A], Corners[C] - Corners[A])
                    guard simd_length(Normal) > 0.0001 else { continue }
                    Normal = simd_normalize(Normal)
                    if simd_dot(Normal, Corners[A]) < 0 { Normal = -Normal }
                    let Heights = Corners.map { simd_dot($0 - Corners[A], Normal) }
                    guard Heights.allSatisfy({ $0 < 0.0005 }) else { continue }
                    let Face = Corners.indices.filter { Heights[$0] > -0.0005 }
                    guard Seen.insert(Face).inserted else { continue }
                    Found.append(Self.InOrder(Face, Corners, Normal))
                }
            }
        }
        Faces = Found
    }

    /// A solid with the faces given.
    ///
    /// - Parameters:
    ///   - Corners: The corners.
    ///   - Faces: Each face's corner indices.
    private init(Corners: [SIMD3<Float>], Faces: [[Int]]) {
        self.Corners = Corners
        self.Faces = Faces
    }

    /// A face's corners sorted to go around it.
    ///
    /// - Parameters:
    ///   - Face: The indices of the face's corners.
    ///   - Corners: All the corners.
    ///   - Normal: The face's outward direction.
    private static func InOrder(_ Face: [Int], _ Corners: [SIMD3<Float>], _ Normal: SIMD3<Float>) -> [Int] {
        let Middle = Face.reduce(SIMD3<Float>.zero) { $0 + Corners[$1] } / Float(Face.count)
        let Across = simd_normalize(Corners[Face[0]] - Middle)
        let Up = simd_cross(Normal, Across)
        /// The angle of a corner around the face's middle.
        ///
        /// - Parameter Index: The corner.
        func Angle(_ Index: Int) -> Float {
            atan2(simd_dot(Corners[Index] - Middle, Up), simd_dot(Corners[Index] - Middle, Across))
        }
        return Face.sorted { Angle($0) < Angle($1) }
    }

    /// The middle of a face.
    ///
    /// - Parameter Face: The face's corner indices.
    func Middle(_ Face: [Int]) -> SIMD3<Float> {
        Face.reduce(SIMD3<Float>.zero) { $0 + Corners[$1] } / Float(Face.count)
    }

    /// The same solid with its corners `Radius` from the origin at the farthest.
    ///
    /// - Parameter Radius: The wanted distance.
    private func Sized(_ Radius: Float) -> Polyhedron {
        var Result = self
        let Now = Corners.map { simd_length($0) }.max() ?? 1
        Result.Corners = Corners.map { $0 * (Radius / Now) }
        return Result
    }

    /// The same solid turned so that the face of `Sides` sides nearest to facing the viewer faces them squarely.
    ///
    /// - Parameter Sides: How many sides the face has.
    private func Facing(Sides: Int) -> Polyhedron {
        let Front = Faces.filter { $0.count == Sides }.map { simd_normalize(Middle($0)) }.max { $0.z < $1.z }
        guard let Front else { return self }
        let Turn = simd_quatf(from: Front, to: [0, 0, 1])
        var Result = self
        Result.Corners = Corners.map { Turn.act($0) }
        return Result
    }

    /// Both signs of each coordinate that is not zero.
    ///
    /// - Parameter Point: A point with no negative coordinates.
    private static func Mirrored(_ Point: SIMD3<Float>) -> [SIMD3<Float>] {
        var Result = [Point]
        for Axis in 0..<3 where Point[Axis] != 0 {
            Result += Result.map { Old in
                var New = Old
                New[Axis] = -New[Axis]
                return New
            }
        }
        return Result
    }

    /// A point and the two points made by moving its coordinates around.
    ///
    /// - Parameter Point: The point.
    private static func Cycled(_ Point: SIMD3<Float>) -> [SIMD3<Float>] {
        [Point, [Point.z, Point.x, Point.y], [Point.y, Point.z, Point.x]]
    }

    /// The corners of a regular polygon around the z axis, the first one straight up.
    ///
    /// - Parameters:
    ///   - Sides: How many corners.
    ///   - Radius: How far out they are.
    ///   - Z: How far forward the polygon is.
    private static func Polygon(_ Sides: Int, Radius: Float, Z: Float) -> [SIMD3<Float>] {
        (0..<Sides).map { Index in
            let Angle = Float.pi / 2 + 2 * Float.pi * Float(Index) / Float(Sides)
            return SIMD3(cos(Angle) * Radius, sin(Angle) * Radius, Z)
        }
    }

    /// Every flat-faced shape's solid, worked out once: finding a hull is far too slow to repeat for each flying piece.
    static let All: [BlockShape: Polyhedron] = Dictionary(uniqueKeysWithValues: BlockShape.allCases.compactMap { Shape in
        Polyhedron(Shape).map { (Shape, $0) }
    })

    /// The points a flying piece of this solid collides with: the corners, and where those are sparse the middles of the faces
    /// too, so that an edge cannot slip between them.
    var CollisionPoints: [SIMD3<Float>] {
        Corners.count >= 30 ? Corners : Corners + Faces.map { Middle($0) }
    }

    /// The solid for `Shape`, or nil if the shape is not one with flat faces built this way. Use `All` to get one.
    ///
    /// - Parameter Shape: The piece shape.
    init?(_ Shape: BlockShape) {
        let G = Self.Golden
        let Dodecahedron = Self.Mirrored([1, 1, 1]) + [SIMD3<Float>(0, 1 / G, G)].flatMap(Self.Cycled).flatMap(Self.Mirrored)
        switch Shape {
        case .TriangularPrism:
            // The triangle faces the viewer, with its middle on the piece's middle.
            self.init(Hull: Self.Polygon(3, Radius: 0.54, Z: 0.34) + Self.Polygon(3, Radius: 0.54, Z: -0.34))
        case .HexagonalPrism:
            self.init(Hull: Self.Polygon(6, Radius: 0.5, Z: 0.34) + Self.Polygon(6, Radius: 0.5, Z: -0.34))
        case .HexagonalPyramid:
            let Base: [SIMD3<Float>] = (0..<6).map { Index in
                let Angle = 2 * Float.pi * Float(Index) / 6
                return SIMD3(cos(Angle) * 0.5, -0.44, sin(Angle) * 0.5)
            }
            self.init(Hull: Base + [[0, 0.5, 0]])
        case .Tetrahedron:
            // Point up, turned so that two faces show (head on, one face alone looks like a flat triangle), and centered between
            // its top and bottom.
            let Around: [SIMD3<Float>] = [-52, 68, 188].map { Degrees in
                let Angle = Float(Degrees) * .pi / 180
                return SIMD3(cos(Angle) * 0.943, -0.333, sin(Angle) * 0.943)
            }
            self.init(Hull: Around + [[0, 1, 0]])
            Corners = Corners.map { ($0 - [0, 0.333, 0]) * 0.62 }
        case .Octahedron:
            self.init(Hull: Self.Cycled([1, 0, 0]).flatMap(Self.Mirrored))
            self = Sized(0.56)
        case .Dodecahedron:
            self.init(Hull: Dodecahedron)
            self = Facing(Sides: 5).Sized(0.52)
        case .Icosidodecahedron:
            let Points = Self.Cycled([0, 0, G]).flatMap(Self.Mirrored) + Self.Cycled([0.5, G / 2, G * G / 2]).flatMap(Self.Mirrored)
            self.init(Hull: Points)
            self = Facing(Sides: 5).Sized(0.51)
        case .SmallStellatedDodecahedron:
            // A dodecahedron with a five-sided spike on every face. The spikes' sides lie in the planes of the neighboring faces,
            // which puts each tip the square root of 5 times as far out as the face it stands on.
            let Core = Polyhedron(Hull: Dodecahedron).Facing(Sides: 5)
            var Points = Core.Corners
            var Sides: [[Int]] = []
            for Face in Core.Faces {
                let Tip = Points.count
                Points.append(Core.Middle(Face) * Float(5).squareRoot())
                for Index in Face.indices {
                    Sides.append([Face[Index], Face[(Index + 1) % Face.count], Tip])
                }
            }
            self = Polyhedron(Corners: Points, Faces: Sides).Sized(0.6)
        default:
            return nil
        }
    }
}
