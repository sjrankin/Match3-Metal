//
//  GameController+Settings.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation
import simd

/// What each Settings switch does, the Malicious switches and the level files.
extension GameController {
    private var Boards: [BoardScene] { [Board2D, Board3D] }

    /// Applies and saves a new piece shape.
    ///
    /// - Parameter Old: The shape used before.
    func OnShapeChanged(_ Old: BlockShape) {
        guard Old != Shape else { return }
        Board.SetBlockShape(Shape)
        Store.SaveGameValue(Shape.rawValue, .BlockShape)
    }

    /// Applies and saves a new removal effect.
    func OnEffectChanged() {
        for Item in Boards { Item.RemovalEffect = Effect }
        Store.SaveGameValue(Effect.rawValue, .RemovalEffect)
    }

    /// Applies and saves a new game over effect.
    func OnEndEffectChanged() {
        for Item in Boards { Item.GameOverEffect = EndEffect }
        Store.SaveGameValue(EndEffect.rawValue, .GameOverEffect)
    }

    /// Applies and saves a new removal speed.
    func OnSpeedChanged() {
        for Item in Boards { Item.RemovalSpeed = RemovalSpeed }
        Store.SaveGameValue(Double(RemovalSpeed), .RemovalSpeed)
    }

    /// Applies and saves the lightning setting.
    func OnLightningChanged() {
        for Item in Boards { Item.LightningEnabled = Lightning }
        Store.SaveGameValue(Lightning, .Lightning)
    }

    /// Applies and saves the Blocker zaps setting.
    func OnZapsChanged() {
        for Item in Boards { Item.BlockerZapsEnabled = BlockerZaps }
        Store.SaveGameValue(BlockerZaps, .BlockerZaps)
    }

    /// Applies and saves the shiny highlights setting.
    func OnSpecularChanged() {
        Styles.SpecularEnabled = Specular
        Store.SaveGameValue(Specular, .Specular)
    }

    /// Applies and saves the metallic setting.
    func OnMetallicChanged() {
        Styles.MetallicEnabled = Metallic
        Store.SaveGameValue(Metallic, .Metallic)
    }

    /// Applies and saves whether Attract Mode spins the cube.
    func OnAttractSpinChanged() {
        Board3D.AttractSpin = AttractSpin
        Store.SaveGameValue(AttractSpin, .AttractSpin)
    }

    /// Recolors the pieces from the chosen palette, and saves the choice.
    func OnColorblindColorsChanged() {
        Styles.Colorblind = ColorblindColors
        Styles.RefreshColors()
        Store.SaveGameValue(ColorblindColors, .ColorblindColors)
    }

    /// Turns the pieces' symbols on or off, and saves the choice.
    func OnPieceSymbolsChanged() {
        Styles.Symbols = PieceSymbols
        Store.SaveGameValue(PieceSymbols, .PieceSymbols)
    }

    /// Turns the idle hint on or off, taking away one already showing, and saves the choice.
    func OnHintsChanged() {
        Board2D.Hint.Enabled = Hints
        if !Hints { Board2D.Hint.Dismiss() }
        Store.SaveGameValue(Hints, .Hints)
    }

    /// Applies the Auto Rotate setting to both boards.
    func OnAutoRotateChanged() {
        for Item in Boards { Item.AutoRotate = AutoRotate }
    }

    /// Attract Mode plays the board the Settings window shows, not a level's: turning it on starts a new game with those values.
    ///
    /// - Parameter Old: Whether Attract Mode was on before.
    func OnAttractChanged(_ Old: Bool) {
        if Started && Old && !Attract {
            // Before anything moves: the board that comes next frames itself, and the camera eases over to it.
            BeginGlide()
            Touring ? StopTour() : PlaceCamera()
        }
        guard Started, Attract, !Old else { return }
        if LevelIndex >= 0 { ResumeLevel = LevelIndex }
        SetBoard()
    }

    /// Stops Auto Rotate and turns the board back to face the camera.
    func Recenter() {
        AutoRotate = false
        Board.Recenter()
    }

