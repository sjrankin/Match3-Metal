//
//  CubeBoard.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// The 3D board: a `CubeModel` as pieces standing over the surface of a box, centered on the origin of its own space, X right,
/// Y up, Z toward the front. 
final class CubeBoard: BoardScene {
    /// A new piece falls in from this many cells above the cell it is created in, if that cell looks up at least this much.
    private static let ArrivalHeight: Float = 4
    private static let ArrivalMinUpward: Float = 0.2
    private static let GrowTime: Float = 0.3
    private static let PlusTurn = SIMD2<Float>(0.65, 0.2)
    /// With a level board too, the view is tipped further so that board is not seen edge on.
    private static let LevelPlaneTurn = SIMD2<Float>(0.65, 0.42)
    private static let CameraDirection = SIMD3<Float>(0, 0.3, 1)
    /// The yaw and tilt that turn each face to face the camera, in `CubeModel.Face` order.
    private static let FaceTurns: [SIMD2<Float>] = [[0, 0], [.pi, 0], [.pi / 2, 0], [-.pi / 2, 0], [0, .pi / 2], [0, -.pi / 2]]

    /// The rules and pieces of the game in play, or nil before the first one.
    private(set) var Model: CubeModel?
    /// Whether Attract Mode also turns the cube slowly.
    var AttractSpin = true
    private var Sweeps: [AxisSweep] = []

    /// The join directions whose bridges each cube piece draws for itself.
    override var OwnedBridges: Int { 1 | 4 | 16 }
    /// Whether any group is large enough to remove.
    override var HasPlayableGroup: Bool { Model?.HasPlayableGroup ?? false }

    // MARK: Game lifecycle

