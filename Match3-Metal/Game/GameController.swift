//
//  GameController.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation
import Observation
import simd

/// Runs the game: the boards, the game in progress, the camera, the Settings values and the step taken every frame. The starting,
/// winning, Settings and input parts are in this class's extensions.
@MainActor @Observable
final class GameController {
    /// The frame rate choices; 0 is no limit.
    static let FrameRateLimits = [30, 60, 120, 0]
    /// The range of the removal speed setting.
    static let RemovalSpeeds: ClosedRange<Float> = 0.25...3
    /// The allowed width and height of the flat board.
    static let SideRange = 3...15
    /// The allowed number of colors.
    static let ColorsRange = 3...8
    /// The allowed number of Blockers.
    static let BlockersRange = 0...20
    /// Seconds between Attract Mode's moves.
    static let AttractDelay: Float = 0.25
    /// Seconds the Malicious light takes to circle the board.
    static let LightPeriod: Float = 15
    /// Seconds between appearances of the Malicious veil.
    static let VeilEvery: Float = 20
    /// Seconds the veil stays.
    static let VeilFor: Float = 10
    #if os(iOS)
    /// The frame rate limit used until one is chosen.
    static let DefaultFrameRate = 60
    #else
    /// The frame rate limit used until one is chosen (none).
    static let DefaultFrameRate = 0
    #endif

    // What the views show.
    /// What the controls over the board show.
    var HUD = HUDState()
    /// Whether the Replay prompt shows.
    var ReplayPromptVisible = false
    /// Whether Settings is open.
    var SettingsOpen = false
    /// Set by the camera button; the next frame drawn is saved.
    @ObservationIgnored var ScreenshotWanted = false
    /// The state of the difficulty test.
    var Difficulty = DifficultyState()
    /// The message about where the level files were copied.
    var LevelFilesNote = ""

    // Settings (saved). Changing one applies it at once: see `GameController+Settings`.
    /// The kind of board being played.
    var Kind = BoardType.Flat
    /// Whether the board is one of those that stand in space (the cube or the plus).
    var Is3D: Bool { Kind != .Flat }
    /// How games are won and lost.
    var PlayMode = GameMode.Default
    /// The level being played, or -1 for the Settings board.
    var LevelIndex = -1
    /// The flat board's layout; 0 is the plain rectangle.
    var Layout = 0
    /// The chosen piece shape.
    var Shape = BlockShape.Cube { didSet { OnShapeChanged(oldValue) } }
    /// The chosen removal effect.
    var Effect = RemovalEffect.FlyAway { didSet { OnEffectChanged() } }
    /// The chosen game over effect.
    var EndEffect = GameOverEffect.Explosion { didSet { OnEndEffectChanged() } }
    /// A multiplier for how fast removed pieces leave.
    var RemovalSpeed: Float = 1 { didSet { OnSpeedChanged() } }
    /// Whether lightning crackles over removed groups.
    var Lightning = true { didSet { OnLightningChanged() } }
    /// Whether Blocker lights zap.
    var BlockerZaps = true { didSet { OnZapsChanged() } }
    /// Whether pieces have shiny highlights.
    var Specular = false { didSet { OnSpecularChanged() } }
    /// Whether pieces look metallic.
    var Metallic = false { didSet { OnMetallicChanged() } }
    /// What is drawn behind the board.
    var Background = BackgroundKind.Gray { didSet { Store.SaveGameValue(Background.rawValue, .Background) } }
    /// The frame rate limit; 0 is none.
    var FrameRate = GameController.DefaultFrameRate { didSet { Store.SaveGameValue(FrameRate, .FrameRate) } }
    /// Whether pieces and goal badges use colors that can be told apart with color blindness.
    var ColorblindColors = false { didSet { OnColorblindColorsChanged() } }
    /// Whether pieces and goal badges are marked with a symbol for each color.
    var PieceSymbols = false { didSet { OnPieceSymbolsChanged() } }
    /// Whether Attract Mode also spins the cube.
    var AttractSpin = true { didSet { OnAttractSpinChanged() } }
    /// Whether the board turns by itself.
    var AutoRotate = false { didSet { OnAutoRotateChanged() } }
    /// Whether a hint shows after the player has done nothing for a while.
    var Hints = true { didSet { OnHintsChanged() } }
    /// Whether the game is playing itself.
    var Attract = false { didSet { OnAttractChanged(oldValue) } }
    /// Whether the camera is flying its tour of the board (Attract Mode only).
    private(set) var Touring = false
    /// Seconds into the tour.
    @ObservationIgnored private var TourTime: Float = 0
    /// The camera on its way back after the demo or its tour, if it is.
    @ObservationIgnored private var Glide: CameraGlide?
    /// The Malicious switches that are on.
    var Malicious: Set<MaliciousSwitch> = []
    /// Whether the chosen shape wins over a level's own.
    var OverrideShape = false
    /// Whether the chosen removal effect wins over a level's own.
    var OverrideEffect = false

