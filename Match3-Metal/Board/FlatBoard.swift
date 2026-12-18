//
//  FlatBoard.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The 2D board: a `BoardModel` as pieces standing in a vertical grid. In the board's own space it lies in the XY plane (z = 0),
/// row 0 at the top, centered on the origin. Building, falls, shuffles, joins and the hint are all here, as are
/// taps and removal.
final class FlatBoard: BoardScene {
    /// The rules and pieces of the game in play, or nil before the first one.
    private(set) var Model: BoardModel?
    /// The lights standing in the Blockers' cells.
    var BlockerLights: [BlockerLight] = []
    /// Tracks idle time and shows a hint.
    var Hint = IdleHint()
    /// The colors the goal still needs: the hint is for the largest group of one of them. Empty: any color.
    var WantedKinds: [Int] = []
    /// Malicious: the Blockers move after every group.
    var BlockersMove = false
    /// Which way is down for the user (the camera's screen-down, in world space).
    var UserDown = SIMD3<Float>(0, -1, 0)

    /// A full turn takes 23.7 s: not a simple fraction of the Malicious light's 15 s, so the two never fall into step.
    override var AutoYawRate: Float { 2 * .pi / 23.7 }
    /// The join directions whose bridges each piece draws for itself.
    override var OwnedBridges: Int { 1 | 8 }
    /// Whether any group is large enough to remove.
    override var HasPlayableGroup: Bool { Model?.HasPlayableGroup ?? false }

    // MARK: Game lifecycle

    /// Starts a new game on a flat board with these settings.
    ///
    /// - Parameters:
    ///   - Width: Columns on the board.
    ///   - Height: Rows on the board.
    ///   - Colors: How many color groups to deal.
    ///   - Blockers: How many Blockers to place.
    ///   - PresetBlockers: Cells that must start with a Blocker.
    ///   - Gaps: Cells cut out of the board.
    ///   - PresetPieces: Pieces that must start in given cells.
    ///   - Flow: The level's own flow, or nil to fall under gravity.
    func NewGame(Width: Int, Height: Int, Colors: Int, Blockers: Int, PresetBlockers: [GridCell] = [], Gaps: [GridCell] = [],
                 PresetPieces: [BoardModel.Preset] = [], Flow: FlowField? = nil) {
        ResetScene()
        Hint.Clear()
        BlockerLights = []
        let Model = BoardModel(Width: Width, Height: Height, ColorCount: Colors, BlockerCount: Blockers, PresetBlockers: PresetBlockers,
                               PresetGaps: Gaps, PresetPieces: PresetPieces, Flow: Flow)
        self.Model = Model
        Hint.RecordActivity()
        Center = [0, Float(Model.Height) / 2 + 0.5, 0]
        Roll = 0
        if TurnLocked {
            Yaw = Self.LockedYaw
            Tilt = 0
        }
        BuildNodes()
        UpdateJoins()
        Busy = false
        OnScoreChanged(0)
        OnBoardRebuilt()
    }