    /// Starts a new cube game, or a plus game if `IsPlus`.
    ///
    /// - Parameters:
    ///   - Width: Cells along X.
    ///   - Height: Cells along Y.
    ///   - Depth: Cells along Z.
    ///   - Colors: How many color groups to deal.
    ///   - IsPlus: Whether to build two crossing boards instead of a cube.
    ///   - HasLevelPlane: Whether a plus also has a level board through its middle.
    func NewGame(Width: Int, Height: Int, Depth: Int, Colors: Int, IsPlus: Bool = false,
                 HasLevelPlane: Bool = false) {
        ResetScene()
        let Model = CubeModel(Width: Width, Height: Height, Depth: Depth, ColorCount: Colors, IsPlus: IsPlus, HasLevelPlane: HasLevelPlane)
        self.Model = Model
        Center = [0, Radius + 0.5, 0]
        let Face = BestFace()
        let Turn = ViewTurn(Face)
        Yaw = Turn.x
        Tilt = Turn.y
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

    /// Creates a node for every piece in the model.
    private func BuildNodes() {
        guard let Model else { return }
        for Cell in Model.SurfaceCells {
            if let Piece = Model.GetPiece(Cell) {
                _ = AddPieceNode(Piece, At: CellPosition(Cell))
            }
        }
    }

    private var Size: SIMD3<Float> {
        SIMD3(Float(Model?.Width ?? 0), Float(Model?.Height ?? 0), Float(Model?.Depth ?? 0))
    }

    /// Half the board's size along each axis.
    var HalfExtents: SIMD3<Float> { Size * Looks.Pitch / 2 }

    /// Half the cube's diagonal.
    override var Radius: Float { simd_length(HalfExtents) }

    /// The cube-space position of a cell's center; also right for cells just off the cube.
    ///
    /// - Parameter Cell: The cell.
    func CellPosition(_ Cell: CubeCell) -> SIMD3<Float> {
        (SIMD3<Float>(Cell) - (Size - .one) / 2) * Looks.Pitch
    }

    /// The cube also tumbles while Attract Mode spins it.
    override var Tumbles: Bool { super.Tumbles || (AttractActive && AttractSpin && !TurnLocked) }

    /// The corners the camera must keep in view.
    override var FrameCorners: [SIMD3<Float>] {
        let Half = HalfExtents
        guard let Model, Model.IsPlus else { return BoxCorners(Half) }
        // Only the boards, not the empty box around them.
        let Thin = Looks.Pitch / 2
        let Upright = BoxCorners([Half.x, Half.y, Thin]) + BoxCorners([Thin, Half.y, Half.z])
        return Model.HasLevelPlane ? Upright + BoxCorners([Half.x, Thin, Half.z]) : Upright
    }

    /// How far back the camera stands where the view's shape is not considered.
    override var FrameDistance: Float { Radius * 2.7 }

    /// The camera looks at the middle of the cube.
    override var FrameMiddle: SIMD3<Float> { Center }

    // MARK: Turning

    /// A drag turns the cube with the pointer, in screen space, whatever way it is turned: sideways about the world's vertical,
    /// up and down about the world's X axis. Yaw, tilt and roll are then read back from the turned cube.
    ///
    /// - Parameters:
    ///   - DeltaYaw: The pointer's sideways turn, in radians.
    ///   - DeltaTilt: The pointer's up and down turn, in radians.
    override func RotateBy(DeltaYaw: Float, DeltaTilt: Float) {
        if TurnLocked { return }
        let Turned = simd_quatf(angle: DeltaYaw, axis: [0, 1, 0]) * simd_quatf(angle: DeltaTilt, axis: [1, 0, 0]) * Rotation
        let M = simd_float3x3(simd_normalize(Turned))
        let SineTilt = -M.columns.2.y
        Tilt = asin(min(max(SineTilt, -1), 1))
        if abs(SineTilt) < 0.9999 {
            Yaw = atan2(M.columns.2.x, M.columns.2.z)
            Roll = atan2(M.columns.0.y, M.columns.1.y)
        } else {
            Yaw = atan2(SineTilt > 0 ? M.columns.1.x : -M.columns.1.x, M.columns.0.x)
            Roll = 0
        }
    }

    /// The face to bring to the camera: the one holding the most pieces; among equals, the one already nearest the camera.
    func BestFace() -> CubeModel.Face {
        guard let Model else { return .Front }
        let Sides = CubeModel.Face.allCases.filter { !(Model.IsPlus && ($0 == .Top || $0 == .Bottom)) }
        let Most = Sides.map { Model.PieceCountOnFace($0) }.max() ?? 0
        var Best = CubeModel.Face.Front
        var BestAlignment = -Float.infinity
        for Face in Sides where Model.PieceCountOnFace(Face) == Most {
            let Alignment = simd_dot(Rotation.act(Face.Normal), simd_normalize(Self.CameraDirection))
            if Alignment > BestAlignment {
                BestAlignment = Alignment
                Best = Face
            }
        }
        return Best
    }

    /// The yaw and tilt that show `Face`. A plus is turned a little further, so both of its boards can be seen.
    ///
    /// - Parameter Face: The face to show.
    private func ViewTurn(_ Face: CubeModel.Face) -> SIMD2<Float> {
        let Turn = Self.FaceTurns[Face.rawValue]
        guard let Model, Model.IsPlus else { return Turn }
        return Turn + (Model.HasLevelPlane ? Self.LevelPlaneTurn : Self.PlusTurn)
    }

    /// The way a piece leaves the board (board space): out of its face. In a plus, out of the flat side of its board that the
    /// camera sees, leaning out of an open end.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Cell: The cell the piece is leaving.
    private func OutAt(_ Model: CubeModel, _ Cell: CubeCell) -> SIMD3<Float> {
        guard Model.IsPlus else { return Model.OutwardAt(Cell) }
        let Toward = Rotation.inverse.act(Camera.Position - Center)
        var Out = Model.OutwardAt(Cell)
        if Model.HasLevelPlane && Cell.y == Model.MiddleY { Out.y += Toward.y < 0 ? -1 : 1 }
        if Cell.z == Model.MiddleZ { Out.z += Toward.z < 0 ? -1 : 1 }
        if Cell.x == Model.MiddleX { Out.x += Toward.x < 0 ? -1 : 1 }
        return simd_length(Out) > 0.01 ? simd_normalize(Out) : [0, 0, 1]
    }

    /// Turns the best face back to the camera.
    override func Recenter() {
        let Target = TurnLocked ? SIMD2<Float>(Self.LockedYaw, 0) : ViewTurn(BestFace())
        TurnTo(Yaw: Target.x, Tilt: Target.y)
    }

    /// Attract Mode's slow turning: each axis follows its own sweeps, added to whatever the cube is doing.
    ///
    /// - Parameter Delta: Seconds since the last step.
    private func SpinStep(_ Delta: Float) {
        if Sweeps.isEmpty {
            Sweeps = (0..<3).map { _ in AxisSweep.Random() }
        }
        var Turns = SIMD3<Float>.zero
        for Axis in 0..<3 {
            Turns[Axis] = Sweeps[Axis].Step(Delta)
            if Sweeps[Axis].IsDone { Sweeps[Axis] = .Random() }
        }
        Yaw = (Yaw + Turns.x).WrappedAngle
        Tilt = (Tilt + Turns.y).WrappedAngle
        Roll = (Roll + Turns.z).WrappedAngle
    }

    /// Advances the board, adding Attract Mode's slow spin.
    ///
    /// - Parameter Delta: Seconds since the last step.
    override func Tick(_ Delta: Float) {
        if AttractActive && AttractSpin && !AutoRotate && !TurnLocked && Model != nil {
            SpinStep(Delta)
        }
        super.Tick(Delta)
    }

    // MARK: Falling and refilling

    /// Gravity in the cube's own space: world-down, however the cube is turned right now.
    var Gravity: SIMD3<Float> {
        simd_normalize(Rotation.inverse.act([0, -1, 0]))
    }

    /// Smoke rises straight up.
    override var SmokeUp: SIMD3<Float> { [0, 1, 0] }

    /// The cube-space points a piece walks through. A new piece first falls along gravity from above the cube to the cell it is
    /// created in - higher for each later round - when that face looks up enough; otherwise it grows into place there.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Move: The move to animate.
    private func PathPoints(_ Model: CubeModel, _ Move: CubeModel.Move) -> [SIMD3<Float>] {
        var Points = Move.Path.map { CellPosition($0) }
        guard Move.Spawned, let Start = Move.Path.first else { return Points }
        let Up = -Gravity
        let FacesSky = Model.IsPlus ? Model.IsExposed(Start, Up: Up) : simd_dot(Up, Model.OutwardAt(Start)) >= Self.ArrivalMinUpward
        if !FacesSky { return Points }
        Points.insert(Points[0] + Up * (Self.ArrivalHeight + Float(Move.Depth)) * Looks.Pitch, at: 0)
        return Points
    }

    /// Refills empty cells along gravity and animates the pieces to their places.
    override func StartDrop() {
        guard let Model else { return }
        OriginBlockers = []
        let Moves = Model.Drop(Gravity: Gravity)
        if Moves.isEmpty {
            FinishDrop()
            return
        }
        // Every piece moves at the same speed - the longest path takes `FallDuration`.
        let Walks = Moves.map { PathPoints(Model, $0) }
        var Longest: Float = 0
        for Points in Walks {
            var Length: Float = 0
            for Index in Points.indices.dropFirst() {
                Length += simd_distance(Points[Index], Points[Index - 1])
            }
            Longest = max(Longest, Length)
        }
        let Speed = max(Longest, 1) / Self.FallDuration
        MovingIds.formUnion(Moves.map(\.Piece.Id))
        for (Move, Points) in zip(Moves, Walks) {
            guard let Start = Points.first else { continue }
            let Existing = PieceNodes[Move.Piece.Id]
            let Node = Existing ?? AddPieceNode(Move.Piece, At: Start)
            Walk(Node, Points: Points, Speed: Speed, IsNew: Existing == nil, MinimumTime: Self.GrowTime)
        }
        UpdateJoins()
        if PendingTweens == 0 {
            FinishDrop()
        }
    }

    // MARK: Shuffling

    /// Shuffles, or deals afresh, when no moves are left.
    override func Recover() {
        guard let Model else {
            Busy = false
            return
        }
        let Result = Model.Shuffle()
        if Result.Redealt {
            if RemovalEffect.RemovesInBursts {
                // Out of the face each piece is on.
                Smoke(PieceNodes.values.map { Node in
                    let Away = Rotation.act(Node.Position)
                    return (Node, simd_length(Away) > 0.01 ? simd_normalize(Away) : [0, 1, 0])
                })
            }
            PieceNodes = [:]
            BuildNodes()
            GrowDealtPieces()
            return
        }
        AnimateShuffle(Result.Moves.map {
            (Id: $0.Piece.Id, From: CellPosition($0.From), To: CellPosition($0.To), Lift: OutAt(Model, $0.From))
        })
    }

    // MARK: Joins

    /// Which of the six sides of the piece at `Cell` have a joined neighbor.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - Piece: The piece in the cell.
    ///   - Cell: The piece's cell.
    private func NeighborMask(_ Model: CubeModel, _ Piece: PieceData, _ Cell: CubeCell) -> Int {
        var Mask = 0
        for (Index, Offset) in CubeModel.Neighbors.enumerated() {
            if let Other = Model.GetPiece(Cell &+ Offset), Other.Kind == Piece.Kind, PieceNodes[Other.Id] != nil,
               !MovingIds.contains(Other.Id) {
                Mask |= 1 << Index
            }
        }
        return Mask
    }

    /// Updates which neighboring pieces are drawn joined.
    override func UpdateJoins() {
        guard let Model else { return }
        let Joined = Styles.CurrentShape.IsJoined
        for Cell in Model.SurfaceCells {
            guard let Piece = Model.GetPiece(Cell), let Node = PieceNodes[Piece.Id] else { continue }
            Node.JoinMask = Joined && !MovingIds.contains(Piece.Id) ? NeighborMask(Model, Piece, Cell) : 0
        }
    }

    // MARK: Collision and drawing

    /// The board-space box outside which nothing can touch the board.
    override var LocalReach: SIMD3<Float> { HalfExtents + SIMD3(repeating: 1) }

    /// Which cells hold a standing piece this frame, so the many collision tests need no dictionary lookups.
    private var SolidCells: [Bool] = []

    /// Records which cells hold a standing piece for this step's collision tests.
    override func PrepareCollision() {
        super.PrepareCollision()
        guard let Model else { return }
        var Fresh = Array(repeating: false, count: Model.Width * Model.Height * Model.Depth)
        for Cell in Model.SurfaceCells {
            if let Piece = Model.GetPiece(Cell), PieceNodes[Piece.Id] != nil, !MovingIds.contains(Piece.Id) {
                Fresh[Cell.x + Model.Width * (Cell.y + Model.Height * Cell.z)] = true
            }
        }
        if Fresh != SolidCells { BumpCollisionEpoch() }
        SolidCells = Fresh
    }

    /// Whether the cell at these indices holds a standing piece.
    ///
    /// - Parameters:
    ///   - Model: The rules of the board.
    ///   - X: The cell's X index.
    ///   - Y: The cell's Y index.
    ///   - Z: The cell's Z index.
    private func IsSolid(_ Model: CubeModel, _ X: Int, _ Y: Int, _ Z: Int) -> Bool {
        let Index = X + Model.Width * (Y + Model.Height * Z)
        return Index >= 0 && Index < SolidCells.count && SolidCells[Index]
    }


    /// The deepest overlap of a ball with the standing or moving pieces.
    ///
    /// - Parameters:
    ///   - Point: The ball's center, in board space.
    ///   - Radius: The ball's radius.
    override func LocalPenetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        guard let Model else { return nil }
        // The deepest overlap wins, so a point in the seam between pieces is pushed out the right way. (Plain numbers throughout:
        // this runs for every collision point of every flying piece, and vector conversions are slow in a debug build.)
        var Best: Contact?
        for Origin in OriginBlockers {
            Contact.Keep(&Best, Contact.Box(Point - Origin, Radius: Radius, Half: Looks.BlockSize / 2))
        }
        let Pitch = Looks.Pitch
        let Width = Float(Model.Width)
        let Height = Float(Model.Height)
        let Depth = Float(Model.Depth)
        let AtX = Point.x / Pitch + Width / 2
        let AtY = Point.y / Pitch + Height / 2
        let AtZ = Point.z / Pitch + Depth / 2
        let LowX = max(Int((AtX - Radius).rounded(.down)), 0)
        let HighX = min(Int((AtX + Radius).rounded(.down)), Model.Width - 1)
        let LowY = max(Int((AtY - Radius).rounded(.down)), 0)
        let HighY = min(Int((AtY + Radius).rounded(.down)), Model.Height - 1)
        let LowZ = max(Int((AtZ - Radius).rounded(.down)), 0)
        let HighZ = min(Int((AtZ + Radius).rounded(.down)), Model.Depth - 1)
        if LowX <= HighX && LowY <= HighY && LowZ <= HighZ {
            for X in LowX...HighX {
                for Y in LowY...HighY {
                    for Z in LowZ...HighZ where IsSolid(Model, X, Y, Z) {
                        let Offset = SIMD3(Point.x - (Float(X) - (Width - 1) / 2) * Pitch,
                                           Point.y - (Float(Y) - (Height - 1) / 2) * Pitch,
                                           Point.z - (Float(Z) - (Depth - 1) / 2) * Pitch)
                        Contact.Keep(&Best, PieceContact(Offset, Radius: Radius))
                    }
                }
            }
        }
        Contact.Keep(&Best, MovingContact(Point, Radius: Radius))
        return Best
    }

