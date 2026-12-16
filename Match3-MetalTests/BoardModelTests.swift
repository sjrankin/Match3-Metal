//
//  BoardModelTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Testing
@testable import Match3_Metal

@MainActor
struct BoardModelTests {
    /// Two touching pieces are not a group; three are.
    @Test func GroupsNeedThreeTouchingPieces() {
        let Model = BoardModel(Width: 5, Height: 5, ColorCount: 8, Seed: 1)
        for Col in 0..<5 {
            for Row in 0..<5 {
                Model.SetPiece(Col, Row, Model.NewPiece(Kind: (Col + Row * 2) % 5))
            }
        }
        Model.SetPiece(0, 0, Model.NewPiece(Kind: 7))
        Model.SetPiece(1, 0, Model.NewPiece(Kind: 7))
        #expect(Model.GroupAt(0, 0).count == 2)
        #expect(Model.Remove(Model.GroupAt(0, 0)).isEmpty)
        Model.SetPiece(2, 0, Model.NewPiece(Kind: 7))
        #expect(Model.Remove(Model.GroupAt(0, 0)).count == 3)
        #expect(Model.Score == 3)
        Model.SetPiece(0, 4, Model.NewPiece(Kind: 6))
        Model.SetPiece(1, 3, Model.NewPiece(Kind: 6))
        #expect(Model.GroupAt(0, 4).count == 1, "diagonal pieces do not connect")
    }

    /// Removals refill the whole board whichever way gravity points.
    ///
    /// - Parameters:
    ///   - Direction: The direction pieces fall.
    ///   - Blockers: How many Blockers are on the board.
    @Test(arguments: Directions, [0, 8])
    func DropsRefillTheBoard(Direction: GridCell, Blockers: Int) {
        let Model = BoardModel(Width: 11, Height: 11, ColorCount: 5, BlockerCount: Blockers, Seed: 11)
        Model.GravityDir = Direction
        let Layout = Model.BlockerCells
        for _ in 0..<40 {
            guard let Group = Model.PlayableGroups().randomElement() else {
                Model.Shuffle()
                continue
            }
            Model.Remove(Group)
            for Move in Model.Drop() {
                #expect(Move.Path.last.flatMap { Model.GetPiece($0) } === Move.Piece)
            }
            #expect(Model.EveryFillableCellFull)
            #expect(Model.Queue.isEmpty)
        }
        #expect(Model.BlockerCells == Layout)
        if Blockers == 0 { #expect(Model.PieceCount == 121) }
    }

    /// Boards with cut-out cells still end each drop full.
    ///
    /// - Parameters:
    ///   - Name: The layout's name.
    ///   - Direction: The direction pieces fall.
    @Test(arguments: ["Diamond", "Cross", "Hourglass", "Heart", "Ring", "Octagon"], Directions)
    func GapBoardsEndFull(Name: String, Direction: GridCell) throws {
        let Layout = try #require(BoardLayout.Named(Name))
        let Model = BoardModel(Width: Layout.Size.x, Height: Layout.Size.y, ColorCount: 5, Seed: 9, PresetGaps: Layout.Gaps)
        Model.GravityDir = Direction
        for _ in 0..<25 {
            guard let Group = Model.PlayableGroups().randomElement() else {
                Model.Shuffle()
                continue
            }
            Model.Remove(Group)
            Model.Drop()
            #expect(Layout.Gaps.allSatisfy { Model.GetPiece($0) == nil })
        }
        #expect(Model.PieceCount == Layout.Size.x * Layout.Size.y - Layout.Gaps.count)
    }

    /// Moving Blockers never splits the board or loses pieces.
    ///
    /// - Parameter Seed: The random seed.
    @Test(arguments: [UInt64(5), 6, 7, 8])
    func MovedBlockersKeepTheBoardConnected(Seed: UInt64) {
        let Model = BoardModel(Width: 11, Height: 11, ColorCount: 5, BlockerCount: 3, Seed: Seed)
        let Pieces = Model.PieceCount
        let Result = Model.RelocateBlockers()
        #expect(Model.BlockerCells.count == 3)
        #expect(Model.OpenCellsConnected)
        #expect(Model.PieceCount == Pieces - Result.Gone.count)
        Model.Drop()
        #expect(Model.EveryFillableCellFull)
    }

    /// Removing a group counts down the numbered pieces beside it.
    @Test func CountdownsGoDownBesideARemovedGroup() throws {
        let Model = BoardModel(Width: 5, Height: 5, ColorCount: 4, Seed: 1)
        for Col in 0..<5 {
            for Row in 0..<5 {
                Model.SetPiece(Col, Row, Model.NewPiece(Kind: (Col + Row) % 2 + 2))
            }
        }
        for Cell in [GridCell(0, 0), GridCell(1, 0), GridCell(0, 1)] {
            Model.SetPiece(Cell.x, Cell.y, Model.NewPiece(Kind: 0))
        }
        let Touching = try #require(Model.GetPiece(1, 1))
        Touching.Count = 2
        let Fuse = try #require(Model.GetPiece(2, 0))
        Fuse.Count = 1
        #expect(Model.Remove(Model.GroupAt(0, 0)).count == 3)
        #expect(Touching.Count == 1)
        #expect(Model.GetPiece(2, 0) == nil)
        #expect(Model.LastExpired.count == 1)
    }
}
