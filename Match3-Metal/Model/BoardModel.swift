//
//  BoardModel.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// The rules of the 2D board, with no rendering: groups of 3+ same-colored pieces clear, the rest fall (straight down, and diagonally
/// only around Blockers), and every gap is refilled from above.
///
/// Cells are addressed (column, row), row 0 at the top. Gravity can point any of four ways (`GravityDir`) - it is down as the user
/// sees the board, however it is turned - so everything about falling is worked out in a "virtual" frame in which gravity always
/// points toward increasing virtual rows (`ToReal` maps a virtual cell to a real one). New pieces queue in `Queue` at virtual rows
/// above the board (row < 0) before falling in.
final class BoardModel {
    /// The fewest touching pieces that can be removed.
    static let MinimumGroupSize = 3
    /// Whether levels may put countdowns on their pieces. Off for now: a level's numbered pieces are dealt as ordinary ones.
    static let CountdownsEnabled = false
    /// The steps to a cell's four neighbors.
    static let Neighbors = [GridCell(0, -1), GridCell(0, 1), GridCell(-1, 0), GridCell(1, 0)]
    private static let MaxRounds = 20
    private static let MaxShuffleAttempts = 3
    private static let MaxDealAttempts = 200

    /// A piece that was taken off the board, and where it was.
    struct Entry {
        /// The cell the piece was in.
        let Cell: GridCell
        /// The piece.
        let Piece: PieceData
    }

    /// A piece that moved or was created in a drop, with the cells it passed through (a new piece's path starts just off the board).
    struct Move {
        /// The piece that moved.
        let Piece: PieceData
        /// Every cell it passed through, first to last.
        let Path: [GridCell]
        /// When it reaches each cell of the path, counted in steps of the refill, and for the first cell when it appears there.
        /// Empty when every piece simply sets off at once.
        var Times: [Int] = []
    }

    /// A piece's flight in a shuffle.
    struct Swap {
        /// The piece that moved.
        let Piece: PieceData
        /// The cell it left.
        let From: GridCell
        /// The cell it went to.
        let To: GridCell
    }

    /// What `RelocateBlockers` did.
    struct Relocation {
        /// The cells the Blockers were in.
        var Old: [GridCell]
        /// The cells they are in now.
        var New: [GridCell]
        /// The pieces that were under them, which are removed.
        var Gone: [Entry]
    }

    /// A piece a level places itself.
    struct Preset {
        /// Where the piece starts.
        let Cell: GridCell
        /// Its color group.
        let Kind: Int
        /// Its countdown; 0 is none.
        var Count = 0
    }

    /// Columns on the board.
    let Width: Int
    /// Rows on the board.
    let Height: Int
    /// How many color groups are in play.
    let ColorCount: Int
    /// How many Blockers are on the board.
    private(set) var BlockerCount: Int
    /// Pieces removed so far.
    private(set) var Score = 0
    /// The source of random pieces.
    var Rng: SeededGenerator
    private let Pad: Int
    /// Cells[column][row].
    private var Cells: [[PieceData?]] = []
    /// Which way pieces fall, in real cell steps: (0, 1) is toward higher rows (down the board), (0, -1) up, (1, 0) toward higher
    /// columns, (-1, 0) toward lower ones. Set before a drop.
    var GravityDir = GridCell(0, 1)
    /// New pieces waiting off the board, keyed by virtual cell (row < 0).
    private(set) var Queue: [GridCell: PieceData] = [:]
    /// Blockers[column][row]. Placed once; never moved by a shuffle or a redeal.
    var Blockers: [[Bool]] = []
    /// Gaps[column][row]. An irregular board: a gap is a cell that is not part of the board. A gap above the first real cell of a column
    /// (as gravity points) is open air that new pieces fall through; a gap with real cells above it is solid, like a Blocker.
    private var Gaps: [[Bool]] = []
    /// How many cells are cut out of the board.
    private(set) var GapCount = 0
    /// A level's own flow (see `FlowField`); nil on the ordinary board where every column falls with gravity.
    var Flow: FlowField?
    private let PresetPieces: [Preset]
    /// Pieces whose countdown reached 0 in the last `Remove` (they are off the board too).
    private(set) var LastExpired: [Entry] = []
    /// Pieces whose countdown only went down by one in the last `Remove`.
    private(set) var LastTicked: [Entry] = []
    private var NextId = 1
    /// Which side a piece tries first when it can go either way at a cell; flips each time it is used.
    var FlipToggles: [GridCell: Bool] = [:]
    /// Piece id -> the cells it passes through during the current drop (the first entry is where it started).
    var Paths: [Int: [GridCell]] = [:]
    /// The piece that goes with each path being recorded, by id.
    var PathPieces: [Int: PieceData] = [:]
    /// The step of the refill being worked out, while the refill is one that times its moves (see `Move.Times`).
    var PathStep: Int?
    /// The times that go with each path, by piece id.
    private var PathTimes: [Int: [Int]] = [:]
    /// The order pieces first moved in, so results come out in a repeatable order.
    private var PathOrder: [Int] = []

