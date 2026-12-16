//
//  TestSupport.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/14/26.
//

import Foundation
@testable import Match3_Metal

/// The four directions gravity can point on the flat board.
nonisolated let Directions = [GridCell(0, 1), GridCell(0, -1), GridCell(1, 0), GridCell(-1, 0)]

extension BoardModel {
    /// How many pieces are on the board.
    var PieceCount: Int {
        (0..<Width).reduce(0) { Total, Col in Total + (0..<Height).count { GetPiece(Col, $0) != nil } }
    }

    /// The cells holding Blockers.
    var BlockerCells: [GridCell] {
        (0..<Width).flatMap { Col in (0..<Height).filter { IsBlocker(Col, $0) }.map { GridCell(Col, $0) } }
    }

    /// Every cell that can be refilled holds a piece (cells a Blocker seals off may wait for a neighbor).
    var EveryFillableCellFull: Bool {
        (0..<VirtualWidth).allSatisfy { Col in
            (0..<VirtualHeight).allSatisfy { Row in
                VBlocker(Col, Row) || VGap(Col, Row) || VGet(Col, Row) != nil || ColumnSealed(Col, Row)
            }
        }
    }
}

/// A level library reading only the app's own files, saving nothing where the player's data is.
func TestLibrary() -> LevelLibrary {
    let Folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    return LevelLibrary(UserDirectory: Folder.appending(path: "Levels"), StatsURL: Folder.appending(path: "Stats.json"))
}
