//
//  PlusBoardTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/16/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct PlusBoardTests {
    /// Whether every cell has a piece and no piece is in two cells.
    ///
    /// - Parameter Model: The board to check.
    private func IsFullAndUnique(_ Model: CubeModel) -> Bool {
        let Ids = Model.SurfaceCells.compactMap { Model.GetPiece($0)?.Id }
        return Ids.count == Model.SurfaceCells.count && Set(Ids).count == Ids.count
    }

    /// A new plus is two boards with one column in common.
    ///
    /// - Parameter Size: The board's size.
    @Test(arguments: [CubeCell(3, 3, 3), CubeCell(11, 11, 11), CubeCell(9, 5, 13)])
    func TwoBoardsShareTheMiddleColumn(Size: CubeCell) {
        let Model = CubeModel(Width: Size.x, Height: Size.y, Depth: Size.z, ColorCount: 5, Seed: 1, IsPlus: true)
        #expect(Model.SurfaceCells.count == (Size.x + Size.z - 1) * Size.y)
        #expect(IsFullAndUnique(Model))
        #expect(Model.HasPlayableGroup)
    }

    /// A group can run from one board into the other.
    @Test func GroupsCrossFromOneBoardToTheOther() {
        let Model = CubeModel(Width: 7, Height: 7, Depth: 7, ColorCount: 5, Seed: 1, IsPlus: true)
        for Cell in Model.SurfaceCells {
            Model.SetPiece(Cell, Model.NewPiece(Kind: 1 + (Cell.x + Cell.y * 2 + Cell.z) % 3))
        }
        for Cell in [CubeCell(2, 3, 3), CubeCell(3, 3, 3), CubeCell(3, 3, 4)] {
            Model.SetPiece(Cell, Model.NewPiece(Kind: 0))
        }
        #expect(Model.GroupAt(CubeCell(2, 3, 3)).count == 3)
    }

    /// Drops refill both boards however the plus is turned.
    ///
    /// - Parameter Gravity: The direction of gravity, in board space.
    @Test(arguments: [SIMD3<Float>(0, -1, 0), [0.3, -0.9, 0.2], [1, 0, 0], [0, 0, -1], [-0.7, -0.5, 0.5]])
    func DropsRefillBothBoards(Gravity: SIMD3<Float>) {
        let Model = CubeModel(Width: 9, Height: 7, Depth: 9, ColorCount: 5, Seed: 7, IsPlus: true)
        for _ in 0..<20 {
            guard let Group = Model.PlayableGroups().randomElement() else {
                Model.Shuffle()
                continue
            }
            Model.Remove(Group)
            for Move in Model.Drop(Gravity: Gravity) {
                #expect(Move.Path.last.flatMap { Model.GetPiece($0) } === Move.Piece)
                #expect(Move.Path.allSatisfy { Model.IsSurface($0) })
            }
            #expect(IsFullAndUnique(Model))
        }
    }

    /// A tap removes the group it points at.
    @Test func ATapClearsTheGroupUnderThePointer() throws {
        let Board = CubeBoard(Styles: Looks())
        Board.NewGame(Width: 7, Height: 7, Depth: 7, Colors: 5, IsPlus: true)
        let Model = try #require(Board.Model)
        for Cell in Model.SurfaceCells {
            Model.SetPiece(Cell, Model.NewPiece(Kind: 1 + (Cell.x + Cell.y * 2 + Cell.z) % 3))
        }
        // Three in a row out on one arm, and a ray straight at the middle one, square onto that board.
        for X in 0..<3 {
            Model.SetPiece(CubeCell(X, 3, 3), Model.NewPiece(Kind: 0))
        }
        let Toward = Board.Rotation.act([0, 0, 1])
        let Target = Board.Center + Board.Rotation.act(Board.CellPosition(CubeCell(1, 3, 3)))
        #expect(Board.HitsBoard(Origin: Target + Toward * 30, Direction: -Toward))
        Board.HandleTap(Origin: Target + Toward * 30, Direction: -Toward)
        #expect(Model.Score == 3)
    }

    /// The level board crosses both upright ones, and drops keep all three full however the board is turned.
    ///
    /// - Parameter Gravity: The direction of gravity, in board space.
    @Test(arguments: [SIMD3<Float>(0, -1, 0), [0.3, -0.9, 0.2], [1, 0, 0], [0, 0, -1], [0, 1, 0]])
    func ThreeBoardsStayFull(Gravity: SIMD3<Float>) {
        let Model = CubeModel(Width: 9, Height: 7, Depth: 9, ColorCount: 5, Seed: 7, IsPlus: true, HasLevelPlane: true)
        // The two upright boards, then what the level one adds to them.
        #expect(Model.SurfaceCells.count == (9 + 9 - 1) * 7 + (9 * 9 - (9 + 9 - 1)))
        #expect(IsFullAndUnique(Model))
        for _ in 0..<20 {
            guard let Group = Model.PlayableGroups().randomElement() else {
                Model.Shuffle()
                continue
            }
            Model.Remove(Group)
            for Move in Model.Drop(Gravity: Gravity) {
                #expect(Move.Path.allSatisfy { Model.IsSurface($0) })
            }
            #expect(IsFullAndUnique(Model))
        }
    }
}
