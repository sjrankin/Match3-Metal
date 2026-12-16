//
//  PieceNode.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import simd

/// A piece as it is drawn: where it is in its board's own space, and how it is turned and scaled.
final class PieceNode {
    /// The piece's id.
    let Id: Int
    /// The piece's color group.
    let Kind: Int
    /// Where it is, in board space.
    var Position: SIMD3<Float>
    /// How it is turned.
    var Rotation = simd_quatf.Identity
    /// Its size, as a multiple of normal.
    var Scale: Float = 1
    /// Which sides are joined to a same-colored neighbor (bits: +X 1, -X 2, +Y 4, -Y 8, +Z 16, -Z 32).
    var JoinMask = 0
    /// The countdown shown on the piece; 0 for none.
    var Count = 0
    /// Whether it is part of the hint.
    var Hinted = false

    /// A node for `Piece` at `Position`.
    ///
    /// - Parameters:
    ///   - Piece: The piece the node stands for.
    ///   - Position: Where it starts, in board space.
    init(Piece: PieceData, Position: SIMD3<Float>) {
        Id = Piece.Id
        Kind = Piece.Kind
        Count = Piece.Count
        self.Position = Position
    }

    /// The transform from the piece to the board.
    var LocalMatrix: simd_float4x4 {
        simd_float4x4(Position: Position, Rotation: Rotation, Scale: .init(repeating: Scale))
    }
}
