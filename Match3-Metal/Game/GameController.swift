import Foundation
import Observation
import simd

/// Runs the game: the boards, the game in progress, the camera, the Settings values and the step taken every frame. The starting,
/// winning, Settings and input parts are in this class's extensions.
@MainActor @Observable
final class GameController {
    static let FrameRateLimits = [30, 60, 120, 0]
    static let RemovalSpeeds: ClosedRange<Float> = 0.25...3
    static let SideRange = 3...15
    static let ColorsRange = 3...8
    static let BlockersRange = 0...20
    static let AttractDelay: Float = 0.25
    static let LightPeriod: Float = 15
    static let VeilEvery: Float = 20
    static let VeilFor: Float = 10
    #if os(iOS)
    static let DefaultFrameRate = 60
    #else
    static let DefaultFrameRate = 0
    #endif

    // What the views show.
    var HUD = HUDState()
    var ReplayPromptVisible = false
    var SettingsOpen = false
    /// Set by the camera button; the next frame drawn is saved.
    @ObservationIgnored var ScreenshotWanted = false
    var Difficulty = DifficultyState()
    var LevelFilesNote = ""

    // Settings (saved). Changing one applies it at once: see `GameController+Settings`.
    var Is3D = false
    var PlayMode = GameMode.Default
    var LevelIndex = -1
    var Layout = 0
    var Shape = BlockShape.Cube { didSet { OnShapeChanged(oldValue) } }
    var Effect = RemovalEffect.FlyAway { didSet { OnEffectChanged() } }
    var EndEffect = GameOverEffect.Explosion { didSet { OnEndEffectChanged() } }
    var RemovalSpeed: Float = 1 { didSet { OnSpeedChanged() } }
    var Lightning = true { didSet { OnLightningChanged() } }
    var BlockerZaps = true { didSet { OnZapsChanged() } }
    var Specular = false { didSet { OnSpecularChanged() } }
    var Metallic = false { didSet { OnMetallicChanged() } }
    var Background = BackgroundKind.Gray { didSet { Store.SaveGameValue(Background.rawValue, .Background) } }
    var FrameRate = GameController.DefaultFrameRate { didSet { Store.SaveGameValue(FrameRate, .FrameRate) } }
    var AttractSpin = true { didSet { OnAttractSpinChanged() } }
    var AutoRotate = false { didSet { OnAutoRotateChanged() } }
    var Attract = false { didSet { OnAttractChanged(oldValue) } }
    var Malicious: Set<MaliciousSwitch> = []
    var OverrideShape = false
    var OverrideEffect = false

    // The size fields of the Settings window; they take effect with New Game.
    var FieldWidth = 11
    var FieldHeight = 11
    var FieldDepth = 11
    var FieldColors = 5
    var FieldBlockers = 0

    // The parts of the game, which the views do not watch.
    @ObservationIgnored let Store: UserDefaults
    @ObservationIgnored let Levels: LevelLibrary
    @ObservationIgnored let Styles = Looks()
    @ObservationIgnored let Board2D: FlatBoard
    @ObservationIgnored let Board3D: CubeBoard
    @ObservationIgnored let Session = GameSession()
    /// The controller's own waits and delays (the boards have theirs).
    @ObservationIgnored let Timers = Animator()
    @ObservationIgnored let Options: LaunchOptions
    @ObservationIgnored var Scene = SceneState()
    @ObservationIgnored var Camera = CameraState()
    @ObservationIgnored var CameraDistance: Float = 25
    @ObservationIgnored var Dimensions2D = SIMD2<Int>(11, 11)
    @ObservationIgnored var Dimensions3D = SIMD3<Int>(11, 11, 11)
    @ObservationIgnored var Colors = 5
    @ObservationIgnored var Blockers = 0
    /// Bumped by every new game, so a win or loss waiting to carry on knows its game is gone.
    @ObservationIgnored var SequenceId = 0
    /// The level the Play button starts.
    @ObservationIgnored var ResumeLevel = 0
    @ObservationIgnored var AttractGameOver = false
    /// True from a tap on Next Level until the next game starts.
    @ObservationIgnored var Advancing = false
    @ObservationIgnored var AttractClock: Float = 0
    @ObservationIgnored var LightAngle: Float = 0
    @ObservationIgnored var VeilClock: Float = 0
    @ObservationIgnored var VeilNext = GameController.VeilEvery
    @ObservationIgnored var VeilShown = false
    @ObservationIgnored var DifficultyTask: Task<Void, Never>?
    @ObservationIgnored var Gesture = GestureTracking()
    @ObservationIgnored private var LastTime: Double?
    @ObservationIgnored private var FrameCount = 0
    @ObservationIgnored private var FpsClock: Double = 0
    @ObservationIgnored private var Fps = 0
    @ObservationIgnored var Capture: CaptureScript?
    /// False while the controller is being set up, so switching Attract Mode on then does not start a game of its own.
    @ObservationIgnored var Started = false

