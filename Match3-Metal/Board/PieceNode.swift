import simd

/// A piece as it is drawn: where it is in its board's own space, and how it is turned and scaled.
final class PieceNode {
    let Id: Int
    let Kind: Int
    var Position: SIMD3<Float>
    var Rotation = simd_quatf.Identity
    var Scale: Float = 1
    /// Which sides are joined to a same-colored neighbor (bits: +X 1, -X 2, +Y 4, -Y 8, +Z 16, -Z 32).
    var JoinMask = 0
    /// The countdown shown on the piece; 0 for none.
    var Count = 0
    var Hinted = false

    init(Piece: PieceData, Position: SIMD3<Float>) {
        Id = Piece.Id
        Kind = Piece.Kind
        Count = Piece.Count
        self.Position = Position
    }

    var LocalMatrix: simd_float4x4 {
        simd_float4x4(Position: Position, Rotation: Rotation, Scale: .init(repeating: Scale))
    }
}
