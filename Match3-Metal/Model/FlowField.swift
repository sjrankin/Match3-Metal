//
//  FlowField.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// A level's own flow, for maps where pieces do not simply fall down every column. Each open cell has a direction its piece moves in
/// when the cell ahead is empty, and/or a *link*: the cell its pieces go to instead of the one ahead. These are absolute (in the
/// board's own frame): they override the board's gravity.
///
/// It is all or nothing: a level has a flow only if *every* open cell has a direction or a link (`CoversEveryCell`).
///
/// A piece steps into the cell ahead if that is open and empty. If a Blocker is in the way it goes round it diagonally. A cell
/// nothing flows into is a *source*: whenever it is empty a new piece appears there, falling in from the cell behind it.
final class FlowField {
    /// The step each flow arrow in a level file stands for.
    static let Symbols: [Character: GridCell] = ["v": GridCell(0, 1), "^": GridCell(0, -1), "<": GridCell(-1, 0), ">": GridCell(1, 0)]

    /// Columns in the field.
    let Width: Int
    /// Rows in the field.
    let Height: Int
    /// Dirs[column][row]: one of the four unit steps, or (0, 0) for a cell with no direction of its own.
    var Dirs: [[GridCell]]
    /// Cell -> the cell its pieces go to.
    var Links: [GridCell: GridCell] = [:]

    /// A field of this size with no flow anywhere.
    ///
    /// - Parameters:
    ///   - Width: Columns in the field.
    ///   - Height: Rows in the field.
    init(Width: Int, Height: Int) {
        self.Width = Width
        self.Height = Height
        Dirs = Array(repeating: Array(repeating: GridCell(0, 0), count: Height), count: Width)
    }

    /// The cell a piece in `Cell` moves to (or tries to): its link, else the neighbor ahead. May be off the board.
    ///
    /// - Parameter Cell: The cell.
    func Ahead(_ Cell: GridCell) -> GridCell {
        Links[Cell] ?? Cell &+ Dirs[Cell.x][Cell.y]
    }

    /// The cell behind a source: where its new pieces come from.
    ///
    /// - Parameter Cell: The cell.
    func Behind(_ Cell: GridCell) -> GridCell {
        Cell &- Dirs[Cell.x][Cell.y]
    }

