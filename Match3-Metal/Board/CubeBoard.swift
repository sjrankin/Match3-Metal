import simd

/// The 3D board: a `CubeModel` as pieces standing over the surface of a box, centered on the origin of its own space, X right,
/// Y up, Z toward the front. 
final class CubeBoard: BoardScene {
    /// A new piece falls in from this many cells above the cell it is created in, if that cell looks up at least this much.
    private static let ArrivalHeight: Float = 4
    private static let ArrivalMinUpward: Float = 0.2
    private static let GrowTime: Float = 0.3
    private static let CameraDirection = SIMD3<Float>(0, 0.3, 1)
    /// The yaw and tilt that turn each face to face the camera, in `CubeModel.Face` order.
    private static let FaceTurns: [SIMD2<Float>] = [[0, 0], [.pi, 0], [.pi / 2, 0], [-.pi / 2, 0], [0, .pi / 2], [0, -.pi / 2]]

    private(set) var Model: CubeModel?
    /// Whether Attract Mode also turns the cube slowly.
    var AttractSpin = true
    private var Sweeps: [AxisSweep] = []

    override var OwnedBridges: Int { 1 | 4 | 16 }
    override var HasPlayableGroup: Bool { Model?.HasPlayableGroup ?? false }

    // MARK: Game lifecycle

    func NewGame(Width: Int, Height: Int, Depth: Int, Colors: Int) {
        ResetScene()
        let Model = CubeModel(Width: Width, Height: Height, Depth: Depth, ColorCount: Colors)
        self.Model = Model
        Center = [0, Radius + 0.5, 0]
        let Face = BestFace()
        Yaw = Self.FaceTurns[Face.rawValue].x
        Tilt = Self.FaceTurns[Face.rawValue].y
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

    var HalfExtents: SIMD3<Float> { Size * Looks.Pitch / 2 }

    /// Half the cube's diagonal.
    var Radius: Float { simd_length(HalfExtents) }

    /// The cube-space position of a cell's center; also right for cells just off the cube.
    func CellPosition(_ Cell: CubeCell) -> SIMD3<Float> {
        (SIMD3<Float>(Cell) - (Size - .one) / 2) * Looks.Pitch
    }

    override var FrameDistance: Float { Radius * 2.7 }

    override var FrameMiddle: SIMD3<Float> { Center }

    // MARK: Turning

    /// A drag turns the cube with the pointer, in screen space, whatever way it is turned: sideways about the world's vertical,
    /// up and down about the world's X axis. Yaw, tilt and roll are then read back from the turned cube.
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
        let Most = CubeModel.Face.allCases.map { Model.PieceCountOnFace($0) }.max() ?? 0
        var Best = CubeModel.Face.Front
        var BestAlignment = -Float.infinity
        for Face in CubeModel.Face.allCases where Model.PieceCountOnFace(Face) == Most {
            let Alignment = simd_dot(Rotation.act(Face.Normal), simd_normalize(Self.CameraDirection))
            if Alignment > BestAlignment {
                BestAlignment = Alignment
                Best = Face
            }
        }
        return Best
    }

    override func Recenter() {
        let Target = TurnLocked ? SIMD2<Float>(Self.LockedYaw, 0) : Self.FaceTurns[BestFace().rawValue]
        TurnTo(Yaw: Target.x, Tilt: Target.y)
    }

    /// Attract Mode's slow turning: each axis follows its own sweeps, added to whatever the cube is doing.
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

    override var SmokeUp: SIMD3<Float> { [0, 1, 0] }

    /// The cube-space points a piece walks through. A new piece first falls along gravity from above the cube to the cell it is
    /// created in - higher for each later round - when that face looks up enough; otherwise it grows into place there.
    private func PathPoints(_ Model: CubeModel, _ Move: CubeModel.Move) -> [SIMD3<Float>] {
        var Points = Move.Path.map { CellPosition($0) }
        guard Move.Spawned, let Start = Move.Path.first else { return Points }
        let Up = -Gravity
        if simd_dot(Up, Model.OutwardAt(Start)) < Self.ArrivalMinUpward { return Points }
        Points.insert(Points[0] + Up * (Self.ArrivalHeight + Float(Move.Depth)) * Looks.Pitch, at: 0)
        return Points
    }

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

