import simd

/// What the 2D board and the cube share: the pieces as drawn, how the board is turned, removal effects, shuffles, the veil and the
/// idle clock. `FlatBoard` and `CubeBoard` supply the rules of their own shapes.
///
/// The board sits at `Center` and turns about it.
class BoardScene: StaticCollider {
    static let FallDuration: Float = 0.35
    static let ShuffleDuration = 0.7
    /// How long lightning crackles across a group before its pieces fly out.
    static let LightningLead = 0.2
    /// How far toward the camera (or out from the cube) a shuffling piece arcs at the middle of its flight.
    static let ShuffleLift: Float = 2
    /// How far the board is turned about the vertical while the Malicious "turn and lock" setting is on.
    static let LockedYaw: Float = .pi / 4
    static let AutoTiltSwing: Float = 0.55
    static let AutoTiltRate: Float = 0.45

    let Styles: Looks
    let Flyers: FlyerSystem
    let Anim = Animator()

    // Events.
    var OnScoreChanged: (Int) -> Void = { _ in }
    /// A tap removed a group of `Size` pieces of color `Kind`.
    var OnGroupRemoved: (_ Kind: Int, _ Size: Int) -> Void = { _, _ in }
    /// Pieces were removed because their countdown reached 0; not a turn.
    var OnPiecesExpired: (_ Kind: Int, _ Size: Int) -> Void = { _, _ in }
    var OnBoardRebuilt: () -> Void = {}
    /// Attract Mode only: after a drop no group of three or more is left to remove.
    var OnNoPlayableGroups: () -> Void = {}

    // Settings.
    var RemovalSpeed: Float = 1 {
        didSet { Flyers.RemovalSpeed = RemovalSpeed }
    }
    var RemovalEffect: RemovalEffect = .FlyAway
    /// How the whole board is blown apart when a game ends.
    var GameOverEffect: GameOverEffect = .Explosion
    var LightningEnabled = true
    var BlockerZapsEnabled = true
    var AutoRotate = false
    var AttractActive = false
    var TurnLocked = false

    var Camera = CameraState()
    var Center = SIMD3<Float>.zero
    var Yaw: Float = 0
    var Tilt: Float = 0
    var Roll: Float = 0
    private var AutoClock: Float = 0

    /// True while "No More Moves, Reshuffling" is to be shown.
    var NoMovesNotice = false
    var Busy = false
    /// Set while the game is not being played (a level won or lost): taps, shuffles and Attract Mode moves do nothing.
    var InputLocked = false
    /// Counts new games, so something waiting (the lightning) can tell the board it was waiting on has gone.
    var GameNumber = 0

    var PieceNodes: [Int: PieceNode] = [:]
    /// Pieces taken off the model but still in place while lightning plays over them.
    var Waiting: [PieceNode] = []
    var MovingIds: Set<Int> = []
    private var JoinsQueued = false
    var WaitingForVacate = false
    private var VacateClock: Float = 0
    var PendingTweens = 0
    private var PendingShuffles = 0
    /// How many in-place removal effects (and flying Blockers) are still playing; a refill waits for them.
    var InPlaceActive = 0
    var Dying: [DyingPiece] = []
    var Bolts: [LightningEffect] = []
    /// Cells pieces were just removed from (board space), solid until the refill starts so nothing falls back through them.
    var OriginBlockers: [SIMD3<Float>] = []

    /// -1 for no veil.
    private(set) var VeilKind = -1
    private var Veils: [Veil] = []

    init(Styles: Looks) {
        self.Styles = Styles
        Flyers = FlyerSystem(Styles: Styles)
    }

    // MARK: Placement

    var Rotation: simd_quatf {
        simd_quatf(angle: Yaw, axis: [0, 1, 0]) * simd_quatf(angle: Tilt, axis: [1, 0, 0]) * simd_quatf(angle: Roll, axis: [0, 0, 1])
    }

    var Matrix: simd_float4x4 {
        simd_float4x4(Position: Center, Rotation: Rotation)
    }