    /// Whether every open cell has a direction or a link (so the flow can stand in for gravity).
    ///
    /// - Parameter Model: The rules of the board.
    func CoversEveryCell(_ Model: BoardModel) -> Bool {
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height {
                if Model.IsOpen(Col, Row) && Dirs[Col][Row] == GridCell(0, 0) && Links[GridCell(Col, Row)] == nil {
                    return false
                }
            }
        }
        return true
    }

    /// A cell on a loop of the flow, or nil if there is none.
    ///
    /// - Parameter Model: The rules of the board.
    func Loop(_ Model: BoardModel) -> GridCell? {
        var Done: Set<GridCell> = []
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height {
                let Start = GridCell(Col, Row)
                if !Model.IsOpen(Col, Row) || Done.contains(Start) { continue }
                var OnWalk: Set<GridCell> = []
                var Current = Start
                while Model.IsOpen(Current.x, Current.y) && !Done.contains(Current) {
                    if !OnWalk.insert(Current).inserted { return Current }
                    Current = Ahead(Current)
                }
                Done.formUnion(OnWalk)
            }
        }
        return nil
    }

    /// Closes every gap by the flow.
    ///
    /// - Parameter Model: The rules of the board.
    func Drop(_ Model: BoardModel) -> [BoardModel.Move] {
        Model.BeginPaths()
        // Each pass below is one step: a piece moves at most one cell in it, so new pieces from one source follow in line.
        var Pass = 0
        Model.PathStep = Pass
        var Open: [GridCell] = []
        var Inflow: Set<GridCell> = []
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height where Model.IsOpen(Col, Row) {
                let Cell = GridCell(Col, Row)
                Open.append(Cell)
                let Target = Ahead(Cell)
                if Model.IsOpen(Target.x, Target.y) && Target != Cell { Inflow.insert(Target) }
            }
        }
        let Order = DownstreamFirst(Model, Open)
        let Sources = Open.filter { !Inflow.contains($0) }
        var Changed = true
        var Steps = 0
        let Limit = Open.count * max(Model.Width, Model.Height) * 4 + 100
        while Changed && Steps < Limit {
            Changed = false
            for Cell in Order {
                if let Piece = Model.GetPiece(Cell), Step(Model, Cell, Piece) {
                    Changed = true
                    Steps += 1
                }
            }
            for Cell in Sources where Model.GetPiece(Cell) == nil {
                let Fresh = Model.NewPiece(Kind: Model.RandomKind())
                Model.SetPiece(Cell.x, Cell.y, Fresh)
                Model.StartPath(Fresh, [Behind(Cell), Cell])
                Changed = true
            }
            Pass += 1
            Model.PathStep = Pass
        }
        // A cell the flow cannot reach (a safety net; a valid flow reaches every cell) still gets a piece.
        let Moves = Model.CollectMoves { $0 }
        Model.PathStep = nil
        return Moves + Model.FillDeadCells()
    }

    /// Moves the piece in `Cell` one step if it can. True if it moved.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Cell: The piece's cell.
    ///   - Piece: The piece to move.
    private func Step(_ Model: BoardModel, _ Cell: GridCell, _ Piece: PieceData) -> Bool {
        let Target = Ahead(Cell)
        let Visited = Model.Paths[Piece.Id] ?? [Cell]
        if Model.IsOpen(Target.x, Target.y) {
            if Model.GetPiece(Target) == nil && !Visited.contains(Target) {
                Move(Model, Piece, Cell, Target)
                return true
            }
            return false
        }
        if !Model.IsBlocker(Target.x, Target.y) || Links[Cell] != nil { return false }
        // A Blocker straight ahead: go round it, to the side that is free (the sides take turns being tried first).
        let Direction = Dirs[Cell.x][Cell.y]
        let Side = GridCell(-Direction.y, Direction.x)
        let Flip = Model.FlipToggles[Cell] ?? false
        for Sign in Flip ? [-1, 1] : [1, -1] {
            let Around = Cell &+ Direction &+ GridCell(Side.x * Sign, Side.y * Sign)
            if Model.IsOpen(Around.x, Around.y) && Model.GetPiece(Around) == nil && !Visited.contains(Around) {
                Model.FlipToggles[Cell] = !Flip
                Move(Model, Piece, Cell, Around)
                return true
            }
        }
        return false
    }

    /// Moves a piece from one cell to another and records the step.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Piece: The piece to move.
    ///   - From: The cell it leaves.
    ///   - To: The cell it goes to.
    private func Move(_ Model: BoardModel, _ Piece: PieceData, _ From: GridCell, _ To: GridCell) {
        Model.SetPiece(From.x, From.y, nil)
        Model.SetPiece(To.x, To.y, Piece)
        Model.RecordMove(Piece, From, To)
    }

    /// The open cells, those nearest the end of their flow first, so a row of pieces all step forward in one pass.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Open: The cells to put in order.
    private func DownstreamFirst(_ Model: BoardModel, _ Open: [GridCell]) -> [GridCell] {
        var Depth: [GridCell: Int] = [:]
        for Start in Open where Depth[Start] == nil {
            var Chain: [GridCell] = []
            var OnChain: Set<GridCell> = []
            var Current = Start
            var Base = 0
            while true {
                if let Known = Depth[Current] {
                    Base = Known + 1
                    break
                }
                if !OnChain.insert(Current).inserted { break }
                Chain.append(Current)
                let Target = Ahead(Current)
                if !Model.IsOpen(Target.x, Target.y) { break }
                Current = Target
            }
            for Cell in Chain.reversed() {
                Depth[Cell] = Base
                Base += 1
            }
        }
        return Open.sorted { (Depth[$0] ?? 0) < (Depth[$1] ?? 0) }
    }
}
