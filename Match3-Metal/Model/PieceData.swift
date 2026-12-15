/// One piece on a board (the 2D board or the cube).
final class PieceData {
    let Id: Int
    /// The piece's group (its color).
    let Kind: Int
    /// A countdown (levels only): every time a group touching the piece along a side is removed it goes down by one, and the piece is
    /// removed itself when it reaches 0. 0 means the piece has no countdown. (Blockers are not pieces and never count down.)
    var Count: Int

    init(Id: Int, Kind: Int, Count: Int = 0) {
        self.Id = Id
        self.Kind = Kind
        self.Count = max(Count, 0)
    }
}
