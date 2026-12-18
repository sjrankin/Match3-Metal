//
//  GameController+Games.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// Starting, playing and winning games.
extension GameController {
    /// How many groups (colors) the game being started has: the level's, else the Settings value.
    var ActiveGroups: Int {
        if LevelIndex >= 0 && !Is3D && LevelIndex < Levels.Count && Levels.Levels[LevelIndex].ColorCount > 0 {
            return Levels.Levels[LevelIndex].ColorCount
        }
        return Colors
    }

    /// Starts a new game on the board being played, with its own size.
    func StartGame() {
        SequenceId += 1
        // The last board's "Game over": the wait that would have taken it down gives up once a new game begins.
        AttractGameOver = false
        if Malicious.contains(.Swap) {
            // A new game, a new swap of the colors.
            Styles.Reshuffle(Groups: ActiveGroups)
            Styles.RefreshColors()
        }
        Advancing = false
        VeilShown = false
        VeilClock = 0
        VeilNext = Self.VeilEvery
        ReplayPromptVisible = false
        if LevelIndex >= 0 && !Is3D && LevelIndex < Levels.Count {
            let Level = Levels.Levels[LevelIndex]
            Session.Start(Mode: PlayMode, Level: Level)
            ApplyLevelLook(Level)
            Board2D.NewGame(Width: Level.Dimensions.x, Height: Level.Dimensions.y, Colors: Level.ColorCount,
                            Blockers: Level.PresetBlockers.count, PresetBlockers: Level.PresetBlockers, Gaps: Level.PresetGaps,
                            PresetPieces: Level.PresetPieces, Flow: Level.Flow)
            // The level says whether its board turns, whatever was going on before. The Malicious lock still holds it still.
            AutoRotate = Level.AutoRotate && !Malicious.contains(.Turn)
            if !AutoRotate { Board2D.Recenter() }
            return
        }
        ApplyLevelLook(nil)
        let Chosen = Layout > 0 ? BoardLayout.Named(BoardLayout.Names[Layout]) : nil
        let Size = Chosen?.Size ?? Dimensions2D
        Session.Start(Mode: PlayMode, Level: .Default(Is3D: Is3D, Size: Is3D ? Dimensions3D : SIMD3(Size.x, Size.y, 0)))
        if Is3D {
            Board3D.NewGame(Width: Dimensions3D.x, Height: Dimensions3D.y, Depth: Dimensions3D.z, Colors: Colors,
                            IsPlus: Kind == .Plus || Kind == .TriPlane, HasLevelPlane: Kind == .TriPlane)
        } else {
            Board2D.NewGame(Width: Size.x, Height: Size.y, Colors: Colors, Blockers: Blockers, Gaps: Chosen?.Gaps ?? [])
        }
    }

    /// The piece shape and removal effect a game is played with: the level's own, if it names one and the player has not turned
    /// on the override for it, else the player's choice. Nothing here is saved.
    ///
    /// - Parameter Level: The level being started, or nil.
    func ApplyLevelLook(_ Level: LevelDefinition?) {
        var Look = Shape
        if let Named = Level?.Shape, !OverrideShape { Look = Named }
        if Look != Styles.CurrentShape {
            Board.SetBlockShape(Look)
        }
        var Leaving = Effect
        if let Named = Level?.Effect, !OverrideEffect { Leaving = Named }
        Board2D.RemovalEffect = Leaving
        Board3D.RemovalEffect = Leaving
    }

    /// Switches between the kinds of board. The board left behind goes (with whatever was flying off it), and the new one
    /// starts a new game with its own size. The cube and the plus share their sizes.
    ///
    /// - Parameter NewKind: The kind of board wanted.
    func SwitchBoardType(To NewKind: BoardType) {
        if NewKind == Kind { return }
        Attract = false
        if NewKind != .Flat { ClearLevel() }
        Board.Flyers.Reset()
        Kind = NewKind
        Board.SetBlockShape(Styles.CurrentShape)
        Store.SaveGameValue(Kind.rawValue, .BoardType)
        ShowBoardType()
        StartGame()
    }

    /// Goes back to playing the board set up in Settings instead of a level.
    func ClearLevel() {
        LevelIndex = -1
    }

    /// Puts the sizes of the board being played in the Settings fields.
    func ShowBoardType() {
        FieldWidth = Is3D ? Dimensions3D.x : Dimensions2D.x
        FieldHeight = Is3D ? Dimensions3D.y : Dimensions2D.y
        FieldDepth = Dimensions3D.z
        FieldColors = Colors
        FieldBlockers = Blockers
    }

    /// Plays level `Index` (-1 is "no level": the Settings board). Levels are 2D, so this switches to the 2D board.
    ///
    /// - Parameter Index: The level's index, or -1 for the Settings board.
    func SelectLevel(_ Index: Int) {
        LevelIndex = Index
        Attract = false
        if LevelIndex >= 0 && Is3D {
            SwitchBoardType(To: .Flat)
        } else {
            StartGame()
        }
    }