    /// A world-space ray in the board's own space.
    func LocalRay(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> (Origin: SIMD3<Float>, Direction: SIMD3<Float>) {
        let Back = Rotation.inverse
        return (Back.act(Origin - Center), Back.act(Direction))
    }

    /// The middle of a piece, in world space.
    func WorldPosition(_ Node: PieceNode) -> SIMD3<Float> {
        Matrix.TransformPoint(Node.Position)
    }

    // MARK: Turning the board

    var AutoYawRate: Float { 0.3 }

    func RotateBy(DeltaYaw: Float, DeltaTilt: Float) {
        if TurnLocked { return }
        Yaw = (Yaw + DeltaYaw).WrappedAngle
        Tilt = (Tilt + DeltaTilt).WrappedAngle
    }

    /// Turns back to `TargetYaw`, `TargetTilt` and no roll, the short way round.
    func TurnTo(Yaw TargetYaw: Float, Tilt TargetTilt: Float) {
        Yaw = Yaw.WrappedAngle
        Tilt = Tilt.WrappedAngle
        Roll = Roll.WrappedAngle
        let Start = SIMD3<Float>(Yaw, Tilt, Roll)
        let Turn = SIMD3<Float>(Start.x.AngleDifference(to: TargetYaw), Start.y.AngleDifference(to: TargetTilt), Start.z.AngleDifference(to: 0))
        Anim.Run(0.5, Ease: .QuadInOut, Step: { [weak self] Progress in
            guard let self else { return }
            Yaw = Start.x + Turn.x * Progress
            Tilt = Start.y + Turn.y * Progress
            Roll = Start.z + Turn.z * Progress
        })
    }

    /// Turns the board back to face the camera.
    func Recenter() {
        TurnTo(Yaw: TurnLocked ? Self.LockedYaw : 0, Tilt: 0)
    }

    /// Malicious: turns the board to `LockedYaw` and keeps it there (or lets the player turn it again).
    func SetTurnLocked(_ On: Bool) {
        TurnLocked = On
        if On { Recenter() }
    }

    // MARK: Per frame

    func Tick(_ Delta: Float) {
        Anim.Tick(Double(Delta))
        if AutoRotate && !TurnLocked {
            AutoClock += Delta
            Yaw = (Yaw + AutoYawRate * Delta).WrappedAngle
            Tilt = sin(AutoClock * Self.AutoTiltRate) * Self.AutoTiltSwing
        }
        Flyers.Advance(Delta, Board: self)
        let Board = Matrix
        for Item in Dying {
            Item.Advance(Delta, Board: Board)
        }
        Dying.removeAll { $0.IsFinished }
        for Bolt in Bolts {
            Bolt.Advance(Delta)
        }
        Bolts.removeAll { $0.IsFinished }
        for Sheet in Veils {
            Sheet.Advance(Delta)
        }
        Veils.removeAll { $0.IsGone }
        // The refill waits until every removed piece has left its cell (or a timeout), on the pieces' own clock.
        if WaitingForVacate {
            VacateClock += Delta * RemovalSpeed
            if (Flyers.AllVacated && InPlaceActive == 0) || VacateClock > VacateLimit {
                WaitingForVacate = false
                StartDrop()
            }
        }
        if JoinsQueued {
            JoinsQueued = false
            UpdateJoins()
        }
    }

    /// How long the refill waits for the removed pieces to leave their cells: an Explode's shards are too small to hold it up.
    var VacateLimit: Float {
        RemovalEffect == .Explode ? FlyerSystem.ExplodeVacateTimeout : FlyerSystem.VacateTimeout
    }

    func StartVacating() {
        WaitingForVacate = true
        VacateClock = 0
    }

    // MARK: Games

    /// Forgets everything about the last game.
    func ResetScene() {
        Anim.Clear()
        Flyers.Reset()
        PieceNodes = [:]
        Waiting = []
        MovingIds = []
        Dying = []
        Bolts = []
        Veils = []
        OriginBlockers = []
        VeilKind = -1
        WaitingForVacate = false
        PendingTweens = 0
        PendingShuffles = 0
        InPlaceActive = 0
        NoMovesNotice = false
        JoinsQueued = false
        GameNumber += 1
    }

    func AddPieceNode(_ Piece: PieceData, At Position: SIMD3<Float>) -> PieceNode {
        let Node = PieceNode(Piece: Piece, Position: Position)
        PieceNodes[Piece.Id] = Node
        return Node
    }

    /// Brings the joins up to date once at the end of this frame, however many pieces landed in it.
    func RequestJoins() {
        JoinsQueued = true
    }

    /// Changes the shape of every piece on the board and of every piece dealt from now on.
    func SetBlockShape(_ Shape: BlockShape) {
        ClearHint()
        Styles.CurrentShape = Shape
        UpdateJoins()
    }

    // MARK: Moving pieces

    /// Walks a piece through `Points` at `Speed` (cells per second); a new one grows as it goes.
    func Walk(_ Node: PieceNode, Points: [SIMD3<Float>], Speed: Float, IsNew: Bool, MinimumTime: Float = 0) {
        var Lengths: [Float] = [0]
        for Index in Points.indices.dropFirst() {
            Lengths.append(Lengths[Index - 1] + simd_distance(Points[Index], Points[Index - 1]))
        }
        let Total = Lengths.last ?? 0
        let Duration = Total > 0 ? Total / Speed : MinimumTime
        let StartScale: Float = IsNew ? (Total > 0 ? 0.7 : 0.01) : 1
        Node.Scale = StartScale
        PendingTweens += 1
        Anim.Run(Double(Duration), Step: { Progress in
            if IsNew { Node.Scale = StartScale + (1 - StartScale) * Progress }
            guard Total > 0 else { return }
            let Along = Total * Progress
            var Index = 1
            while Index < Points.count - 1 && Lengths[Index] < Along {
                Index += 1
            }
            let Span = Lengths[Index] - Lengths[Index - 1]
            let Within = Span > 0 ? min(max((Along - Lengths[Index - 1]) / Span, 0), 1) : 1
            Node.Position = Points[Index - 1] + (Points[Index] - Points[Index - 1]) * Within
        }, Done: { [weak self] in
            self?.OnMoveFinished(Node.Id)
        })
    }

    private func OnMoveFinished(_ Id: Int) {
        MovingIds.remove(Id)
        RequestJoins()
        PendingTweens -= 1
        if PendingTweens <= 0 {
            PendingTweens = 0
            FinishDrop()
        }
    }

    func FinishDrop() {
        if HasPlayableGroup {
            Busy = false
            return
        }
        // In Attract Mode no group left to remove is the end of the game: the board stays busy until it is dealt again.
        if AttractActive {
            OnNoPlayableGroups()
            return
        }
        // "No More Moves, Reshuffling" shows for a second, then the shuffle happens.
        NoMovesNotice = true
        Anim.After(1) { [weak self] in
            self?.NoMovesNotice = false
            self?.Recover()
        }
    }

    /// The Shuffle button: moves the pieces already on the board to other cells.
    func ShuffleNow() {
        if Busy || InputLocked { return }
        Busy = true
        Recover()
    }

    /// Every piece flies to its new cell in an arc (toward `Lift`), turning once on the way and landing upright.
    func AnimateShuffle(_ Flights: [(Id: Int, From: SIMD3<Float>, To: SIMD3<Float>, Lift: SIMD3<Float>)]) {
        PendingShuffles = 0
        // Every shuffling piece lets go of its joins while it flies.
        MovingIds.formUnion(Flights.map(\.Id))
        UpdateJoins()
        for Flight in Flights {
            guard let Node = PieceNodes[Flight.Id] else { continue }
            let Axis = SIMD3<Float>.RandomDirection()
            PendingShuffles += 1
            Anim.Run(Self.ShuffleDuration, Ease: .SineInOut, Step: { Progress in
                Node.Position = simd_mix(Flight.From, Flight.To, .init(repeating: Progress))
                    + Flight.Lift * Self.ShuffleLift * sin(.pi * Progress)
                Node.Rotation = simd_quatf(angle: 2 * .pi * Progress, axis: Axis)
            }, Done: { [weak self] in
                Node.Rotation = .Identity
                self?.OnShuffleLanded()
            })
        }
        if PendingShuffles == 0 {
            MovingIds = []
            UpdateJoins()
            Busy = false
        }
    }

    private func OnShuffleLanded() {
        PendingShuffles -= 1
        if PendingShuffles <= 0 {
            PendingShuffles = 0
            MovingIds = []
            UpdateJoins()
            Busy = false
        }
    }

    /// Grows freshly dealt pieces into place.
    func GrowDealtPieces() {
        for Node in PieceNodes.values {
            Node.Scale = 0.01
            Anim.Run(0.4, Step: { Node.Scale = 0.01 + 0.99 * $0 })
        }
        MovingIds = []
        UpdateJoins()
        Anim.After(0.45) { [weak self] in self?.Busy = false }
    }

    // MARK: Removing pieces

    /// Lightning arcs across the pieces about to leave, while they are still in place, then `Then` runs. `Lift` moves each end of
    /// a bolt off its piece.
    func CrackleThen(_ Leaving: [(Node: PieceNode, Out: SIMD3<Float>)], DepthTest: Bool, Lift: Float, _ Then: @escaping () -> Void) {
        guard LightningEnabled, let First = Leaving.first else {
            Then()
            return
        }
        let Turn = Rotation
        let Points = Leaving.map { WorldPosition($0.Node) + Turn.act($0.Out) * Lift }
        let Tint = SIMD3<Float>(0.55, 0.75, 1).Mixed(Styles.Shown[First.Node.Kind], 0.3)
        if let Bolt = LightningEffect(Points: Points, Tint: Tint, DepthTest: DepthTest) {
            Bolts.append(Bolt)
        }
        Waiting = Leaving.map(\.Node)
        Anim.After(Self.LightningLead) { [weak self] in
            self?.Waiting = []
            Then()
        }
    }

    /// Sends off a removed piece with the chosen effect. `Basis` carries a Fly Away pop out of the face it was on.
    func SendOff(_ Node: PieceNode, Basis: simd_float3x3) {
        switch RemovalEffect {
        case .Disappear:
            break
        case .SpinShrink, .SpinVanish, .GlowingHot:
            // Plays where it stands.
            InPlaceActive += 1
            let Game = GameNumber
            Dying.append(DyingPiece(Node: Node, Effect: RemovalEffect) { [weak self] in
                guard let self, Game == GameNumber else { return }
                InPlaceActive = max(InPlaceActive - 1, 0)
            })
        case .Explode:
            Flyers.Explode(Kind: Node.Kind, From: WorldPosition(Node), Count: Int.random(in: FlyerSystem.ShardsPerPiece))
        case .MiniMe:
            // The piece bursts where it stands; its cell stays open.
            Flyers.MiniMe(Kind: Node.Kind, From: WorldPosition(Node), Count: Int.random(in: FlyerSystem.FragmentsPerPiece))
        case .FlyAway:
            Flyers.Launch(Kind: Node.Kind, From: WorldPosition(Node), Basis: Basis)
            OriginBlockers.append(Node.Position)
        case .Smoke:
            break
        }
    }

    /// A puff of smoke where each piece stood. `Out` is the way out of its face (world space).
    func Smoke(_ Pieces: [(Node: PieceNode, Out: SIMD3<Float>)]) {
        let Puffs = Pieces.map { (Position: WorldPosition($0.Node), Color: Styles.Shown[$0.Node.Kind], Out: $0.Out) }
        if let Burst = SmokeBurst(Pieces: Puffs, RemovalSpeed: RemovalSpeed, Up: SmokeUp) {
            Flyers.SmokeBursts.append(Burst)
        }
    }

    // MARK: The veil

    /// Malicious: lowers a colored filter in front of the pieces that blacks out every piece of color `Kind`.
    func VeilOn(_ Kind: Int) {
        VeilOff()
        VeilKind = Kind
        Veils.append(Veil(Hidden: Styles.Shown[Kind]))
    }

    func VeilOff() {
        VeilKind = -1
        for Sheet in Veils {
            Sheet.Lift()
        }
    }

    func DrawVeil(_ Sheet: Veil, Into List: inout RenderList) {}

    // MARK: Collision

    /// The board's turn undone and the pieces that are moving, worked out once a frame by `PrepareCollision`.
    private var BackRotation = simd_quatf.Identity
    private var MovingCenters: [SIMD3<Float>] = []

    /// How far from the board's middle, along its own axes, anything that could touch it can be.
    var LocalReach: SIMD3<Float> { .zero }

    private(set) var CollisionEpoch = 0
    private var LastTurn = SIMD4<Float>.zero
    private var LastCenter = SIMD3<Float>.zero

    func BumpCollisionEpoch() {
        CollisionEpoch += 1
    }


    func MovesNear(_ Point: SIMD3<Float>, Margin: Float) -> Bool {
        let Reach = Looks.BlockSize / 2 + Margin
        return MovingCenters.contains { Center in
            let Offset = simd_abs(Point - Center)
            return Offset.x <= Reach && Offset.y <= Reach && Offset.z <= Reach
        }
    }

    func PrepareCollision() {
        let Turn = Rotation
        if Turn.vector != LastTurn || Center != LastCenter {
            LastTurn = Turn.vector
            LastCenter = Center
            BumpCollisionEpoch()
        }
        BackRotation = Turn.inverse
        MovingCenters = MovingIds.compactMap { PieceNodes[$0]?.Position }
    }


    func MayReach(_ Point: SIMD3<Float>, Margin: Float) -> Bool {
        let Local = simd_abs(BackRotation.act(Point - Center))
        return simd_reduce_min(LocalReach + SIMD3(repeating: Margin) - Local) >= 0
    }


    func Penetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        let Local = BackRotation.act(Point - Center)
        guard let Hit = LocalPenetration(Local, Radius: Radius) else { return nil }
        return Contact(Normal: Rotation.act(Hit.Normal), Depth: Hit.Depth)
    }

