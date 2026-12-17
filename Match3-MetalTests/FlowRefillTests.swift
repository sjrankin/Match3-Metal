//
//  FlowRefillTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct FlowRefillTests {
    /// New pieces from one source have to come in one behind another, never on top of or through each other.
    ///
    /// - Parameter Direction: Which way the columns flow.
    @Test(arguments: [1, -1])
    func RefillingPiecesStayInLine(Direction: Int) {
        let Model = BoardModel(Width: 3, Height: 6, ColorCount: 4, Seed: 1)
        let Flow = FlowField(Width: 3, Height: 6)
        for Col in 0..<3 {
            for Row in 0..<6 {
                Flow.Dirs[Col][Row] = GridCell(0, Direction)
            }
        }
        Model.Flow = Flow
        // Empty the three cells at the downstream end of every column.
        for Col in 0..<3 {
            for Depth in 0..<3 {
                Model.SetPiece(Col, Direction > 0 ? 5 - Depth : Depth, nil)
            }
        }
        let Moves = Model.Drop()
        let Paths = Moves.map { Move in Move.Path.map { SIMD3<Float>(Float($0.x), Float($0.y), 0) } }
        let End = Moves.compactMap(\.Times.last).max() ?? 0
        #expect(Moves.count == 18)
        #expect(Moves.allSatisfy { $0.Times.count == $0.Path.count })
        for Half in 0...(End * 2) {
            let Time = Float(Half) / 2
            var Seen: [SIMD3<Float>] = []
            for (Move, Points) in zip(Moves, Paths) where Time >= Float(Move.Times[0]) {
                let Here = Points.Position(At: Time, Arrivals: Move.Times.map(Float.init), StepTime: 1)
                #expect(Seen.allSatisfy { simd_distance($0, Here) > 0.99 }, "two pieces overlap at step \(Time)")
                Seen.append(Here)
            }
        }
    }
}
