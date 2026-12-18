//
//  CubeModel.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The rules of the 3D cube, with no rendering.
///
/// The cube is a hollow box Width x Height x Depth cells. Only its surface holds pieces: six boards, one per face, that share their
/// edge and corner cells. Here that is one piece per surface cell, so shared pieces are the same color on every board, and a removal on
/// one side is seen on the other.
///
/// Gravity is the real, world one (down on screen, however the cube is turned), given to `Drop` in the cube's own space. A piece falls
/// to the neighboring surface cell that is most downhill, if that is downhill enough (`SlopeMin`) - so it runs down a face, round an
/// edge and onto the next face, and rests on a level face. A gap is filled by the piece above it falling in; a gap at the top is
/// filled by a new piece that falls in from the sky; a gap neither can reach is filled by a piece sliding in along the surface.
final class CubeModel {
    /// The fewest touching pieces that can be removed.
    static let MinimumGroupSize = 3
    private static let MaxRounds = 400
    /// A neighboring cell is downhill enough to fall to when its direction's alignment with gravity is above this.
    private static let SlopeMin: Float = 0.35
    /// A cell faces the sky when its outward direction's alignment with up is at least this.
    private static let SkyMin: Float = 0.2
    /// A tiny tilt added to gravity when sliding along level surfaces, so there is always one way along a level face.
    private static let SlideTilt = SIMD3<Float>(0.0123, 0.0071, 0.0097)
    private static let MaxShuffleAttempts = 3
    private static let MaxDealAttempts = 200
    /// The allowed width, height and depth.
    static let DimensionRange = 3...15
    /// The steps to a cell's six neighbors.
    static let Neighbors = [CubeCell(1, 0, 0), CubeCell(-1, 0, 0), CubeCell(0, 1, 0), CubeCell(0, -1, 0), CubeCell(0, 0, 1), CubeCell(0, 0, -1)]

    enum Face: Int, CaseIterable {
        case Front, Back, Left, Right, Top, Bottom

        /// The face's outward direction.
        var Normal: SIMD3<Float> {
            switch self {
            case .Front: [0, 0, 1]
            case .Back: [0, 0, -1]
            case .Left: [-1, 0, 0]
            case .Right: [1, 0, 0]
            case .Top: [0, 1, 0]
            case .Bottom: [0, -1, 0]
            }
        }
    }

    struct Entry {
        /// The cell the piece was in.
        let Cell: CubeCell
        /// The piece.
        let Piece: PieceData
    }

    /// A piece that moved or was created in a drop. A new piece's path starts at the cell it was created in; `Depth` says how many
    /// spawn rounds in it was created.
    struct Move {
        /// The piece that moved.
        let Piece: PieceData
        /// Every cell it passed through, first to last.
        let Path: [CubeCell]
        /// Whether the piece was newly created by this drop.
        let Spawned: Bool
        /// For a new piece, how many were created at the same place before it.
        let Depth: Int
    }

    struct Swap {
        /// The piece that moved.
        let Piece: PieceData
        /// The cell it left.
        let From: CubeCell
        /// The cell it went to.
        let To: CubeCell
    }

    /// Cells along X.
    let Width: Int
    /// Cells along Y.
    let Height: Int
    /// Cells along Z.
    let Depth: Int
    /// How many color groups are in play.
    let ColorCount: Int
    /// Instead of the surface of a box, two flat boards one piece thick that cross: one across X through the middle of Z, one
    /// across Z through the middle of X, sharing the upright column where they meet. The rules are the cube's.
    let IsPlus: Bool
    /// A plus with a third board lying level through its middle, crossing both of the others.
    let HasLevelPlane: Bool
    /// The Y index of the level board.
    var MiddleY: Int { Height / 2 }
    /// The X index of the upright board across Z on a plus.
    var MiddleX: Int { Width / 2 }
    /// The Z index of the upright board across X on a plus.
    var MiddleZ: Int { Depth / 2 }
    /// Pieces removed so far.
    private(set) var Score = 0
    private var Rng: SeededGenerator
    /// Surface cell -> piece. A cell with no entry is empty.
    private(set) var Cells: [CubeCell: PieceData] = [:]
    /// Every cell that holds a piece.
    private(set) var SurfaceCells: [CubeCell] = []
    private var NextId = 1
    private var Paths: [Int: [CubeCell]] = [:]
    private var PathPieces: [Int: PieceData] = [:]
    private var PathOrder: [Int] = []
    private var SpawnDepths: [Int: Int] = [:]