    /// The overlap with a piece that is sliding or falling right now, where it is. Without this a piece moving into a cell closes over
    /// a fragment lying there, and the fragment is left sunk in the board.
    func MovingContact(_ Point: SIMD3<Float>, Radius: Float) -> Contact? {
        let Reach = Looks.BlockSize / 2 + Radius
        for Center in MovingCenters {
            let Offset = Point - Center
            if abs(Offset.x) > Reach || abs(Offset.y) > Reach || abs(Offset.z) > Reach { continue }
            if let Hit = PieceContact(Offset, Radius: Radius) { return Hit }
        }
        return nil
    }

    /// The overlap with one standing piece, by the current shape.
    func PieceContact(_ Offset: SIMD3<Float>, Radius: Float) -> Contact? {
        let Half = Looks.BlockSize / 2
        switch Styles.CurrentShape {
        case .Sphere, .JoinedSpheres, .Glow, .JoinedGlow:
            return Contact.Ball(Offset, Radius: Radius, Size: Half)
        default:
            return Contact.Box(Offset, Radius: Radius, Half: Half)
        }
    }

    // MARK: Drawing

    func Draw(Into List: inout RenderList) {
        let Board = Matrix
        for Node in PieceNodes.values {
            DrawNode(Node, Board: Board, Into: &List)
        }
        for Node in Waiting {
            DrawNode(Node, Board: Board, Into: &List)
        }
        for Item in Dying {
            Item.Draw(Styles: Styles, Board: Board, Into: &List)
        }
        Flyers.Draw(Into: &List)
        for Bolt in Bolts {
            Bolt.Draw(Camera: Camera.Position, Into: &List)
        }
        for Sheet in Veils {
            DrawVeil(Sheet, Into: &List)
        }
    }