    /// Creates the nodes for every piece and Blocker in the model.
    private func BuildNodes() {
        guard let Model else { return }
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height {
                if Model.IsBlocker(Col, Row) {
                    AddBlockerLight(Col, Row, Grow: false)
                } else if let Piece = Model.GetPiece(Col, Row) {
                    _ = AddPieceNode(Piece, At: CellPosition(GridCell(Col, Row)))
                }
            }
        }
    }

    /// A Blocker's light in a cell; `Grow` makes it swell in from nothing.
    ///
    /// - Parameters:
    ///   - Col: The cell's column.
    ///   - Row: The cell's row.
    ///   - Grow: Whether the light swells into view.
    func AddBlockerLight(_ Col: Int, _ Row: Int, Grow: Bool) {
        let Light = BlockerLight(Column: Col, Row: Row, Position: CellPosition(GridCell(Col, Row)))
        BlockerLights.append(Light)
        if Grow {
            Light.Grow = 0.01
            Anim.Run(0.4, Ease: .BackOut, Step: { Light.Grow = 0.01 + 0.99 * $0 })
        }
    }

    /// The board-space position of a cell's center; also correct for cells just off the board, where new pieces queue.
    ///
    /// - Parameter Cell: The cell.
    func CellPosition(_ Cell: GridCell) -> SIMD3<Float> {
        let Width = Float(Model?.Width ?? 0)
        let Height = Float(Model?.Height ?? 0)
        return [(Float(Cell.x) - (Width - 1) / 2) * Looks.Pitch, (Height / 2 - Float(Cell.y) - 0.5) * Looks.Pitch, 0]
    }

    /// The corners the camera must keep in view.
    override var FrameCorners: [SIMD3<Float>] {
        BoxCorners(SIMD3(Float(Model?.Width ?? 11), Float(Model?.Height ?? 11), 1) * Looks.Pitch / 2)
    }

    /// The flat board is framed as it stands: room for it to spin would leave it small on a wide screen.
    override var FramePoints: [SIMD3<Float>] {
        Tumbles ? TumblingPoints : FrameCorners.map { Rotation.act($0) }
    }

    /// How far back the camera stands where the view's shape is not considered.
    override var FrameDistance: Float {
        Float(max(Model?.Width ?? 11, Model?.Height ?? 11)) * 2.5
    }

    /// Half the board's diagonal.
    override var Radius: Float {
        simd_length(SIMD2(Float(Model?.Width ?? 11), Float(Model?.Height ?? 11)) * Looks.Pitch) / 2
    }

    /// Where the camera looks where the view's shape is not considered.
    override var FrameMiddle: SIMD3<Float> {
        [0, Float(Model?.Height ?? 11) * 0.38, 0]
    }

    // MARK: Gravity

    /// Gravity on the board is down as the user sees it, whatever way the board is turned: the camera's screen-down, taken into
    /// the board's own space and rounded to the nearest of the four grid directions.
    var GravityFromUser: GridCell {
        let Local = Rotation.inverse.act(UserDown)
        if max(abs(Local.x), abs(Local.y)) < 0.05 {
            return Model?.GravityDir ?? GridCell(0, 1)
        }
        if abs(Local.y) >= abs(Local.x) {
            return Local.y < 0 ? GridCell(0, 1) : GridCell(0, -1)
        }
        return Local.x > 0 ? GridCell(1, 0) : GridCell(-1, 0)
    }

    /// Smoke rises against the direction pieces fall.
    override var SmokeUp: SIMD3<Float> {
        let Fall = GravityFromUser
        return -simd_normalize(Rotation.act([Float(Fall.x), -Float(Fall.y), 0]))
    }

    // MARK: Falling and refilling

    /// Moves Blockers if asked to, then refills the board along gravity.
    override func StartDrop() {
        guard let Model else { return }
        OriginBlockers = []
        if BlockersMove {
            RelocateBlockers()
        }
        Model.GravityDir = GravityFromUser
        let Moves = Model.Drop()
        if Moves.isEmpty {
            FinishDrop()
            return
        }
        // Every piece falls at the same speed - the longest drop takes `FallDuration` - so pieces that start touching stay touching.
        var Longest: Float = 0
        for Move in Moves {
            var Length: Float = 0
            for Index in Move.Path.indices.dropFirst() {
                Length += simd_distance(CellPosition(Move.Path[Index]), CellPosition(Move.Path[Index - 1]))
            }
            Longest = max(Longest, Length)
        }
        let Speed = max(Longest, 1) / Self.FallDuration
        // A level with a flow times its moves step by step; its longest wait and travel together take `FallDuration`.
        let StepTime = Self.FallDuration / Float(max(Moves.compactMap(\.Times.last).max() ?? 1, 1))
        MovingIds.formUnion(Moves.map(\.Piece.Id))
        for Move in Moves {
            guard let Start = Move.Path.first else { continue }
            let Existing = PieceNodes[Move.Piece.Id]
            let Node = Existing ?? AddPieceNode(Move.Piece, At: CellPosition(Start))
            Walk(Node, Points: Move.Path.map { CellPosition($0) }, Speed: Speed, IsNew: Existing == nil,
                 Arrivals: Move.Times.map { Float($0) * StepTime }, StepTime: StepTime)
        }
        // Everything that is about to move lets go of its joins now; they come back as each piece lands.
        UpdateJoins()
        if PendingTweens == 0 {
            FinishDrop()
        }
    }

    // MARK: Shuffling

    /// No group of three left, or the Shuffle button: shuffle what is there (up to three tries), then deal again.
    override func Recover() {
        guard let Model else {
            Busy = false
            return
        }
        Hint.Clear()
        let Result = Model.Shuffle()
        if Result.Redealt {
            // The old pieces go in a puff of smoke (with Smoke chosen).
            if RemovalEffect.RemovesInBursts {
                let Front = SmokeFront
                Smoke(PieceNodes.values.map { ($0, Front) })
            }
            PieceNodes = [:]
            for Col in 0..<Model.Width {
                for Row in 0..<Model.Height {
                    if let Piece = Model.GetPiece(Col, Row) {
                        _ = AddPieceNode(Piece, At: CellPosition(GridCell(Col, Row)))
                    }
                }
            }
            GrowDealtPieces()
            return
        }
        let Toward = Rotation.inverse.act(Camera.Toward).z < 0 ? Float(-1) : 1
        AnimateShuffle(Result.Moves.map {
            (Id: $0.Piece.Id, From: CellPosition($0.From), To: CellPosition($0.To), Lift: SIMD3<Float>(0, 0, Toward))
        })
    }

    /// The way smoke leaves the board: out of the face the viewer sees.
    var SmokeFront: SIMD3<Float> {
        let Front = Rotation.act([0, 0, 1])
        return simd_dot(Front, Camera.Position - Center) < 0 ? -Front : Front
    }

    // MARK: Joins

    /// Which sides of the piece at a cell have a joined neighbor: same color, present, and not moving.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Piece: The piece in the cell.
    ///   - Col: The cell's column.
    ///   - Row: The cell's row.
    private func NeighborMask(_ Model: BoardModel, _ Piece: PieceData, _ Col: Int, _ Row: Int) -> Int {
        var Mask = 0
        for (DeltaCol, DeltaRow, Bit) in [(1, 0, 1), (-1, 0, 2), (0, -1, 4), (0, 1, 8)] {
            if let Other = Model.GetPiece(Col + DeltaCol, Row + DeltaRow), Other.Kind == Piece.Kind,
               PieceNodes[Other.Id] != nil, !MovingIds.contains(Other.Id) {
                Mask |= Bit
            }
        }
        return Mask
    }

    /// Updates which neighboring pieces are drawn joined.
    override func UpdateJoins() {
        guard let Model else { return }
        let Joined = Styles.CurrentShape.IsJoined
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height {
                guard let Piece = Model.GetPiece(Col, Row), let Node = PieceNodes[Piece.Id] else { continue }
                Node.JoinMask = Joined && !MovingIds.contains(Piece.Id) ? NeighborMask(Model, Piece, Col, Row) : 0
            }
        }
    }

    // MARK: The idle hint

    /// Takes away any hint.
    override func ClearHint() {
        Hint.Clear()
    }

    /// Hints at the largest group worth removing.
    func ShowHint() {
        guard let Model, !Styles.CurrentShape.IsGlow else { return }
        let Group = Model.LargestGroup(Wanted: WantedKinds)
        Hint.Show(Group.compactMap { Model.GetPiece($0).flatMap { PieceNodes[$0.Id] } })
    }

    // MARK: Per frame

    /// Advances the board and the idle hint.
    ///
    /// - Parameter Delta: Seconds since the last step.
    override func Tick(_ Delta: Float) {
        super.Tick(Delta)
        if Hint.Tick(Delta, Allowed: Model != nil && !Busy && !AttractActive && !InputLocked, Shape: Styles.CurrentShape) {
            ShowHint()
        }
        for Light in BlockerLights {
            Light.Advance(Delta, Zapping: BlockerZapsEnabled)
        }
    }

    // MARK: Collision and drawing

    /// The board-space box outside which nothing can touch the board.
    override var LocalReach: SIMD3<Float> {
        guard let Model else { return .zero }
        return [Float(Model.Width) * Looks.Pitch / 2 + 1, Float(Model.Height) * Looks.Pitch / 2 + 1, 1.5]
    }

    /// Which cells hold a standing piece this frame, so the many collision tests need no dictionary lookups.
    private var SolidCells: [Bool] = []

    /// Records which cells hold a standing piece for this step's collision tests.
    override func PrepareCollision() {
        super.PrepareCollision()
        guard let Model else { return }
        var Fresh = Array(repeating: false, count: Model.Width * Model.Height)
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height {
                if let Piece = Model.GetPiece(Col, Row), PieceNodes[Piece.Id] != nil, !MovingIds.contains(Piece.Id) {
                    Fresh[Col + Model.Width * Row] = true
                }
            }
        }
        if Fresh != SolidCells { BumpCollisionEpoch() }
        SolidCells = Fresh
    }

    /// Whether the cell holds a standing piece.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Col: The cell's column.
    ///   - Row: The cell's row.
    private func IsSolid(_ Model: BoardModel, _ Col: Int, _ Row: Int) -> Bool {
        let Index = Col + Model.Width * Row
        return Index >= 0 && Index < SolidCells.count && SolidCells[Index]
    }


    /// The deepest overlap of a ball with the standing or moving pieces.
    ///
    /// - Parameters:
    ///   - Point: The ball's center, in board space.
    ///   - Radius: The ball's radius.
    override func LocalPenetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        guard let Model, abs(Point.z) < 1.5 else { return nil }
        // The deepest overlap wins, so a point in the seam between pieces is pushed out the right way. (Plain numbers throughout:
        // this runs for every collision point of every flying piece, and vector conversions are slow in a debug build.)
        var Best: Contact?
        for Origin in OriginBlockers {
            Contact.Keep(&Best, Contact.Box(Point - Origin, Radius: Radius, Half: Looks.BlockSize / 2))
        }
        // Only the cells the ball can reach.
        let Width = Float(Model.Width)
        let Height = Float(Model.Height)
        let ColumnAt = Point.x / Looks.Pitch + Width / 2
        let RowAt = Height / 2 - Point.y / Looks.Pitch
        let LowCol = max(Int((ColumnAt - Radius).rounded(.down)), 0)
        let HighCol = min(Int((ColumnAt + Radius).rounded(.down)), Model.Width - 1)
        let LowRow = max(Int((RowAt - Radius).rounded(.down)), 0)
        let HighRow = min(Int((RowAt + Radius).rounded(.down)), Model.Height - 1)
        if LowCol <= HighCol && LowRow <= HighRow {
            for Col in LowCol...HighCol {
                for Row in LowRow...HighRow {
                    let Offset = SIMD3(Point.x - (Float(Col) - (Width - 1) / 2) * Looks.Pitch,
                                       Point.y - (Height / 2 - Float(Row) - 0.5) * Looks.Pitch, Point.z)
                    if Model.IsBlocker(Col, Row) {
                        Contact.Keep(&Best, Contact.Ball(Offset, Radius: Radius, Size: Looks.BlockSize / 2))
                    } else if IsSolid(Model, Col, Row) {
                        Contact.Keep(&Best, PieceContact(Offset, Radius: Radius))
                    }
                }
            }
        }
        Contact.Keep(&Best, MovingContact(Point, Radius: Radius))
        return Best
    }

    /// Draws a veil sheet that covers the board however it is turned.
    ///
    /// - Parameters:
    ///   - Sheet: The veil to draw.
    ///   - List: The render list to add to.
    override func DrawVeil(_ Sheet: Veil, Into List: inout RenderList) {
        guard Model != nil else { return }
        Sheet.Draw(Center: Matrix.Translation, Radius: Radius, Camera: Camera.Position, CameraUp: Camera.Up, Into: &List)
    }

    /// Adds the board and its Blocker lights to `List`.
    ///
    /// - Parameter List: The render list to add to.
    override func Draw(Into List: inout RenderList) {
        super.Draw(Into: &List)
        let Board = Matrix
        for Light in BlockerLights {
            Light.Draw(Board: Board, Camera: Camera.Position, Right: Camera.Right, Up: Camera.Up, Into: &List)
        }
    }

    // MARK: - Taps, removal and Attract Mode

    /// The cell a world-space ray meets on the board's plane, if it lands inside the rectangle of cells.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    private func CellHit(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> GridCell? {
        guard let Model else { return nil }
        let Ray = LocalRay(Origin: Origin, Direction: Direction)
        if abs(Ray.Direction.z) < 0.0001 { return nil }
        let T = -Ray.Origin.z / Ray.Direction.z
        if T < 0 { return nil }
        let Point = Ray.Origin + Ray.Direction * T
        let Col = Int((Point.x / Looks.Pitch + Float(Model.Width) / 2).rounded(.down))
        let Row = Int((Float(Model.Height) / 2 - Point.y / Looks.Pitch).rounded(.down))
        return Model.InBoard(Col, Row) ? GridCell(Col, Row) : nil
    }

    /// Whether a world-space ray meets a cell of the board.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    override func HitsBoard(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> Bool {
        CellHit(Origin: Origin, Direction: Direction) != nil
    }

    /// Removes the group under a tap, if it is large enough.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    override func HandleTap(Origin: SIMD3<Float>, Direction: SIMD3<Float>) {
        guard !Busy, !InputLocked, let Model, let Cell = CellHit(Origin: Origin, Direction: Direction) else { return }
        // A tap that lands on a piece takes any showing hint away (even one that clears no group).
        if Model.GetPiece(Cell) != nil {
            Hint.Dismiss()
        }
        TapCell(Cell)
    }

    /// Removes the group holding `Cell`, if it is large enough.
    ///
    /// - Parameter Cell: The tapped cell.
    func TapCell(_ Cell: GridCell) {
        guard !Busy, !InputLocked, let Model else { return }
        let Group = Model.GroupAt(Cell.x, Cell.y)
        if Group.count < BoardModel.MinimumGroupSize { return }
        Busy = true
        Hint.Clear()
        let Removed = Model.Remove(Group)
        OnScoreChanged(Model.Score)
        if let First = Removed.first {
            OnGroupRemoved(First.Piece.Kind, Removed.count)
        }
        let Leaving = Removed.compactMap { PieceNodes.removeValue(forKey: $0.Piece.Id) }
        // Pieces whose countdown reached 0 leave with the group's effect (but without the lightning).
        var Expiring: [PieceNode] = []
        for Entry in Model.LastExpired {
            let Node = PieceNodes.removeValue(forKey: Entry.Piece.Id)
            OnPiecesExpired(Entry.Piece.Kind, 1)
            if let Node { Expiring.append(Node) }
        }
        for Entry in Model.LastTicked {
            PieceNodes[Entry.Piece.Id]?.Count = Entry.Piece.Count
        }
        for Node in Leaving + Expiring {
            Node.JoinMask = 0
        }
        // Whatever was joined to a removed piece is on its own again at once.
        UpdateJoins()
        CrackleThen(Leaving.map { ($0, [0, 0, 0]) }, DepthTest: false, Lift: 0) { [weak self] in
            self?.SendFlying(Leaving + Expiring)
        }
    }

    /// Pops the removed pieces out of the board's front face and starts waiting for them to leave their cells.
    ///
    /// - Parameter Leaving: The removed pieces' nodes.
    private func SendFlying(_ Leaving: [PieceNode]) {
        if RemovalEffect.RemovesInBursts {
            let Front = SmokeFront
            Smoke(Leaving.map { ($0, Front) })
        } else {
            // Out of the board's face, along its normal as it is turned right now.
            let Basis = simd_float3x3(Rotation)
            for Node in Leaving {
                SendOff(Node, Basis: Basis)
            }
        }
        StartVacating()
    }

    /// Shatters every piece on the board (a won level); any Blockers fly off out of sight. The caller starts the next game.
    override func ExplodeAll() {
        guard let Model else { return }
        Busy = true
        Hint.Clear()
        let Board = Matrix
        for Light in BlockerLights {
            InPlaceActive += 1
            Light.FlyAway(Start: Light.WorldPosition(Board), Right: Camera.Right, Up: Camera.Up, Toward: Camera.Toward)
            Anim.Run(BlockerLight.FlyDuration, Ease: .QuadIn, Step: { Light.SetFlight($0) }, Done: { [weak self] in
                guard let self else { return }
                InPlaceActive = max(InPlaceActive - 1, 0)
                BlockerLights.removeAll { $0 === Light }
            })
        }
        var Entries: [(Kind: Int, Position: SIMD3<Float>)] = []
        for Col in 0..<Model.Width {
            for Row in 0..<Model.Height {
                guard let Piece = Model.GetPiece(Col, Row) else { continue }
                if let Node = PieceNodes.removeValue(forKey: Piece.Id) {
                    Entries.append((Node.Kind, WorldPosition(Node)))
                }
                Model.SetPiece(Col, Row, nil)
            }
        }
        Flyers.BlowApart(Entries, Effect: GameOverEffect)
    }

    /// Malicious: moves the Blockers: the pieces they land on vanish, the old lights go, new ones swell in.
    func RelocateBlockers() {
        guard let Model, Model.BlockerCount > 0 else { return }
        Hint.Clear()
        let Result = Model.RelocateBlockers()
        for Entry in Result.Gone {
            PieceNodes[Entry.Piece.Id] = nil
        }
        BlockerLights = []
        for Cell in Result.New {
            AddBlockerLight(Cell.x, Cell.y, Grow: true)
        }
    }

    /// Attract Mode's move: the largest playable group; among equals, the one closest on average to the bottom as the user sees
    /// it; among those still equal, one at random.
    override func AttractStep() {
        guard !Busy, !InputLocked, let Model else { return }
        let Down = GravityFromUser
        var Best: [[GridCell]] = []
        var BestSize = 0
        var BestDistance = Float.infinity
        for Group in Model.PlayableGroups() {
            var Total: Float = 0
            for Cell in Group {
                if Down == GridCell(0, 1) {
                    Total += Float(Model.Height - 1 - Cell.y)
                } else if Down == GridCell(0, -1) {
                    Total += Float(Cell.y)
                } else if Down == GridCell(1, 0) {
                    Total += Float(Model.Width - 1 - Cell.x)
                } else {
                    Total += Float(Cell.x)
                }
            }
            let Distance = Total / Float(Group.count)
            if Group.count > BestSize || (Group.count == BestSize && Distance < BestDistance - 0.0001) {
                Best = [Group]
                BestSize = Group.count
                BestDistance = Distance
            } else if Group.count == BestSize && abs(Distance - BestDistance) <= 0.0001 {
                Best.append(Group)
            }
        }
        if let First = Best.randomElement()?.first {
            TapCell(First)
        }
    }
}