    override func Recover() {
        guard let Model else {
            Busy = false
            return
        }
        let Result = Model.Shuffle()
        if Result.Redealt {
            if RemovalEffect == .Smoke {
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
            (Id: $0.Piece.Id, From: CellPosition($0.From), To: CellPosition($0.To), Lift: Model.OutwardAt($0.From))
        })
    }

    // MARK: Joins

    /// Which of the six sides of the piece at `Cell` have a joined neighbor.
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

    override func UpdateJoins() {
        guard let Model else { return }
        let Joined = Styles.CurrentShape.IsJoined
        for Cell in Model.SurfaceCells {
            guard let Piece = Model.GetPiece(Cell), let Node = PieceNodes[Piece.Id] else { continue }
            Node.JoinMask = Joined && !MovingIds.contains(Piece.Id) ? NeighborMask(Model, Piece, Cell) : 0
        }
    }

    // MARK: Collision and drawing

    override var LocalReach: SIMD3<Float> { HalfExtents + SIMD3(repeating: 1) }

    /// Which cells hold a standing piece this frame, so the many collision tests need no dictionary lookups.
    private var SolidCells: [Bool] = []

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

    private func IsSolid(_ Model: CubeModel, _ X: Int, _ Y: Int, _ Z: Int) -> Bool {
        let Index = X + Model.Width * (Y + Model.Height * Z)
        return Index >= 0 && Index < SolidCells.count && SolidCells[Index]
    }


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

    override func DrawVeil(_ Sheet: Veil, Into List: inout RenderList) {
        Sheet.Draw(Cube: Matrix, HalfExtents: HalfExtents, Radius: Radius, Camera: Camera.Position, CameraUp: Camera.Up, Into: &List)
    }

    // MARK: - Taps, removal and Attract Mode

    /// How far outside a piece's middle a bolt's end sits.
    private static let BoltLift: Float = 0.6

    /// Where a world-space ray enters the cube's box: the point (cube space), how far along, and the axis of the face.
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

    override func HitsBoard(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> Bool {
        Model != nil && BoxHit(Origin: Origin, Direction: Direction) != nil
    }

    override func HandleTap(Origin: SIMD3<Float>, Direction: SIMD3<Float>) {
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
                Leaving.append((Node, Model.OutwardAt(Entry.Cell)))
            }
        }
        UpdateJoins()
        CrackleThen(Leaving, DepthTest: true, Lift: Self.BoltLift) { [weak self] in
            self?.SendFlying(Leaving)
        }
    }

    /// A basis for a launch out of a face: its Z is the way out, its Y as near to the world's up as that allows.
    private func LaunchBasis(_ Out: SIMD3<Float>) -> simd_float3x3 {
        let Z = simd_normalize(Out)
        let UpHint: SIMD3<Float> = abs(Z.y) < 0.9 ? [0, 1, 0] : [0, 0, -1]
        let X = simd_normalize(simd_cross(UpHint, Z))
        return simd_float3x3(columns: (X, simd_cross(Z, X), Z))
    }

    private func SendFlying(_ Leaving: [(Node: PieceNode, Out: SIMD3<Float>)]) {
        let Turn = Rotation
        if RemovalEffect == .Smoke {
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

    /// Attract Mode's move: a face chosen at random among those with a playable group touching them, then the largest such group
    /// on it (a random one among equals).
    override func AttractStep() {
        guard !Busy, !InputLocked, let Model else { return }
        let Groups = Model.PlayableGroups()
        let Faces = CubeModel.Face.allCases.filter { Face in
            Groups.contains { Group in Group.contains { Model.OnFace($0, Face) } }
        }
        guard let Face = Faces.randomElement() else { return }
        var Best: [[CubeCell]] = []
        var BestSize = 0
        for Group in Groups where Group.contains(where: { Model.OnFace($0, Face) }) {
            if Group.count > BestSize {
                Best = [Group]
                BestSize = Group.count
            } else if Group.count == BestSize {
                Best.append(Group)
            }
        }
        if let First = Best.randomElement()?.first {
            TapCell(First)
        }
    }
}