    private func DrawNode(_ Node: PieceNode, Board: simd_float4x4, Into List: inout RenderList) {
        let Model = Board * Node.LocalMatrix
        Styles.Draw(Kind: Node.Kind, Model: Model, JoinMask: Node.JoinMask, BridgeBits: OwnedBridges,
                    HintTint: Node.Hinted ? Styles.Shown[Node.Kind] : nil, Into: &List)
        if Node.Count > 0 {
            List.Labels.append(LabelInstance(Position: Model.TransformPoint([0, 0, Looks.BlockSize / 2 + 0.05]), Text: "\(Node.Count)"))
        }
    }

    // MARK: Supplied by each kind of board

    var HasPlayableGroup: Bool { true }
    /// The join directions a piece draws the bridge for.
    var OwnedBridges: Int { 0 }
    /// The way smoke rises: against the way pieces fall.
    var SmokeUp: SIMD3<Float> { [0, 1, 0] }
    /// How far the camera should stand back to see the whole board, and where it should look.
    var FrameDistance: Float { 25 }
    var FrameMiddle: SIMD3<Float> { Center }

    func StartDrop() {}
    func Recover() {}
    func UpdateJoins() {}
    func ClearHint() {}
    func AttractStep() {}
    func ExplodeAll() {}
    func HandleTap(Origin: SIMD3<Float>, Direction: SIMD3<Float>) {}
    func HitsBoard(Origin: SIMD3<Float>, Direction: SIMD3<Float>) -> Bool { false }
    func LocalPenetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact? { nil }
}