    /// Deals a new cube, or plus, of this size.
    ///
    /// - Parameters:
    ///   - Width: Cells along X.
    ///   - Height: Cells along Y.
    ///   - Depth: Cells along Z.
    ///   - ColorCount: How many color groups to use.
    ///   - Seed: The random seed, or 0 for a random one.
    ///   - IsPlus: Whether to make two crossing boards instead of a cube.
    ///   - HasLevelPlane: Whether a plus also has a level board through its middle.
    init(Width: Int, Height: Int, Depth: Int, ColorCount: Int, Seed: UInt64 = 0, IsPlus: Bool = false,
         HasLevelPlane: Bool = false) {
        self.IsPlus = IsPlus
        self.HasLevelPlane = IsPlus && HasLevelPlane
        let Range = Self.DimensionRange
        self.Width = min(max(Width, Range.lowerBound), Range.upperBound)
        self.Height = min(max(Height, Range.lowerBound), Range.upperBound)
        self.Depth = min(max(Depth, Range.lowerBound), Range.upperBound)
        self.ColorCount = min(max(ColorCount, 3), 8)
        Rng = SeededGenerator(Seed: Seed)
        for X in 0..<self.Width {
            for Y in 0..<self.Height {
                for Z in 0..<self.Depth where IsSurface(CubeCell(X, Y, Z)) {
                    SurfaceCells.append(CubeCell(X, Y, Z))
                }
            }
        }
        Deal()
    }

    // MARK: Cells and faces

    /// Whether `Cell` is one that holds a piece.
    ///
    /// - Parameter Cell: The cell.
    func IsSurface(_ Cell: CubeCell) -> Bool {
        if Cell.x < 0 || Cell.x >= Width || Cell.y < 0 || Cell.y >= Height || Cell.z < 0 || Cell.z >= Depth { return false }
        if IsPlus { return Cell.x == MiddleX || Cell.z == MiddleZ || (HasLevelPlane && Cell.y == MiddleY) }
        return Cell.x == 0 || Cell.x == Width - 1 || Cell.y == 0 || Cell.y == Height - 1 || Cell.z == 0 || Cell.z == Depth - 1
    }

    /// The piece in `Cell`, or nil.
    ///
    /// - Parameter Cell: The cell.
    func GetPiece(_ Cell: CubeCell) -> PieceData? {
        Cells[Cell]
    }

    /// Puts `Piece` in `Cell`, or empties it.
    ///
    /// - Parameters:
    ///   - Cell: The cell.
    ///   - Piece: The piece, or nil to empty the cell.
    func SetPiece(_ Cell: CubeCell, _ Piece: PieceData?) {
        Cells[Cell] = Piece
    }

    /// Whether a cell lies on a face's plane (edge cells lie on two faces, corners on three).
    ///
    /// - Parameters:
    ///   - Cell: The cell.
    ///   - Side: The face.
    func OnFace(_ Cell: CubeCell, _ Side: Face) -> Bool {
        // A plus has no outer faces to speak of: its "front" and "left" are its two boards, seen broadside.
        if IsPlus {
            switch Side {
            case .Front, .Back: return Cell.z == MiddleZ
            case .Left, .Right: return Cell.x == MiddleX
            case .Top: return Cell.y == (HasLevelPlane ? MiddleY : Height - 1)
            case .Bottom: return Cell.y == (HasLevelPlane ? MiddleY : 0)
            }
        }
        return switch Side {
        case .Front: Cell.z == Depth - 1
        case .Back: Cell.z == 0
        case .Left: Cell.x == 0
        case .Right: Cell.x == Width - 1
        case .Top: Cell.y == Height - 1
        case .Bottom: Cell.y == 0
        }
    }

    /// The direction a piece leaves a cell: out of the one face it is on, or out between the faces for an edge or corner.
    ///
    /// - Parameter Cell: The cell.
    func OutwardAt(_ Cell: CubeCell) -> SIMD3<Float> {
        // On a plus: the way to the open sides. The two sides of a board cancel, so in the middle of an arm this is zero.
        if IsPlus {
            var Open = SIMD3<Float>.zero
            for Offset in Self.Neighbors where !IsSurface(Cell &+ Offset) {
                Open += SIMD3<Float>(Offset)
            }
            return Open == .zero ? .zero : simd_normalize(Open)
        }
        var Sum = SIMD3<Float>.zero
        for Side in Face.allCases where OnFace(Cell, Side) {
            Sum += Side.Normal
        }
        return Sum == .zero ? [0, 0, 1] : simd_normalize(Sum)
    }