    /// Deals a new board of this size with the given Blockers, gaps, preset pieces and flow.
    ///
    /// - Parameters:
    ///   - Width: Columns on the board.
    ///   - Height: Rows on the board.
    ///   - ColorCount: How many color groups to use.
    ///   - BlockerCount: How many Blockers to place.
    ///   - Seed: The random seed, or 0 for a random one.
    ///   - PresetBlockers: Cells that must start with a Blocker.
    ///   - PresetGaps: Cells cut out of the board.
    ///   - PresetPieces: Pieces that must start in given cells.
    ///   - Flow: The level's own flow, or nil to fall under gravity.
    init(Width: Int, Height: Int, ColorCount: Int, BlockerCount: Int = 0, Seed: UInt64 = 0, PresetBlockers: [GridCell] = [],
         PresetGaps: [GridCell] = [], PresetPieces: [Preset] = [], Flow: FlowField? = nil) {
        self.Width = max(Width, 3)
        self.Height = max(Height, 3)
        self.ColorCount = min(max(ColorCount, 3), 8)
        self.BlockerCount = max(BlockerCount, 0)
        Pad = max(self.Width, self.Height)
        Rng = SeededGenerator(Seed: Seed)
        self.PresetPieces = PresetPieces
        self.Flow = Flow
        PlaceGaps(PresetGaps)
        PlaceBlockers(PresetBlockers)
        Deal()
    }

    // MARK: Cell access

