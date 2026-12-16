//
//  CubeModelTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct CubeModelTests {
    /// Whether every cell has a piece and no piece is in two cells.
    ///
    /// - Parameter Model: The board to check.
    private func IsFullAndUnique(_ Model: CubeModel) -> Bool {
        let Ids = Model.SurfaceCells.compactMap { Model.GetPiece($0)?.Id }
        return Ids.count == Model.SurfaceCells.count && Set(Ids).count == Ids.count
    }

    /// A new cube has a piece on every surface cell and a move to make.
    ///
    /// - Parameter Size: The board's size.
    @Test(arguments: [CubeCell(3, 3, 3), CubeCell(11, 11, 11), CubeCell(15, 3, 15), CubeCell(4, 7, 5)])
    func DealFillsTheSurface(Size: CubeCell) {
        let Model = CubeModel(Width: Size.x, Height: Size.y, Depth: Size.z, ColorCount: 5, Seed: 1)
        #expect(Model.SurfaceCells.count == Size.x * Size.y * Size.z - (Size.x - 2) * (Size.y - 2) * (Size.z - 2))
        #expect(IsFullAndUnique(Model))
        #expect(Model.HasPlayableGroup)
    }

    /// A group carries on around an edge of the cube.
    @Test func GroupsBendOverEdges() {
        let Model = CubeModel(Width: 5, Height: 5, Depth: 5, ColorCount: 5, Seed: 1)
        for Cell in Model.SurfaceCells {
            Model.SetPiece(Cell, Model.NewPiece(Kind: 1 + (Cell.x + Cell.y * 2 + Cell.z * 3) % 3))
        }
        for Cell in [CubeCell(2, 3, 4), CubeCell(2, 4, 4), CubeCell(2, 4, 3), CubeCell(2, 4, 2)] {
            Model.SetPiece(Cell, Model.NewPiece(Kind: 0))
        }
        #expect(Model.GroupAt(CubeCell(2, 3, 4)).count == 4)
    }

    /// Drops refill every cell however the cube is turned.
    ///
    /// - Parameter Gravity: The direction of gravity, in cube space.
    @Test(arguments: [SIMD3<Float>(0, -1, 0), [0.3, -0.9, 0.2], [-0.7, -0.5, 0.5], [1, 0, 0], [0.1, 1, 0.1]])
    func DropsRefillEveryCell(Gravity: SIMD3<Float>) {
        let Model = CubeModel(Width: 7, Height: 7, Depth: 7, ColorCount: 5, Seed: 7)
        for _ in 0..<20 {
            guard let Group = Model.PlayableGroups().randomElement() else {
                Model.Shuffle()
                continue
            }
            Model.Remove(Group)
            for Move in Model.Drop(Gravity: Gravity) {
                #expect(Move.Path.last.flatMap { Model.GetPiece($0) } === Move.Piece)
            }
            #expect(IsFullAndUnique(Model))
        }
    }
}