    /// Draws a veil sheet that covers the box however it is turned.
    ///
    /// - Parameters:
    ///   - Sheet: The veil to draw.
    ///   - List: The render list to add to.
    override func DrawVeil(_ Sheet: Veil, Into List: inout RenderList) {
        Sheet.Draw(Center: Matrix.Translation, Radius: Radius, Camera: Camera.Position, CameraUp: Camera.Up, Into: &List)
    }

    // MARK: - Taps, removal and Attract Mode

    /// How far outside a piece's middle a bolt's end sits.
    private static let BoltLift: Float = 0.6

    /// Where a world-space ray enters the cube's box: the point (cube space), how far along, and the axis of the face.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    private func BoxHit(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> (Point: SIMD3<Float>, Near: Float, Axis: Int, Ray: SIMD3<Float>)? {
        let Ray = LocalRay(Origin: Origin, Direction: Direction)
        let Half = HalfExtents
        var Near = -Float.infinity
        var Far = Float.infinity
        var NearAxis = -1
        for Axis in 0..<3 {
            if abs(Ray.Direction[Axis]) < 0.00001 {
                if abs(Ray.Origin[Axis]) > Half[Axis] { return nil }
                continue
            }
            let T1 = (-Half[Axis] - Ray.Origin[Axis]) / Ray.Direction[Axis]
            let T2 = (Half[Axis] - Ray.Origin[Axis]) / Ray.Direction[Axis]
            if min(T1, T2) > Near {
                Near = min(T1, T2)
                NearAxis = Axis
            }
            Far = min(Far, max(T1, T2))
        }
        guard NearAxis >= 0, Far >= 0, Near <= Far else { return nil }
        return (Ray.Origin + Ray.Direction * Near, Near, NearAxis, Ray.Direction)
    }

    /// The nearest standing piece a world-space ray passes through. A plus is mostly empty box, so each piece is tried.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    private func PieceHit(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> CubeCell? {
        guard let Model else { return nil }
        let Ray = LocalRay(Origin: Origin, Direction: Direction)
        var Best: CubeCell?
        var BestNear = Float.infinity
        for Cell in Model.SurfaceCells where Model.GetPiece(Cell) != nil {
            let Start = Ray.Origin - CellPosition(Cell)
            var Near = -Float.infinity
            var Far = Float.infinity
            for Axis in 0..<3 {
                let Half = Looks.Pitch / 2
                if abs(Ray.Direction[Axis]) < 0.00001 {
                    if abs(Start[Axis]) > Half { Far = -1 }
                    continue
                }
                let T1 = (-Half - Start[Axis]) / Ray.Direction[Axis]
                let T2 = (Half - Start[Axis]) / Ray.Direction[Axis]
                Near = max(Near, min(T1, T2))
                Far = min(Far, max(T1, T2))
            }
            if Near <= Far && Near >= 0 && Near < BestNear {
                Best = Cell
                BestNear = Near
            }
        }
        return Best
    }

    /// Whether a world-space ray meets the board.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    override func HitsBoard(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> Bool {
        if Model?.IsPlus == true { return PieceHit(Origin: Origin, Direction: Direction) != nil }
        return Model != nil && BoxHit(Origin: Origin, Direction: Direction) != nil
    }

    /// Removes the group under a tap, if it is large enough.
    ///
    /// - Parameters:
    ///   - Origin: The ray's start, in world space.
    ///   - Direction: The ray's direction, in world space.
    override func HandleTap(Origin: SIMD3<Float>, Direction: SIMD3<Float>) {
        if Model?.IsPlus == true {
            if let Cell = PieceHit(Origin: Origin, Direction: Direction) { TapCell(Cell) }
            return
        }
        guard !Busy, !InputLocked, let Model, let Hit = BoxHit(Origin: Origin, Direction: Direction), Hit.Near >= 0 else { return }
        let Counts = [Model.Width, Model.Height, Model.Depth]
        var Index = [0, 0, 0]
        for Axis in 0..<3 {
            let Raw = Int((Hit.Point[Axis] / Looks.Pitch + Float(Counts[Axis]) / 2).rounded(.down))
            Index[Axis] = min(max(Raw, 0), Counts[Axis] - 1)
        }
        Index[Hit.Axis] = Hit.Ray[Hit.Axis] > 0 ? 0 : Counts[Hit.Axis] - 1
        let Cell = CubeCell(Index[0], Index[1], Index[2])
        if Model.GetPiece(Cell) != nil {
            TapCell(Cell)
        }
    }

    /// Removes the group holding `Cell`, if it is large enough.
    ///
    /// - Parameter Cell: The tapped cell.
    func TapCell(_ Cell: CubeCell) {
        guard !Busy, !InputLocked, let Model else { return }
        let Group = Model.GroupAt(Cell)
        if Group.count < CubeModel.MinimumGroupSize { return }
        Busy = true
        let Removed = Model.Remove(Group)
        OnScoreChanged(Model.Score)
        if let First = Removed.first {
            OnGroupRemoved(First.Piece.Kind, Removed.count)
        }
        var Leaving: [(Node: PieceNode, Out: SIMD3<Float>)] = []
        for Entry in Removed {
            if let Node = PieceNodes.removeValue(forKey: Entry.Piece.Id) {
                Node.JoinMask = 0
                Leaving.append((Node, OutAt(Model, Entry.Cell)))
            }
        }
        UpdateJoins()
        CrackleThen(Leaving, DepthTest: true, Lift: Self.BoltLift) { [weak self] in
            self?.SendFlying(Leaving)
        }
    }

    /// A basis for a launch out of a face: its Z is the way out, its Y as near to the world's up as that allows.
    ///
    /// - Parameter Out: The way out of the board, in world space.
    private func LaunchBasis(_ Out: SIMD3<Float>) -> simd_float3x3 {
        let Z = simd_normalize(Out)
        let UpHint: SIMD3<Float> = abs(Z.y) < 0.9 ? [0, 1, 0] : [0, 0, -1]
        let X = simd_normalize(simd_cross(UpHint, Z))
        return simd_float3x3(columns: (X, simd_cross(Z, X), Z))
    }

    /// Sends removed pieces off the board with the chosen removal effect.
    ///
    /// - Parameter Leaving: The removed pieces, each with the way out of the board, in board space.
    private func SendFlying(_ Leaving: [(Node: PieceNode, Out: SIMD3<Float>)]) {
        let Turn = Rotation
        if RemovalEffect.RemovesInBursts {
            Smoke(Leaving.map { ($0.Node, simd_normalize(Turn.act($0.Out))) })
        } else {
            for Item in Leaving {
                // Out of the face the piece was on (between the faces, for an edge or corner).
                SendOff(Item.Node, Basis: LaunchBasis(Turn.act(Item.Out)))
            }
        }
        StartVacating()
    }

    /// Shatters every piece on the cube (a won level). The caller starts the next game.
    override func ExplodeAll() {
        guard let Model else { return }
        Busy = true
        var Entries: [(Kind: Int, Position: SIMD3<Float>)] = []
        for Cell in Model.SurfaceCells {
            guard let Piece = Model.GetPiece(Cell) else { continue }
            if let Node = PieceNodes.removeValue(forKey: Piece.Id) {
                Entries.append((Node.Kind, WorldPosition(Node)))
            }
            Model.SetPiece(Cell, nil)
        }
        Flyers.BlowApart(Entries, Effect: GameOverEffect)
    }

    /// Attract Mode's move: the playable group with the piece nearest the camera, among the pieces the camera can see. When no
    /// group is in view, any playable group.
    override func AttractStep() {
        guard !Busy, !InputLocked, let Model else { return }
        let Groups = Model.PlayableGroups()
        // The camera, in the board's own space.
        let Eye = Rotation.inverse.act(Camera.Position - Center)
        let Nearest = Groups.Nearest { Cell in
            let Toward = Eye - CellPosition(Cell)
            let Seen = CubeModel.Face.allCases.contains { Face in
                Model.OnFace(Cell, Face) && simd_dot(Face.Normal, Toward - Face.Normal * Looks.Pitch / 2) > 0
            }
            return Seen ? simd_length(Toward) : nil
        }
        if let First = (Nearest ?? Groups.randomElement())?.first {
            TapCell(First)
        }
    }
}
