//
//  PolyhedronTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd
import Testing
@testable import Match3_Metal

struct PolyhedronTests {
    /// Each solid has the number of faces and corners its name promises, and fits about a cell.
    ///
    /// - Parameters:
    ///   - Shape: The piece shape.
    ///   - Faces: How many flat faces it is drawn with.
    ///   - Corners: How many corners it has.
    @Test(arguments: [(BlockShape.TriangularPrism, 5, 6), (.HexagonalPyramid, 7, 7), (.HexagonalPrism, 8, 12), (.Tetrahedron, 4, 4),
                      (.Octahedron, 8, 6), (.Dodecahedron, 12, 20), (.Icosidodecahedron, 32, 30),
                      (.SmallStellatedDodecahedron, 60, 32)])
    func SolidsAreWhole(Shape: BlockShape, Faces: Int, Corners: Int) throws {
        let Solid = try #require(Polyhedron(Shape))
        #expect(Solid.Faces.count == Faces)
        #expect(Solid.Corners.count == Corners)
        #expect(Solid.Corners.allSatisfy { simd_length($0) < 0.75 })
    }

    @MainActor @Test(arguments: BlockShape.allCases)
    func EveryShapeWithABodyHasAMesh(Shape: BlockShape) {
        guard !Shape.IsGlow else { return }
        var List = RenderList()
        let Styles = Looks()
        Styles.CurrentShape = Shape
        Styles.Draw(Kind: 0, Model: matrix_identity_float4x4, Into: &List)
        #expect(List.Opaque.count == 1)
        #expect(List.Opaque.keys.allSatisfy { !MeshBuilder($0).Indices.isEmpty })
    }

    /// A removed piece of each new shape comes to rest on the floor, not in it.
    ///
    /// - Parameter Shape: The piece shape.
    @MainActor @Test(arguments: [BlockShape.TriangularPrism, .Torus, .HexagonalPyramid, .HexagonalPrism, .Tetrahedron,
                                 .Icosidodecahedron, .Octahedron, .Dodecahedron, .SmallStellatedDodecahedron, .Egg])
    func RemovedPiecesRestOnTheFloor(Shape: BlockShape) {
        var Body = FlyingBody(Position: [0, 2, 0])
        Body.Spin = [2, 1, 3]
        Body.SetCollider(Shape, Factor: 1)
        for _ in 0..<600 {
            Body.Integrate(1 / 120)
            Body.Collide(nil)
        }
        let Mesh = MeshBuilder(Shape == .Torus ? .Torus(Shell: false) : Shape == .Egg ? .Egg : .Solid(Shape))
        let Lowest = Mesh.Vertices.map { Body.Matrix.TransformPoint([$0.Position.x, $0.Position.y, $0.Position.z]).y }.min() ?? -1
        #expect(Lowest > -0.04 && Lowest < 0.04)
    }
}