    var Board: BoardScene { Is3D ? Board3D : Board2D }

    init(Store: UserDefaults = .standard, Options: LaunchOptions = LaunchOptions()) {
        self.Store = Store
        self.Options = Options
        Levels = LevelLibrary()
        Board2D = FlatBoard(Styles: Styles)
        Board3D = CubeBoard(Styles: Styles)
        LoadSettings()
        ConnectEvents()
        ApplyLaunchOptions()
        ShowBoardType()
        StartGame()
        Started = true
        Capture = CaptureScript(Options: Options)
    }

    private func LoadSettings() {
        PlayMode = GameMode(rawValue: Store.GameValue(.PlayMode, GameMode.Default.rawValue)) ?? .Default
        Dimensions2D = [Store.GameInt(.Width, 11, In: Self.SideRange), Store.GameInt(.Height, 11, In: Self.SideRange)]
        Colors = Store.GameInt(.Colors, 5, In: Self.ColorsRange)
        Blockers = Store.GameInt(.Blockers, 0, In: Self.BlockersRange)
        Layout = Store.GameInt(.BoardLayout, 0, In: 0...(BoardLayout.Names.count - 1))
        Dimensions3D = [Store.GameInt(.CubeWidth, 11, In: Self.SideRange), Store.GameInt(.CubeHeight, 11, In: Self.SideRange),
                        Store.GameInt(.CubeDepth, 11, In: Self.SideRange)]
        Background = BackgroundKind(rawValue: Store.GameValue(.Background, 0)) ?? .Gray
        Shape = BlockShape(rawValue: Store.GameValue(.BlockShape, 0)) ?? .Cube
        Effect = RemovalEffect(rawValue: Store.GameValue(.RemovalEffect, 0)) ?? .FlyAway
        EndEffect = GameOverEffect(rawValue: Store.GameValue(.GameOverEffect, 0)) ?? .Explosion
        RemovalSpeed = min(max(Float(Store.GameValue(.RemovalSpeed, 1.0)), Self.RemovalSpeeds.lowerBound), Self.RemovalSpeeds.upperBound)
        Lightning = Store.GameValue(.Lightning, true)
        BlockerZaps = Store.GameValue(.BlockerZaps, true)
        Specular = Store.GameValue(.Specular, false)
        Metallic = Store.GameValue(.Metallic, false)
        FrameRate = Store.GameValue(.FrameRate, Self.DefaultFrameRate)
        AttractSpin = Store.GameValue(.AttractSpin, true)
        Malicious = Set(MaliciousSwitch.allCases.filter { Store.bool(forKey: $0.Key) })

        // Assigning the settings above applied each one as it went; the looks start from them.
        Styles.CurrentShape = Shape
        Styles.RefreshColors()
    }

    private func ConnectEvents() {
        for Board in [Board2D, Board3D] as [BoardScene] {
            Board.OnBoardRebuilt = { [weak self] in self?.FrameCamera() }
            Board.OnNoPlayableGroups = { [weak self] in self?.OnNoPlayableGroups() }
            Board.OnGroupRemoved = { [weak self] Kind, Size in self?.Session.RecordRemoval(Kind: Kind, Size: Size) }
            Board.OnPiecesExpired = { [weak self] Kind, Size in self?.Session.RecordExpired(Kind: Kind, Size: Size) }
        }
        Session.OnStateChanged = { [weak self] State in self?.OnSessionState(State) }
        ShowLevelProblems()
    }