    /// Shuffles the pieces of the board being played.
    func Shuffle() {
        Board.ShuffleNow()
    }

    // MARK: Malicious

    /// Turns a Malicious switch on or off.
    ///
    /// - Parameters:
    ///   - Switch: The switch to change.
    ///   - On: Whether it is on.
    func SetMalicious(_ Switch: MaliciousSwitch, _ On: Bool) {
        if On {
            Malicious.insert(Switch)
        } else {
            Malicious.remove(Switch)
        }
        Store.set(On, forKey: Switch.Key)
        ApplyMalicious(Switch)
    }

    /// Puts a Malicious switch's current setting into effect.
    ///
    /// - Parameter Switch: The switch to apply.
    func ApplyMalicious(_ Switch: MaliciousSwitch) {
        let On = Malicious.contains(Switch)
        switch Switch {
        case .Light:
            Scene.DarkSides = On
            Scene.AmbientEnergy = On ? 0.02 : 0.55
            if !On {
                LightAngle = 0
                Scene.SunDirection = SceneState().SunDirection
            }
        case .Blockers:
            Board2D.BlockersMove = On
        case .Veil:
            if !On && VeilShown {
                HideVeil()
            }
            VeilClock = 0
            VeilNext = Self.VeilEvery
        case .Turn:
            Board2D.SetTurnLocked(On)
            Board3D.SetTurnLocked(On)
            if On { AutoRotate = false }
        case .Swap:
            Styles.Scrambled = On
            Styles.Reshuffle(Groups: ActiveGroups)
            Styles.RefreshColors()
        case .Fade:
            Styles.Faded = On
            Styles.RefreshColors()
        case .White:
            Styles.AllWhite = On
            Styles.RefreshColors()
        }
    }

    /// The veil comes down over every piece of one color: a color the goal still needs, if there is one, else any on the board.
    func ShowVeil() {
        var Kinds = Session.WantedKinds
        if Kinds.isEmpty {
            Kinds = Array(Set(Board.PieceNodes.values.map(\.Kind)))
        }
        guard let Kind = Kinds.randomElement() else { return }
        Board.VeilOn(Kind)
        VeilShown = true
    }

    /// Lifts the veil.
    func HideVeil() {
        Board.VeilOff()
        VeilShown = false
    }

    /// Once a frame: the spinning light and the veil's timing.
    ///
    /// - Parameter Delta: Seconds since the last step.
    func MaliciousStep(_ Delta: Float) {
        if Malicious.contains(.Light) {
            LightAngle = (LightAngle - 2 * .pi / Self.LightPeriod * Delta).truncatingRemainder(dividingBy: 2 * .pi)
            let Turn = simd_quatf(angle: LightAngle, axis: [0, 1, 0])
            Scene.SunDirection = Turn.act(SceneState().SunDirection)
        }
        if Malicious.contains(.Veil) && Session.CanPlay && !SettingsOpen && !Difficulty.Visible && !AttractGameOver {
            VeilClock += Delta
            if VeilClock >= VeilNext {
                if VeilShown {
                    HideVeil()
                } else {
                    ShowVeil()
                }
                VeilNext += VeilShown ? Self.VeilFor : Self.VeilEvery - Self.VeilFor
            }
        }
    }

    // MARK: Level files

    /// Reads the level files again.
    func ReloadLevels() {
        Levels.Reload()
        if LevelIndex >= Levels.Count { ClearLevel() }
        ShowLevelProblems()
    }

    /// How many levels were read and, if a file had problems, the first of them.
    func ShowLevelProblems() {
        var Note = "\(Levels.Count) levels from \(Levels.SourceName)"
        if let First = Levels.Problems.first {
            Note += "\n\(Levels.Problems.count) problem(s); first: \(First)"
        }
        LevelFilesNote = Note
    }

    /// Writes the built-in level files to the user's Levels folder, to be edited.
    func CopyLevels() {
        let Folder = Levels.ExportBuiltIn()
        LevelFilesNote = "Levels folder: \(Folder) (it is used instead of the built-in files once it has a PrimaryLevelIndex.json)"
    }
}