    // The size fields of the Settings window; they take effect with New Game.
    /// The width typed in Settings, not yet applied.
    var FieldWidth = 11
    /// The height typed in Settings, not yet applied.
    var FieldHeight = 11
    /// The depth typed in Settings, not yet applied.
    var FieldDepth = 11
    /// The number of colors typed in Settings, not yet applied.
    var FieldColors = 5
    /// The number of Blockers typed in Settings, not yet applied.
    var FieldBlockers = 0

    // The parts of the game, which the views do not watch.
    /// Where settings are saved.
    @ObservationIgnored let Store: UserDefaults
    /// The level files.
    @ObservationIgnored let Levels: LevelLibrary
    /// The shapes and colors shared by both boards.
    @ObservationIgnored let Styles = Looks()
    /// The flat board.
    @ObservationIgnored let Board2D: FlatBoard
    /// The cube and plus board.
    @ObservationIgnored let Board3D: CubeBoard
    /// The score, goals and clock of the game in play.
    @ObservationIgnored let Session = GameSession()
    /// The controller's own waits and delays (the boards have theirs).
    @ObservationIgnored let Timers = Animator()
    /// The launch arguments.
    @ObservationIgnored let Options: LaunchOptions
    /// The camera, light and background handed to the renderer.
    @ObservationIgnored var Scene = SceneState()
    /// The camera as the boards see it.
    @ObservationIgnored var Camera = CameraState()
    /// How far back the camera stands.
    @ObservationIgnored var CameraDistance: Float = 25
    /// Width over height of the board's view.
    @ObservationIgnored private var ViewAspect: Float = 1
    /// Where the controls are.
    @ObservationIgnored private var ControlLayout = HUDLayout()
    /// Whether the camera was last framed for a board that tumbles.
    @ObservationIgnored private var FramedTumbling = false
    /// The width and height of the flat board.
    @ObservationIgnored var Dimensions2D = SIMD2<Int>(11, 11)
    /// The width, height and depth of the cube and plus boards.
    @ObservationIgnored var Dimensions3D = SIMD3<Int>(11, 11, 11)
    /// The number of colors in play.
    @ObservationIgnored var Colors = 5
    /// The number of Blockers on the flat board.
    @ObservationIgnored var Blockers = 0
    /// Bumped by every new game, so a win or loss waiting to carry on knows its game is gone.
    @ObservationIgnored var SequenceId = 0
    /// The level the Play button starts.
    @ObservationIgnored var ResumeLevel = 0
    /// Whether Attract Mode's game has just ended.
    @ObservationIgnored var AttractGameOver = false
    /// True from a tap on Next Level until the next game starts.
    @ObservationIgnored var Advancing = false
    /// Seconds since Attract Mode's last move.
    @ObservationIgnored var AttractClock: Float = 0
    /// How far round the Malicious light has gone, in radians.
    @ObservationIgnored var LightAngle: Float = 0
    /// Seconds counted toward the veil's next change.
    @ObservationIgnored var VeilClock: Float = 0
    /// The time on that count at which the veil next changes.
    @ObservationIgnored var VeilNext = GameController.VeilEvery
    /// Whether the veil is down.
    @ObservationIgnored var VeilShown = false
    /// The running difficulty test.
    @ObservationIgnored var DifficultyTask: Task<Void, Never>?
    /// What is known about the press in progress.
    @ObservationIgnored var Gesture = GestureTracking()
    @ObservationIgnored private var LastTime: Double?
    @ObservationIgnored private var FrameCount = 0
    @ObservationIgnored private var FpsClock: Double = 0
    @ObservationIgnored private var Fps = 0
    /// The capture run, when launched with one.
    @ObservationIgnored var Capture: CaptureScript?
    /// False while the controller is being set up, so switching Attract Mode on then does not start a game of its own.
    @ObservationIgnored var Started = false