    /// The game starts in Attract Mode (on the 2D board) with a Play button; Play begins Level 1.
    private func ApplyLaunchOptions() {
        var SkipTitle = false
        LevelIndex = 0
        if Options.Has("cube") { Is3D = true }
        if let Number = Options.Number("level") {
            LevelIndex = min(max(Number - 1, -1), Levels.Count - 1)
            Is3D = LevelIndex < 0 && Is3D
            SkipTitle = true
        }
        if let Name = Options.Value("layout") {
            Layout = BoardLayout.Names.firstIndex(of: Name) ?? 0
        }
        if let Parts = Options.Value("dims")?.split(separator: "x").compactMap({ Int($0) }), Parts.count == 3 {
            Dimensions3D = SIMD3(Parts[0], Parts[1], Parts[2]).clamped(lowerBound: .init(repeating: 3), upperBound: .init(repeating: 15))
        }
        if Is3D || Levels.Count == 0 { LevelIndex = -1 }
        ResumeLevel = max(LevelIndex, 0)
        if !SkipTitle {
            LevelIndex = -1
            Attract = true
        }
        for Switch in Malicious {
            ApplyMalicious(Switch)
        }
    }

    // MARK: The camera

    /// Backs the camera off far enough to see the whole board, aimed at its middle.
    func FrameCamera() {
        CameraDistance = Board.FrameDistance
        PlaceCamera()
    }

    func PlaceCamera() {
        let Middle = Board.FrameMiddle
        Scene.Eye = Middle + [0, CameraDistance * 0.34, CameraDistance]
        Scene.Target = Middle
        let View = simd_float4x4.LookAt(Eye: Scene.Eye, Target: Middle)
        Camera = CameraState(
            Position: Scene.Eye,
            Right: [View.columns.0.x, View.columns.1.x, View.columns.2.x],
            Up: [View.columns.0.y, View.columns.1.y, View.columns.2.y],
            Toward: [View.columns.0.z, View.columns.1.z, View.columns.2.z])
    }

    // MARK: Per frame

    /// Moves the game on to time `Now` (seconds) and returns what there is to draw.
    func Step(_ Now: Double) -> RenderList {
        let Elapsed = Now - (LastTime ?? Now)
        LastTime = Now
        let Delta = Float(min(max(Elapsed, 0), 0.1))
        CountFrame(Elapsed)
        Board2D.InputLocked = !Session.CanPlay
        Board3D.InputLocked = Board2D.InputLocked
        Session.Paused = SettingsOpen || Difficulty.Visible
        Session.Unlimited = Attract
        Session.Advance(Double(Delta))
        MaliciousStep(Delta)
        let Playing = Board
        Playing.Camera = Camera
        Playing.AttractActive = Attract
        Board2D.UserDown = -Camera.Up
        Board2D.WantedKinds = Session.WantedKinds
        Timers.Tick(Double(Delta))
        Board.Camera = Camera
        Board.Tick(Delta)
        if Attract && !Board.Busy && Session.CanPlay && !Difficulty.Visible {
            AttractClock += Delta
            if AttractClock >= Self.AttractDelay {
                AttractClock = 0
                Board.AttractStep()
            }
        }
        UpdateHUD()
        Scene.Time += Delta
        Scene.Background = Background
        Scene.Specular = Specular
        Scene.Metallic = Metallic
        var List = RenderList()
        Board.Draw(Into: &List)
        return List
    }

    private func CountFrame(_ Elapsed: Double) {
        FrameCount += 1
        FpsClock += Elapsed
        if FpsClock >= 1 {
            Fps = Int((Double(FrameCount) / FpsClock).rounded())
            FrameCount = 0
            FpsClock = 0
        }
    }

    private func UpdateHUD() {
        var New = HUDState()
        New.ClockTitle = Session.ClockTitle
        New.ClockText = Session.ClockText
        New.Status = AttractGameOver ? "Game over" : (Board.NoMovesNotice ? "No More Moves, Reshuffling" : Session.StatusText)
        New.LevelName = LevelIndex >= 0 && !Is3D && LevelIndex < Levels.Count ? Levels.Levels[LevelIndex].Name : ""
        New.Goals = Session.GoalOrder.map { GoalStatus(Kind: $0, Remaining: Session.Remaining[$0] ?? 0) }
        // In Attract Mode (the title state) the game's goal and clock are hidden and the Play button is shown.
        let Uncovered = !SettingsOpen && !Difficulty.Visible
        New.ShowReadouts = !Attract
        New.ShowPlay = Attract && Uncovered
        New.ShowNext = Session.GoalMet && Session.CanPlay && !Advancing && !Attract && Uncovered
        New.Fps = Fps
        if New != HUD { HUD = New }
    }
}