    /// The columns across a face.
    ///
    /// - Parameter Side: The face.
    func FaceCols(_ Side: Face) -> Int {
        Side == .Left || Side == .Right ? Depth : Width
    }

    /// The rows down a face.
    ///
    /// - Parameter Side: The face.
    func FaceRows(_ Side: Face) -> Int {
        Side == .Top || Side == .Bottom ? Depth : Height
    }

    /// The cell at (column, row) of a face's board. Row 0 is the side pieces enter from; a negative row is a cell just off the face.
    ///
    /// - Parameters:
    ///   - Side: The face.
    ///   - Col: The column across the face.
    ///   - Row: The row down the face.
    func FaceCell(_ Side: Face, _ Col: Int, _ Row: Int) -> CubeCell {
        switch Side {
        case .Front: CubeCell(Col, Height - 1 - Row, Depth - 1)
        case .Back: CubeCell(Width - 1 - Col, Height - 1 - Row, 0)
        case .Left: CubeCell(0, Height - 1 - Row, Col)
        case .Right: CubeCell(Width - 1, Height - 1 - Row, Depth - 1 - Col)
        case .Top: CubeCell(Col, Height - 1, Row)
        case .Bottom: CubeCell(Col, 0, Depth - 1 - Row)
        }
    }

    /// Whether `Cell` holds a piece and is on the face.
    ///
    /// - Parameters:
    ///   - Side: The face.
    ///   - Cell: The cell.
    func FaceHasCell(_ Side: Face, _ Cell: CubeCell) -> Bool {
        IsSurface(Cell) && OnFace(Cell, Side)
    }

    /// How many pieces are on the face.
    ///
    /// - Parameter Side: The face.
    func PieceCountOnFace(_ Side: Face) -> Int {
        Cells.keys.count { OnFace($0, Side) }
    }

    // MARK: Making pieces

    /// A new piece with its own id.
    ///
    /// - Parameter Kind: The color group.
    func NewPiece(Kind: Int) -> PieceData {
        let Piece = PieceData(Id: NextId, Kind: Kind)
        NextId += 1
        return Piece
    }

    /// A random color group.
    private func RandomKind() -> Int {
        Int.random(in: 0..<ColorCount, using: &Rng)
    }

    // MARK: Setup

    /// Fills the board, trying again until there is a group to remove.
    private func Deal() {
        for _ in 0..<Self.MaxDealAttempts {
            FillRandom()
            if HasPlayableGroup { return }
        }
        ForceGroup()
    }

    /// Fills every cell with a random piece.
    private func FillRandom() {
        Cells.removeAll()
        for Cell in SurfaceCells {
            SetPiece(Cell, NewPiece(Kind: RandomKind()))
        }
    }

    /// Last resort for a deal with no group: paint three in a row along the top.
    private func ForceGroup() {
        let Kind = RandomKind()
        for Step in 0..<3 {
            let Cell = IsPlus ? CubeCell(MiddleX, Step, MiddleZ) : CubeCell(Step, Height - 1, 1)
            SetPiece(Cell, NewPiece(Kind: Kind))
        }
    }

    // MARK: Groups

    /// The group of same-colored pieces touching `Start` along a side (across edges too), or empty if there is no piece there.
    ///
    /// - Parameter Start: The cell to start from.
    func GroupAt(_ Start: CubeCell) -> [CubeCell] {
        guard let First = GetPiece(Start) else { return [] }
        var Result: [CubeCell] = []
        var Seen: Set<CubeCell> = [Start]
        var Stack = [Start]
        while let Cell = Stack.popLast() {
            Result.append(Cell)
            for Offset in Self.Neighbors {
                let Next = Cell &+ Offset
                if !Seen.contains(Next), let Other = GetPiece(Next), Other.Kind == First.Kind {
                    Seen.insert(Next)
                    Stack.append(Next)
                }
            }
        }
        return Result
    }

    /// Every set of touching pieces of one color.
    func FindGroups() -> [[CubeCell]] {
        var Groups: [[CubeCell]] = []
        var Seen: Set<CubeCell> = []
        for Cell in SurfaceCells where !Seen.contains(Cell) && GetPiece(Cell) != nil {
            let Group = GroupAt(Cell)
            Seen.formUnion(Group)
            Groups.append(Group)
        }
        return Groups
    }