    /// Changes the play mode and starts a new game.
    ///
    /// - Parameter Mode: The play mode wanted.
    func SelectPlayMode(_ Mode: GameMode) {
        PlayMode = Mode
        Store.SaveGameValue(Mode.rawValue, .PlayMode)
        Attract = false
        StartGame()
    }

    /// Settings > Board > Layout: the 2D board plays the layout (0 is the plain rectangle) in a new game.
    ///
    /// - Parameter Index: The layout's index, or 0 for the plain rectangle.
    func SelectLayout(_ Index: Int) {
        Layout = Index
        Store.SaveGameValue(Index, .BoardLayout)
        ClearLevel()
        ShowBoardType()
        StartGame()
    }

    /// New Game with the sizes in the Settings fields. A board set by hand is not a level.
    func SetBoard() {
        Colors = FieldColors
        Store.SaveGameValue(Colors, .Colors)
        ClearLevel()
        if Is3D {
            Dimensions3D = [FieldWidth, FieldHeight, FieldDepth]
            Store.SaveGameValue(FieldWidth, .CubeWidth)
            Store.SaveGameValue(FieldHeight, .CubeHeight)
            Store.SaveGameValue(FieldDepth, .CubeDepth)
        } else {
            Dimensions2D = [FieldWidth, FieldHeight]
            Blockers = FieldBlockers
            Store.SaveGameValue(FieldWidth, .Width)
            Store.SaveGameValue(FieldHeight, .Height)
            Store.SaveGameValue(Blockers, .Blockers)
        }
        StartGame()
    }

    /// The Set button of the Settings window.
    func NewGameFromSettings() {
        Attract = false
        SettingsOpen = false
        SetBoard()
    }

    /// The Play button: starts the level to resume. Auto Rotate goes off, unless that level asks for it.
    func Play() {
        Recenter()
        SelectLevel(Levels.Count > 0 ? min(ResumeLevel, Levels.Count - 1) : -1)
    }

    /// Reacts to a game being won or lost.
    ///
    /// - Parameter State: The session's new state.
    func OnSessionState(_ State: GameSession.State) {
        if State == .Won {
            WinSequence()
        } else if State == .Lost {
            ReplayPromptVisible = true
        }
    }

    /// "Replay? Yes" plays the same level again; "No" goes back to Attract Mode, which comes back to this level.
    ///
    /// - Parameter Yes: Whether the player chose to play again.
    func AnswerReplay(_ Yes: Bool) {
        ReplayPromptVisible = false
        if Yes {
            StartGame()
        } else {
            Attract = true
        }
    }

    /// Whether nothing is left flying. (Not `Busy`: that stays set on an exploded board, which is never played again.)
    private var ShardsSettled: Bool {
        Board.InPlaceActive == 0 && Board.Flyers.IsEmpty
    }

    /// Runs `Then` once `Ready` is true (or after 12 seconds), unless a new game began meanwhile.
    ///
    /// - Parameters:
    ///   - Id: The game the wait belongs to.
    ///   - Ready: Answers whether the board is ready.
    ///   - Then: What to do then.
    private func WaitForBoard(_ Id: Int, Ready: @escaping () -> Bool, Then: @escaping () -> Void) {
        Timers.Wait(Timeout: 12, Ready: Ready) { [weak self] in
            guard let self, Id == SequenceId else { return }
            Then()
        }
    }

    /// Shatters the board, then runs `Then` once the shards have settled.
    ///
    /// - Parameters:
    ///   - Id: The game the wait belongs to.
    ///   - Then: What to do after the explosion.
    private func ExplodeThen(_ Id: Int, _ Then: @escaping () -> Void) {
        Board.ExplodeAll()
        Timers.After(0.02) { [weak self] in
            guard let self, Id == SequenceId else { return }
            WaitForBoard(Id, Ready: { [weak self] in self?.ShardsSettled ?? true }, Then: Then)
        }
    }

    /// "Next Level" (Zen, once the goal is reached): ends the level the way a win does, then the next one starts.
    func NextLevel() {
        Advancing = true
        WinSequence()
    }

    /// A won level: once the last group's drop and refill are done, every piece explodes; when the shards have settled the next
    /// level starts (the last level is followed by the first).
    func WinSequence() {
        let Id = SequenceId
        WaitForBoard(Id, Ready: { [weak self] in self?.Board.Busy != true }) { [weak self] in
            self?.ExplodeThen(Id) { [weak self] in
                guard let self else { return }
                if LevelIndex >= 0 && !Is3D && Levels.Count > 0 {
                    LevelIndex = (LevelIndex + 1) % Levels.Count
                }
                StartGame()
            }
        }
    }

    /// Attract Mode's game is over as soon as no group can be removed. "Game over" shows, after 2 seconds every piece explodes,
    /// and when the shards have settled a new game fills the board.
    func OnNoPlayableGroups() {
        guard Attract else { return }
        let Id = SequenceId
        AttractGameOver = true
        Timers.After(2) { [weak self] in
            guard let self else { return }
            if Id != SequenceId || !Attract {
                AttractGameOver = false
                return
            }
            ExplodeThen(Id) { [weak self] in
                guard let self else { return }
                AttractGameOver = false
                if Attract { StartGame() }
            }
        }
    }
}
