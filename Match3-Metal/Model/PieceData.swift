//
//  PieceData.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// One piece on a board (the 2D board or the cube).
final class PieceData {
    /// Tells pieces apart for as long as they live.
    let Id: Int
    /// The piece's group (its color).
    let Kind: Int
    /// A countdown (levels only): every time a group touching the piece along a side is removed it goes down by one, and the piece is
    /// removed itself when it reaches 0. 0 means the piece has no countdown. (Blockers are not pieces and never count down.)
    var Count: Int

    /// A piece of group `Kind`, with a countdown if `Count` is above 0.
    ///
    /// - Parameters:
    ///   - Id: The piece's own number.
    ///   - Kind: Its color group.
    ///   - Count: Its countdown, or 0 for none.
    init(Id: Int, Kind: Int, Count: Int = 0) {
        self.Id = Id
        self.Kind = Kind
        self.Count = max(Count, 0)
    }
}