    /// The groups large enough to remove.
    func PlayableGroups() -> [[CubeCell]] {
        FindGroups().filter { $0.count >= Self.MinimumGroupSize }
    }

    /// Whether there is any group to remove.
    var HasPlayableGroup: Bool { !PlayableGroups().isEmpty }

    // MARK: Removal

    /// Clears a group (3+ pieces only). Returns each piece taken off, or nothing if it was too small.
    ///
    /// - Parameter Group: The cells to empty.
    @discardableResult
    func Remove(_ Group: [CubeCell]) -> [Entry] {
        var Removed: [Entry] = []
        guard Group.count >= Self.MinimumGroupSize else { return Removed }
        for Cell in Group {
            guard let Piece = GetPiece(Cell) else { continue }
            Removed.append(Entry(Cell: Cell, Piece: Piece))
            SetPiece(Cell, nil)
        }
        Score += Removed.count
        return Removed
    }

    // MARK: Gravity and refill

    /// Starts recording the path of `Piece` at `Cell`.
    ///
    /// - Parameters:
    ///   - Piece: The piece that moves.
    ///   - Cell: The cell it starts in.
    private func StartPath(_ Piece: PieceData, _ Cell: CubeCell) {
        PathOrder.append(Piece.Id)
        Paths[Piece.Id] = [Cell]
        PathPieces[Piece.Id] = Piece
    }

    /// Adds one step to the path of `Piece`.
    ///
    /// - Parameters:
    ///   - Piece: The piece that moves.
    ///   - From: The cell it leaves.
    ///   - To: The cell it goes to.
    private func RecordMove(_ Piece: PieceData, _ From: CubeCell, _ To: CubeCell) {
        if Paths[Piece.Id] == nil { StartPath(Piece, From) }
        Paths[Piece.Id]?.append(To)
    }

    /// For each surface cell, the neighboring surface cells a piece could fall into it from, best first. A cell with none is as high
    /// as it gets, and nothing can fall into it. Falling always goes to a lower cell, so it cannot go round in a circle.
    ///
    /// - Parameter Down: The direction of gravity, in cube space.
    private func BuildFeeders(_ Down: SIMD3<Float>) -> [CubeCell: [CubeCell]] {
        var Feeders: [CubeCell: [CubeCell]] = [:]
        for Cell in SurfaceCells {
            var Options: [(Alignment: Float, Source: CubeCell)] = []
            for Offset in Self.Neighbors {
                let Alignment = simd_dot(SIMD3<Float>(Offset), Down)
                if Alignment > Self.SlopeMin && IsSurface(Cell &- Offset) {
                    Options.append((Alignment, Cell &- Offset))
                }
            }
            Feeders[Cell] = Options.sorted { $0.Alignment > $1.Alignment }.map(\.Source)
        }
        return Feeders
    }

    /// Whether a cell faces the sky, so a new piece can fall onto it from above.
    ///
    /// - Parameters:
    ///   - Cell: The cell.
    ///   - Up: The direction opposite gravity.
    func IsExposed(_ Cell: CubeCell, Up: SIMD3<Float>) -> Bool {
        if IsPlus {
            return Self.Neighbors.contains { !IsSurface(Cell &+ $0) && simd_dot(Up, SIMD3<Float>($0)) >= Self.SkyMin }
        }
        return simd_dot(Up, OutwardAt(Cell)) >= Self.SkyMin
    }

    /// Every empty cell takes the piece that can fall into it from above, lowest cells first so a whole column drops in one pass,
    /// until a pass moves nothing.
    ///
    /// - Parameters:
    ///   - Feeders: The cells that can feed each cell.
    ///   - Order: The order in which to fill cells.
    private func Settle(_ Feeders: [CubeCell: [CubeCell]], _ Order: [CubeCell]) -> Int {
        var MoveCount = 0
        var Changed = true
        while Changed {
            Changed = false
            for Cell in Order where Cells[Cell] == nil {
                for Source in Feeders[Cell] ?? [] {
                    guard let Piece = GetPiece(Source) else { continue }
                    SetPiece(Source, nil)
                    SetPiece(Cell, Piece)
                    RecordMove(Piece, Source, Cell)
                    Changed = true
                    MoveCount += 1
                    break
                }
            }
        }
        return MoveCount
    }

