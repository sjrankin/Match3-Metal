import Foundation
import simd

/// What each Settings switch does, the Malicious switches and the level files.
extension GameController {
    private var Boards: [BoardScene] { [Board2D, Board3D] }

    func OnShapeChanged(_ Old: BlockShape) {
        guard Old != Shape else { return }
        Board.SetBlockShape(Shape)
        Store.SaveGameValue(Shape.rawValue, .BlockShape)
    }

    func OnEffectChanged() {
        for Item in Boards { Item.RemovalEffect = Effect }
        Store.SaveGameValue(Effect.rawValue, .RemovalEffect)
    }

    func OnEndEffectChanged() {
        for Item in Boards { Item.GameOverEffect = EndEffect }
        Store.SaveGameValue(EndEffect.rawValue, .GameOverEffect)
    }

    func OnSpeedChanged() {
        for Item in Boards { Item.RemovalSpeed = RemovalSpeed }
        Store.SaveGameValue(Double(RemovalSpeed), .RemovalSpeed)
    }

    func OnLightningChanged() {
        for Item in Boards { Item.LightningEnabled = Lightning }
        Store.SaveGameValue(Lightning, .Lightning)
    }

    func OnZapsChanged() {
        for Item in Boards { Item.BlockerZapsEnabled = BlockerZaps }
        Store.SaveGameValue(BlockerZaps, .BlockerZaps)
    }

    func OnSpecularChanged() {
        Styles.SpecularEnabled = Specular
        Store.SaveGameValue(Specular, .Specular)
    }

    func OnMetallicChanged() {
        Styles.MetallicEnabled = Metallic
        Store.SaveGameValue(Metallic, .Metallic)
    }

    func OnAttractSpinChanged() {
        Board3D.AttractSpin = AttractSpin
        Store.SaveGameValue(AttractSpin, .AttractSpin)
    }

    func OnAutoRotateChanged() {
        for Item in Boards { Item.AutoRotate = AutoRotate }
    }

    /// Attract Mode plays the board the Settings window shows, not a level's: turning it on starts a new game with those values.
    func OnAttractChanged(_ Old: Bool) {
        guard Started, Attract, !Old else { return }
        if LevelIndex >= 0 { ResumeLevel = LevelIndex }
        SetBoard()
    }

    func Recenter() {
        AutoRotate = false
        Board.Recenter()
    }

    func Shuffle() {
        Board.ShuffleNow()
    }

    // MARK: Malicious

    func SetMalicious(_ Switch: MaliciousSwitch, _ On: Bool) {
        if On {
            Malicious.insert(Switch)
        } else {
            Malicious.remove(Switch)
        }
        Store.set(On, forKey: Switch.Key)
        ApplyMalicious(Switch)
    }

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

    func HideVeil() {
        Board.VeilOff()
        VeilShown = false
    }

    /// Once a frame: the spinning light and the veil's timing.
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

    func CopyLevels() {
        let Folder = Levels.ExportBuiltIn()
        LevelFilesNote = "Levels folder: \(Folder) (it is used instead of the built-in files once it has a PrimaryLevelIndex.json)"
    }
}