    /// The board being played.
    var Board: BoardScene { Is3D ? Board3D : Board2D }

    /// Sets up the game from the saved settings and launch arguments.
    ///
    /// - Parameters:
    ///   - Store: Where settings are saved.
    ///   - Options: The launch arguments.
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

    /// Reads the saved settings.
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
        ColorblindColors = Store.GameValue(.ColorblindColors, false)
        PieceSymbols = Store.GameValue(.PieceSymbols, false)
        Hints = Store.GameValue(.Hints, true)
        Specular = Store.GameValue(.Specular, false)
        Metallic = Store.GameValue(.Metallic, false)
        FrameRate = Store.GameValue(.FrameRate, Self.DefaultFrameRate)
        AttractSpin = Store.GameValue(.AttractSpin, true)
        Malicious = Set(MaliciousSwitch.allCases.filter { Store.bool(forKey: $0.Key) })

        // Assigning the settings above applied each one as it went; the looks start from them.
        Styles.CurrentShape = Shape
        Styles.RefreshColors()
    }

    /// Hooks the boards and the session up to the controller.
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
        if Options.Has("cube") { Kind = .Cube }
        if Options.Has("plus") { Kind = .Plus }
        if Options.Has("triplane") { Kind = .TriPlane }
        if let Number = Options.Number("level") {
            LevelIndex = min(max(Number - 1, -1), Levels.Count - 1)
            if LevelIndex >= 0 { Kind = .Flat }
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
        CameraDistance = FramedDistance
        PlaceCamera()
    }

    /// The view changed shape (a turned or unfolded phone): frames the board again, keeping however far the player had zoomed.
    ///
    /// - Parameter Size: The view's new size.
    func ViewResized(_ Size: CGSize) {
        guard Size.width > 0, Size.height > 0 else { return }
        let Aspect = Float(Size.width / Size.height)
        if abs(Aspect - ViewAspect) < 0.001 { return }
        Reframe { ViewAspect = Aspect }
    }

    /// The controls moved or changed size: frames the board clear of them.
    ///
    /// - Parameter New: Where the controls now are.
    func ControlsMoved(_ New: HUDLayout) {
        if New == ControlLayout { return }
        Reframe { ControlLayout = New }
    }

    /// Frames the board again after `Change`, keeping however far the player had zoomed.
    ///
    /// - Parameter Change: Changes something the framing depends on.
    private func Reframe(_ Change: () -> Void) {
        let Zoomed = CameraDistance / FramedDistance
        Change()
        CameraDistance = FramedDistance * Zoomed
        PlaceCamera()
    }

    /// On iOS the board fills as much of the screen as the controls leave, whatever its shape.
    private var FramedDistance: Float {
        #if os(iOS)
        let Points = Board.FramePoints
        if !Points.isEmpty {
            let Distances = ControlLayout.BoardShares.map {
                Scene.FittingDistance(Points: Points, Aspect: ViewAspect, WidthShare: $0.Width, HeightShare: $0.Height)
            }
            if let Nearest = Distances.min() { return Nearest }
        }
        #endif
        return Board.FrameDistance
    }

    /// Puts the camera at its distance, looking at the board.
    func PlaceCamera() {
        #if os(iOS)
        let Middle = Board.Center
        #else
        let Middle = Board.FrameMiddle
        #endif
        Scene.Eye = Middle + [0, CameraDistance * SceneState.CameraRise, CameraDistance]
        Scene.Target = Middle
        if Touring {
            let Flight = TourFlight(Middle: Middle, Distance: simd_distance(Scene.Eye, Middle),
                                    Elevation: atan(SceneState.CameraRise), Radius: Board.Radius)
            (Scene.Eye, Scene.Target) = Flight.View(At: TourTime)
        }
        if let Glide {
            (Scene.Eye, Scene.Target) = Glide.View(Toward: Scene.Eye, Scene.Target)
        }
        let View = simd_float4x4.LookAt(Eye: Scene.Eye, Target: Scene.Target)
        Camera = CameraState(
            Position: Scene.Eye,
            Right: [View.columns.0.x, View.columns.1.x, View.columns.2.x],
            Up: [View.columns.0.y, View.columns.1.y, View.columns.2.y],
            Toward: [View.columns.0.z, View.columns.1.z, View.columns.2.z])
    }

    /// Starts the camera's tour of the board, or ends it and puts the camera back.
    func ToggleTour() {
        if Touring {
            StopTour()
        } else if Attract {
            TourTime = 0
            Touring = true
        }
    }

    /// Ends the tour, if one is on, and puts the camera back where it frames the board.
    func StopTour() {
        guard Touring else { return }
        BeginGlide()
        Touring = false
        FrameCamera()
    }

    /// From here the camera eases to wherever it is placed next, instead of jumping there.
    func BeginGlide() {
        Glide = CameraGlide(FromEye: Scene.Eye, FromTarget: Scene.Target)
    }

    // MARK: Per frame

    /// Moves the game on to time `Now` (seconds) and returns what there is to draw.
    ///
    /// - Parameter Now: The current time, in seconds.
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
        // A board that starts or stops tumbling needs more room, or less.
        if Playing.Tumbles != FramedTumbling {
            Reframe { FramedTumbling = Playing.Tumbles }
        }
        Board2D.UserDown = -Camera.Up
        Board2D.WantedKinds = Session.WantedKinds
        Timers.Tick(Double(Delta))
        if Touring { TourTime += Delta }
        Glide?.Advance(Delta)
        if Touring || Glide != nil {
            PlaceCamera()
            if Glide?.IsDone == true { Glide = nil }
        }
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

    /// Updates the frames-per-second figure once a second.
    ///
    /// - Parameter Elapsed: Seconds since the last frame.
    private func CountFrame(_ Elapsed: Double) {
        FrameCount += 1
        FpsClock += Elapsed
        if FpsClock >= 1 {
            Fps = Int((Double(FrameCount) / FpsClock).rounded())
            FrameCount = 0
            FpsClock = 0
        }
    }

    /// Refreshes what the controls show.
    private func UpdateHUD() {
        var New = HUDState()
        New.ClockTitle = Session.ClockTitle
        New.ClockText = Session.ClockText
        New.Status = AttractGameOver ? "Game over" : (Board.NoMovesNotice ? "No More Moves, Reshuffling" : Session.StatusText)
        New.LevelName = LevelIndex >= 0 && !Is3D && LevelIndex < Levels.Count ? Levels.Levels[LevelIndex].Name : ""
        New.Goals = Session.GoalOrder.map { GoalStatus(Kind: $0, Remaining: Session.Remaining[$0] ?? 0, Colorblind: ColorblindColors,
                                                  Symbol: PieceSymbols ? PieceSymbol(rawValue: $0) : nil) }
        // In Attract Mode (the title state) the game's goal and clock are hidden and the Play button is shown.
        let Uncovered = !SettingsOpen && !Difficulty.Visible
        New.ShowReadouts = !Attract
        New.ShowPlay = Attract && Uncovered
        New.ShowNext = Session.GoalMet && Session.CanPlay && !Advancing && !Attract && Uncovered
        New.Fps = Fps
        if New != HUD { HUD = New }
    }
}