    /// A new piece in every empty top cell. `Round` counts the spawn rounds so far. Returns how many.
    ///
    /// - Parameters:
    ///   - Sources: The cells where new pieces may appear.
    ///   - Round: Which round of the drop this is.
    private func SpawnAtSources(_ Sources: [CubeCell], _ Round: Int) -> Int {
        var Spawned = 0
        for Cell in Sources where Cells[Cell] == nil {
            let Piece = NewPiece(Kind: RandomKind())
            SetPiece(Cell, Piece)
            StartPath(Piece, Cell)
            SpawnDepths[Piece.Id] = Round
            Spawned += 1
        }
        return Spawned
    }

    /// A gap that nothing can fall into and that does not face the sky is filled by a piece that slides in along the surface from a
    /// neighbor that is not lower than it. Each cell moves at most once a pass. Returns how many moves it made.
    ///
    /// - Parameters:
    ///   - Down: The direction of gravity.
    ///   - Up: The direction opposite gravity.
    private func SlideIntoGaps(_ Down: SIMD3<Float>, _ Up: SIMD3<Float>) -> Int {
        let Weak = simd_normalize(Down + Self.SlideTilt)
        var Taken: Set<CubeCell> = []
        var MoveCount = 0
        for Cell in SurfaceCells {
            if Cells[Cell] != nil || Taken.contains(Cell) || IsExposed(Cell, Up: Up) { continue }
            var BestAlignment: Float = 0
            var Best = CubeCell.zero
            for Offset in Self.Neighbors {
                let Source = Cell &- Offset
                if !IsSurface(Source) || Taken.contains(Source) || Cells[Source] == nil || IsExposed(Source, Up: Up) { continue }
                let Alignment = simd_dot(SIMD3<Float>(Offset), Weak)
                if Alignment > BestAlignment {
                    BestAlignment = Alignment
                    Best = Source
                }
            }
            guard BestAlignment > 0, let Piece = GetPiece(Best) else { continue }
            SetPiece(Best, nil)
            SetPiece(Cell, Piece)
            RecordMove(Piece, Best, Cell)
            Taken.insert(Cell)
            Taken.insert(Best)
            MoveCount += 1
        }
        return MoveCount
    }

    /// Closes every gap under `Gravity` (a direction in the cube's own space) until the surface is full.
    ///
    /// - Parameter Gravity: The direction of gravity, in cube space.
    @discardableResult
    func Drop(Gravity: SIMD3<Float> = [0, -1, 0]) -> [Move] {
        Paths.removeAll()
        PathPieces.removeAll()
        PathOrder.removeAll()
        SpawnDepths.removeAll()
        let Down = simd_normalize(Gravity)
        let Up = -Down
        let Feeders = BuildFeeders(Down)
        let Sources = SurfaceCells.filter { (Feeders[$0]?.isEmpty ?? true) && IsExposed($0, Up: Up) }
        let Order = SurfaceCells.sorted { simd_dot(SIMD3<Float>($0), Down) > simd_dot(SIMD3<Float>($1), Down) }
        var SpawnRound = 0
        for _ in 0..<Self.MaxRounds {
            let Moved = Settle(Feeders, Order)
            let Spawned = SpawnAtSources(Sources, SpawnRound)
            if Spawned > 0 { SpawnRound += 1 }
            if Moved > 0 || Spawned > 0 { continue }
            if SlideIntoGaps(Down, Up) == 0 { break }
        }
        // A gap that nothing could reach at all: a piece grows there.
        _ = SpawnAtSources(SurfaceCells, 0)
        return PathOrder.compactMap { Id in
            guard let Piece = PathPieces[Id], let Path = Paths[Id] else { return nil }
            return Move(Piece: Piece, Path: Path, Spawned: SpawnDepths[Id] != nil, Depth: SpawnDepths[Id] ?? 0)
        }
    }

    // MARK: No moves

    /// Shuffles the pieces among their cells (up to 3 tries), then deals fresh ones if none of those tries has a playable group.
    @discardableResult
    func Shuffle() -> (Redealt: Bool, Moves: [Swap]) {
        let OpenCells = SurfaceCells.filter { GetPiece($0) != nil }
        let Pieces = OpenCells.compactMap { GetPiece($0) }
        for _ in 0..<Self.MaxShuffleAttempts {
            let Order = Array(Pieces.indices).shuffled(using: &Rng)
            for Index in OpenCells.indices {
                SetPiece(OpenCells[Index], Pieces[Order[Index]])
            }
            if HasPlayableGroup {
                return (false, OpenCells.indices.map { Swap(Piece: Pieces[Order[$0]], From: OpenCells[Order[$0]], To: OpenCells[$0]) })
            }
        }
        Deal()
        return (true, [])
    }
}