    /// Whether the cell is within the board's rectangle.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    func InBoard(_ Col: Int, _ Row: Int) -> Bool {
        Col >= 0 && Col < Width && Row >= 0 && Row < Height
    }

    /// The piece in a cell, or nil if it is empty or off the board.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    func GetPiece(_ Col: Int, _ Row: Int) -> PieceData? {
        InBoard(Col, Row) ? Cells[Col][Row] : nil
    }

    /// The piece in `Cell`, or nil.
    ///
    /// - Parameter Cell: The cell.
    func GetPiece(_ Cell: GridCell) -> PieceData? {
        GetPiece(Cell.x, Cell.y)
    }

    /// Puts `Piece` in a cell, or empties it.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    ///   - Piece: The piece, or nil to empty the cell.
    func SetPiece(_ Col: Int, _ Row: Int, _ Piece: PieceData?) {
        Cells[Col][Row] = Piece
    }

    /// Whether a Blocker is in the cell.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    func IsBlocker(_ Col: Int, _ Row: Int) -> Bool {
        InBoard(Col, Row) && Blockers[Col][Row]
    }

    /// Whether the cell is a gap (not part of an irregular board). Off the rectangle counts as a gap.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    func IsGap(_ Col: Int, _ Row: Int) -> Bool {
        !InBoard(Col, Row) || Gaps[Col][Row]
    }

    /// Whether a piece can ever stand on the cell: on the board, not a gap and not a Blocker.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    func IsOpen(_ Col: Int, _ Row: Int) -> Bool {
        InBoard(Col, Row) && !Gaps[Col][Row] && !Blockers[Col][Row]
    }

    // MARK: Virtual cells (gravity always toward increasing virtual row)

    /// Columns as seen with gravity pointing down.
    var VirtualWidth: Int { GravityDir.y != 0 ? Width : Height }
    /// Rows as seen with gravity pointing down.
    var VirtualHeight: Int { GravityDir.y != 0 ? Height : Width }

    /// The real cell for a virtual one; not clamped, so a queued cell (row < 0) maps to a place just off the board.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    func ToReal(_ VCol: Int, _ VRow: Int) -> GridCell {
        if GravityDir == GridCell(0, 1) { return GridCell(VCol, VRow) }
        if GravityDir == GridCell(0, -1) { return GridCell(VCol, Height - 1 - VRow) }
        if GravityDir == GridCell(1, 0) { return GridCell(VRow, VCol) }
        return GridCell(Width - 1 - VRow, VCol)
    }

    /// Whether a gravity-aligned position is on the board or in the queue above it.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    private func VInRange(_ VCol: Int, _ VRow: Int) -> Bool {
        VCol >= 0 && VCol < VirtualWidth && VRow >= -Pad && VRow < VirtualHeight
    }

    /// The piece at a gravity-aligned position, the queue included.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    func VGet(_ VCol: Int, _ VRow: Int) -> PieceData? {
        guard VInRange(VCol, VRow) else { return nil }
        if VRow < 0 { return Queue[GridCell(VCol, VRow)] }
        let Real = ToReal(VCol, VRow)
        return Cells[Real.x][Real.y]
    }

    /// Puts a piece at a gravity-aligned position.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    ///   - Piece: The piece, or nil to empty the position.
    private func VSet(_ VCol: Int, _ VRow: Int, _ Piece: PieceData?) {
        if VRow < 0 {
            Queue[GridCell(VCol, VRow)] = Piece
            return
        }
        let Real = ToReal(VCol, VRow)
        Cells[Real.x][Real.y] = Piece
    }

    /// Whether a gravity-aligned position is on the board itself.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    private func VOnBoard(_ VCol: Int, _ VRow: Int) -> Bool {
        VCol >= 0 && VCol < VirtualWidth && VRow >= 0 && VRow < VirtualHeight
    }

    /// Whether a Blocker is at a gravity-aligned position.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    func VBlocker(_ VCol: Int, _ VRow: Int) -> Bool {
        guard VOnBoard(VCol, VRow) else { return false }
        let Real = ToReal(VCol, VRow)
        return Blockers[Real.x][Real.y]
    }

    /// Whether a gravity-aligned position is cut out of the board.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    func VGap(_ VCol: Int, _ VRow: Int) -> Bool {
        guard VOnBoard(VCol, VRow) else { return false }
        let Real = ToReal(VCol, VRow)
        return Gaps[Real.x][Real.y]
    }

    /// Whether a gap cell is open air: every cell above it in its column is a gap too, so pieces fall through it from the queue.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    private func VAir(_ VCol: Int, _ VRow: Int) -> Bool {
        guard VGap(VCol, VRow) else { return false }
        for K in 0..<max(VRow, 0) where !VGap(VCol, K) {
            return false
        }
        return true
    }

    /// Something a falling piece cannot enter or pass: a Blocker, or a gap with real cells above it.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    private func VSolid(_ VCol: Int, _ VRow: Int) -> Bool {
        VBlocker(VCol, VRow) || (VGap(VCol, VRow) && !VAir(VCol, VRow))
    }

    /// A cell a piece could move into right now: on the board or in the queue off it, not solid, and empty.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    private func CanEnter(_ VCol: Int, _ VRow: Int) -> Bool {
        VInRange(VCol, VRow) && !VSolid(VCol, VRow) && VGet(VCol, VRow) == nil
    }

    /// Whether a Blocker (or a gap under real cells) sits at or above `VRow` in the column, so nothing can ever be refilled into that
    /// cell from above.
    ///
    /// - Parameters:
    ///   - VCol: The gravity-aligned column.
    ///   - VRow: The gravity-aligned row.
    func ColumnSealed(_ VCol: Int, _ VRow: Int) -> Bool {
        let Last = min(VRow, VirtualHeight - 1)
        guard Last >= 0 else { return false }
        return (0...Last).contains { VSolid(VCol, $0) }
    }

    /// A new piece with its own id.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - Count: The countdown, or 0 for none.
    func NewPiece(Kind: Int, Count: Int = 0) -> PieceData {
        let Piece = PieceData(Id: NextId, Kind: Kind, Count: Count)
        NextId += 1
        return Piece
    }

    /// A random color group.
    func RandomKind() -> Int {
        Int.random(in: 0..<ColorCount, using: &Rng)
    }

    /// Empties every cell and the queue.
    func ClearCells() {
        Cells = Array(repeating: Array(repeating: nil, count: Height), count: Width)
        Queue.removeAll()
    }

    // MARK: Setup

    /// Marks the gap cells of an irregular board; none for an ordinary rectangle.
    ///
    /// - Parameter Preset: Cells to cut out.
    private func PlaceGaps(_ Preset: [GridCell]) {
        Gaps = Array(repeating: Array(repeating: false, count: Height), count: Width)
        GapCount = 0
        for Cell in Preset where InBoard(Cell.x, Cell.y) && !Gaps[Cell.x][Cell.y] {
            Gaps[Cell.x][Cell.y] = true
            GapCount += 1
        }
    }

    /// Places up to `BlockerCount` Blockers at random, only where the areas of play stay as they are - or, when `Preset` is given,
    /// exactly on those cells (a level's).
    ///
    /// - Parameter Preset: Cells that must hold a Blocker.
    private func PlaceBlockers(_ Preset: [GridCell] = []) {
        Blockers = Array(repeating: Array(repeating: false, count: Height), count: Width)
        if !Preset.isEmpty {
            for Cell in Preset where IsOpen(Cell.x, Cell.y) {
                Blockers[Cell.x][Cell.y] = true
            }
            BlockerCount = Preset.count
            return
        }
        // Random Blockers never cut an area of play in two.
        let BaseRegions = RegionCount
        var Placed = 0
        var Tries = 0
        while Placed < BlockerCount && Tries < 500 {
            Tries += 1
            let Col = Int.random(in: 0..<Width, using: &Rng)
            let Row = Int.random(in: 0..<Height, using: &Rng)
            if Blockers[Col][Row] || Gaps[Col][Row] { continue }
            Blockers[Col][Row] = true
            if RegionCount <= BaseRegions {
                Placed += 1
            } else {
                Blockers[Col][Row] = false
            }
        }
    }

    /// Malicious: puts the Blockers somewhere else (the same number, at random, without cutting an area of play in two). A piece on a
    /// cell that is now a Blocker is taken off the board; the cells the Blockers left are empty, so the next `Drop` fills them.
    func RelocateBlockers() -> Relocation {
        var Result = Relocation(Old: [], New: [], Gone: [])
        for Col in 0..<Width {
            for Row in 0..<Height where Blockers[Col][Row] {
                Result.Old.append(GridCell(Col, Row))
            }
        }
        PlaceBlockers()
        for Col in 0..<Width {
            for Row in 0..<Height where Blockers[Col][Row] {
                Result.New.append(GridCell(Col, Row))
                if let Piece = GetPiece(Col, Row) {
                    Result.Gone.append(Entry(Cell: GridCell(Col, Row), Piece: Piece))
                    SetPiece(Col, Row, nil)
                }
            }
        }
        return Result
    }

    /// How many separate areas of play there are: groups of open cells that touch along a side.
    var RegionCount: Int { Regions().count }

    /// The size of the biggest area of play (a group of three can only form inside one area).
    var LargestRegion: Int { Regions().max() ?? 0 }

    /// The sizes of the areas of play.
    func Regions() -> [Int] {
        var Sizes: [Int] = []
        var Seen: Set<GridCell> = []
        for Col in 0..<Width {
            for Row in 0..<Height {
                let Start = GridCell(Col, Row)
                if !IsOpen(Col, Row) || Seen.contains(Start) { continue }
                Seen.insert(Start)
                var Size = 0
                var Stack = [Start]
                while let Cell = Stack.popLast() {
                    Size += 1
                    for Offset in Self.Neighbors {
                        let Next = Cell &+ Offset
                        if IsOpen(Next.x, Next.y) && Seen.insert(Next).inserted {
                            Stack.append(Next)
                        }
                    }
                }
                Sizes.append(Size)
            }
        }
        return Sizes
    }

    /// Whether all the open cells connect to each other.
    var OpenCellsConnected: Bool { RegionCount == 1 }

    /// Fills every open cell with a random piece, retrying until the deal has at least one playable group.
    private func Deal() {
        for _ in 0..<Self.MaxDealAttempts {
            FillRandom()
            if HasPlayableGroup { return }
        }
        ForceGroup()
    }

    /// Fills every open cell with a random piece.
    private func FillRandom() {
        ClearCells()
        for Col in 0..<Width {
            for Row in 0..<Height where IsOpen(Col, Row) {
                SetPiece(Col, Row, NewPiece(Kind: RandomKind()))
            }
        }
        for Preset in PresetPieces where IsOpen(Preset.Cell.x, Preset.Cell.y) {
            let Kind = min(max(Preset.Kind, 0), ColorCount - 1)
            SetPiece(Preset.Cell.x, Preset.Cell.y, NewPiece(Kind: Kind, Count: Self.CountdownsEnabled ? Preset.Count : 0))
        }
    }

    /// Last resort for a board too small or too blocked for a random deal to contain a group: paint three in a row.
    private func ForceGroup() {
        for Row in 0..<Height {
            for Col in 0..<(Width - 2) where IsOpen(Col, Row) && IsOpen(Col + 1, Row) && IsOpen(Col + 2, Row) {
                let Kind = RandomKind()
                for Offset in 0..<3 {
                    SetPiece(Col + Offset, Row, NewPiece(Kind: Kind))
                }
                return
            }
        }
    }

    // MARK: Groups

    /// The group of same-kind pieces touching (column, row) along a side, or empty if there is no piece there.
    ///
    /// - Parameters:
    ///   - Col: The column.
    ///   - Row: The row.
    func GroupAt(_ Col: Int, _ Row: Int) -> [GridCell] {
        guard let Start = GetPiece(Col, Row) else { return [] }
        var Result: [GridCell] = []
        var Seen: Set<GridCell> = [GridCell(Col, Row)]
        var Stack = [GridCell(Col, Row)]
        while let Cell = Stack.popLast() {
            Result.append(Cell)
            for Offset in Self.Neighbors {
                let Next = Cell &+ Offset
                if !Seen.contains(Next), let Other = GetPiece(Next), Other.Kind == Start.Kind {
                    Seen.insert(Next)
                    Stack.append(Next)
                }
            }
        }
        return Result
    }

    /// Every group on the board.
    func FindGroups() -> [[GridCell]] {
        var Groups: [[GridCell]] = []
        var Seen: Set<GridCell> = []
        for Col in 0..<Width {
            for Row in 0..<Height where !Seen.contains(GridCell(Col, Row)) && GetPiece(Col, Row) != nil {
                let Group = GroupAt(Col, Row)
                Seen.formUnion(Group)
                Groups.append(Group)
            }
        }
        return Groups
    }

    /// The groups large enough to remove.
    func PlayableGroups() -> [[GridCell]] {
        FindGroups().filter { $0.count >= Self.MinimumGroupSize }
    }

    /// Whether there is any group to remove.
    var HasPlayableGroup: Bool { !PlayableGroups().isEmpty }

    /// The group to suggest: the largest of the playable groups; among equal ones, the one lowest on the board. With `Wanted` (colors
    /// still to remove), only groups of those colors count - unless there is none, then any group does. Empty if there is none.
    ///
    /// - Parameter Wanted: The color groups to prefer, if any.
    func LargestGroup(Wanted: [Int] = []) -> [GridCell] {
        var Best: [GridCell] = []
        var BestLowest = -1
        var Groups = PlayableGroups()
        if !Wanted.isEmpty {
            let OfWanted = Groups.filter { Group in
                GetPiece(Group[0]).map { Wanted.contains($0.Kind) } ?? false
            }
            if !OfWanted.isEmpty { Groups = OfWanted }
        }
        for Group in Groups {
            let Lowest = Group.map(\.y).max() ?? 0
            if Group.count > Best.count || (Group.count == Best.count && Lowest > BestLowest) {
                Best = Group
                BestLowest = Lowest
            }
        }
        return Best
    }

    // MARK: Removal

    /// Clears a group (3+ pieces only). Returns each piece taken off, or nothing if it was too small.
    ///
    /// - Parameter Group: The cells to empty.
    @discardableResult
    func Remove(_ Group: [GridCell]) -> [Entry] {
        var Removed: [Entry] = []
        LastExpired = []
        LastTicked = []
        guard Group.count >= Self.MinimumGroupSize else { return Removed }
        for Cell in Group {
            guard let Piece = GetPiece(Cell) else { continue }
            Removed.append(Entry(Cell: Cell, Piece: Piece))
            SetPiece(Cell.x, Cell.y, nil)
        }
        Score += Removed.count
        CountDown(Removed)
        return Removed
    }

    /// Every piece with a countdown that touches the removed group along a side goes down by one (once, however many of the group's
    /// pieces it touches), and one that reaches 0 is taken off the board too. Expired pieces do not count down their own neighbors.
    ///
    /// - Parameter Removed: The pieces just removed.
    private func CountDown(_ Removed: [Entry]) {
        var Seen: Set<GridCell> = []
        for Item in Removed {
            for Offset in Self.Neighbors {
                let Next = Item.Cell &+ Offset
                if Seen.contains(Next) { continue }
                guard let Piece = GetPiece(Next), Piece.Count > 0 else { continue }
                Seen.insert(Next)
                Piece.Count -= 1
                if Piece.Count <= 0 {
                    SetPiece(Next.x, Next.y, nil)
                    LastExpired.append(Entry(Cell: Next, Piece: Piece))
                } else {
                    LastTicked.append(Entry(Cell: Next, Piece: Piece))
                }
            }
        }
    }

    // MARK: Gravity and refill

    /// Starts recording the paths of a refill.
    func BeginPaths() {
        Paths.removeAll()
        PathPieces.removeAll()
        PathOrder.removeAll()
        PathTimes.removeAll()
        PathStep = nil
    }

    /// Records the path `Piece` takes.
    ///
    /// - Parameters:
    ///   - Piece: The piece that moves.
    ///   - Cells: The cells it passes through.
    func StartPath(_ Piece: PieceData, _ Cells: [GridCell]) {
        if Paths[Piece.Id] == nil { PathOrder.append(Piece.Id) }
        Paths[Piece.Id] = Cells
        PathPieces[Piece.Id] = Piece
        if let PathStep {
            // A single cell is a piece already on the board; a longer start is a new one coming in during this step.
            PathTimes[Piece.Id] = Cells.count == 1 ? [0] : Cells.indices.map { PathStep + $0 }
        }
    }

    /// Adds one step to the path of `Piece`.
    ///
    /// - Parameters:
    ///   - Piece: The piece that moves.
    ///   - From: The cell it leaves.
    ///   - To: The cell it goes to.
    func RecordMove(_ Piece: PieceData, _ From: GridCell, _ To: GridCell) {
        if Paths[Piece.Id] == nil { StartPath(Piece, [From]) }
        Paths[Piece.Id]?.append(To)
        if let PathStep, let Last = PathTimes[Piece.Id]?.last {
            PathTimes[Piece.Id]?.append(max(PathStep, Last) + 1)
        }
    }

    /// The recorded paths as moves, with each cell passed through `Transform`.
    ///
    /// - Parameter Transform: Converts each recorded cell.
    func CollectMoves(_ Transform: (GridCell) -> GridCell) -> [Move] {
        PathOrder.compactMap { Id in
            guard let Piece = PathPieces[Id], let Path = Paths[Id] else { return nil }
            return Move(Piece: Piece, Path: Path.map(Transform), Times: PathTimes[Id] ?? [])
        }
    }

    /// Moves a piece between virtual cells, recording the path as virtual cells (they become real ones in `Drop`).
    ///
    /// - Parameters:
    ///   - Piece: The piece to move.
    ///   - From: The cell it leaves.
    ///   - To: The cell it goes to.
    private func MovePiece(_ Piece: PieceData, _ From: GridCell, _ To: GridCell) {
        VSet(From.x, From.y, nil)
        VSet(To.x, To.y, Piece)
        RecordMove(Piece, From, To)
    }

    /// One piece's move, if it has one: straight down if the cell below is open; otherwise diagonally, but only when a Blocker is
    /// directly below it or the cell it would enter is in a column nothing can be refilled into from above.
    ///
    /// - Parameters:
    ///   - Piece: The piece to move.
    ///   - VCol: The gravity-aligned column it is in.
    ///   - VRow: The gravity-aligned row it is in.
    private func TryMove(_ Piece: PieceData, _ VCol: Int, _ VRow: Int) -> Bool {
        if CanEnter(VCol, VRow + 1) {
            MovePiece(Piece, GridCell(VCol, VRow), GridCell(VCol, VRow + 1))
            return true
        }
        if VRow < 0 || VGap(VCol, VRow) { return false }
        let BlockerBelow = VSolid(VCol, VRow + 1)
        let Key = GridCell(VCol, VRow)
        let Flip = FlipToggles[Key] ?? false
        for Side in Flip ? [1, -1] : [-1, 1] {
            let TargetCol = VCol + Side
            if !CanEnter(TargetCol, VRow + 1) || VGap(TargetCol, VRow + 1) { continue }
            if BlockerBelow || ColumnSealed(TargetCol, VRow + 1) {
                FlipToggles[Key] = !Flip
                MovePiece(Piece, Key, GridCell(TargetCol, VRow + 1))
                return true
            }
        }
        return false
    }

    /// Gravity, one row at a time from the bottom, repeated until a full pass moves nothing. Returns how many moves.
    private func Settle() -> Int {
        var MoveCount = 0
        var Changed = true
        while Changed {
            Changed = false
            for VRow in stride(from: VirtualHeight - 2, through: -Pad, by: -1) {
                for VCol in 0..<VirtualWidth {
                    if let Piece = VGet(VCol, VRow), TryMove(Piece, VCol, VRow) {
                        Changed = true
                        MoveCount += 1
                    }
                }
            }
        }
        return MoveCount
    }

    /// New pieces queue off the board (on the side gravity pulls away from), one per open cell that can be refilled from there. A
    /// column with a Blocker on its first row gets none. Returns how many pieces were created.
    private func SpawnAbove() -> Int {
        var Spawned = 0
        for VCol in 0..<VirtualWidth {
            var Needed = 0
            for VRow in 0..<VirtualHeight where !ColumnSealed(VCol, VRow) && !VGap(VCol, VRow) && VGet(VCol, VRow) == nil {
                Needed += 1
            }
            Needed = min(Needed, Pad)
            for Index in 0..<Needed {
                let Piece = NewPiece(Kind: RandomKind())
                let Cell = GridCell(VCol, -1 - Index)
                VSet(Cell.x, Cell.y, Piece)
                StartPath(Piece, [Cell])
                Spawned += 1
            }
        }
        return Spawned
    }

    /// Removes any piece still queued off the board once everything has settled (a column can be sent one piece more than it has room
    /// for), and any piece that stopped in open air above a gap column's first real cell.
    private func DiscardQueued() {
        for Piece in Queue.values {
            Paths[Piece.Id] = nil
            PathPieces[Piece.Id] = nil
        }
        Queue.removeAll()
        for Col in 0..<Width {
            for Row in 0..<Height {
                if let Stray = Cells[Col][Row], Gaps[Col][Row] {
                    Paths[Stray.Id] = nil
                    PathPieces[Stray.Id] = nil
                    Cells[Col][Row] = nil
                }
            }
        }
    }

    /// Closes every gap: existing pieces fall (toward `GravityDir`), new ones queue off the opposite edge and fall in, until nothing
    /// more moves. The paths are in real cells.
    @discardableResult
    func Drop() -> [Move] {
        if let Flow { return Flow.Drop(self) }
        BeginPaths()
        for _ in 0..<Self.MaxRounds {
            let Moved = Settle()
            let Spawned = SpawnAbove()
            if Moved == 0 && Spawned == 0 { break }
        }
        DiscardQueued()
        var Result = CollectMoves { ToReal($0.x, $0.y) }
        if GapCount > 0 { Result += FillDeadCells() }
        return Result
    }

    /// An open cell nothing can ever fall or slide into would stay empty for good, so it gets a new piece where it is. The path starts
    /// and ends on the cell (the view pops it in).
    func FillDeadCells() -> [Move] {
        var Filled: [Move] = []
        for Col in 0..<Width {
            for Row in 0..<Height where IsOpen(Col, Row) && Cells[Col][Row] == nil {
                let Piece = NewPiece(Kind: RandomKind())
                Cells[Col][Row] = Piece
                Filled.append(Move(Piece: Piece, Path: [GridCell(Col, Row), GridCell(Col, Row)]))
            }
        }
        return Filled
    }

    // MARK: No moves

    /// Shuffles the existing pieces among their cells (up to 3 tries), then deals fresh pieces if none of those tries has a playable
    /// group. `Moves` is empty after a redeal.
    @discardableResult
    func Shuffle() -> (Redealt: Bool, Moves: [Swap]) {
        var OpenCells: [GridCell] = []
        var Pieces: [PieceData] = []
        for Col in 0..<Width {
            for Row in 0..<Height {
                if let Piece = GetPiece(Col, Row) {
                    OpenCells.append(GridCell(Col, Row))
                    Pieces.append(Piece)
                }
            }
        }
        for _ in 0..<Self.MaxShuffleAttempts {
            let Order = Array(Pieces.indices).shuffled(using: &Rng)
            for Index in OpenCells.indices {
                SetPiece(OpenCells[Index].x, OpenCells[Index].y, Pieces[Order[Index]])
            }
            if HasPlayableGroup {
                let Moves = OpenCells.indices.map {
                    Swap(Piece: Pieces[Order[$0]], From: OpenCells[Order[$0]], To: OpenCells[$0])
                }
                return (false, Moves)
            }
        }
        Deal()
        return (true, [])
    }
}
