/// A goal: remove `Count` pieces of color `Kind`.
struct ColorGoal: Equatable {
    let Kind: Int
    let Count: Int
}

/// Everything that defines a level. Which of `TurnCount` and `TimeCount` applies depends on the play mode; Zen ignores both.
final class LevelDefinition {
    static let MinDifficulty = 1
    static let MaxDifficulty = 10
    static let DefaultRedPieces = 45
    static let DefaultTurnCount = 17
    static let DefaultTimeCount = 45.0
    /// The color the default level's goal counts: red.
    static let RedKind = 0

    /// Where the level came from: its `Id` (unique), its name, and the level file it was read from ("" for the default).
    var Id = ""
    var Name = ""
    var Source = ""
    /// The piece shape and removal effect the level asks for, or nil. The player's Settings override these when asked to.
    var Shape: BlockShape?
    var Effect: RemovalEffect?

    /// 1 (easiest) to 10 (hardest).
    var Difficulty = MinDifficulty {
        didSet { Difficulty = min(max(Difficulty, Self.MinDifficulty), Self.MaxDifficulty) }
    }
    var Is3D = false
    /// Width, height, depth. Depth is 0 for a 2D board.
    var Dimensions = SIMD3<Int>(11, 11, 0)
    /// Pieces placed before play. Cells not listed are filled at random.
    var PresetPieces: [BoardModel.Preset] = []
    var PresetBlockers: [GridCell] = []
    /// Cells that are not part of the board. Empty for a rectangle.
    var PresetGaps: [GridCell] = []
    /// The level's own flow of pieces, or nil for the ordinary board.
    var Flow: FlowField?
    /// Set by the difficulty test: the mean number of turns a bot needed (0 = never measured), and the fraction of its trials that
    /// reached the goal within `TurnCount` (-1 = never measured).
    var MeanTurns = 0.0
    var WinRate = -1.0
    /// Turns allowed in Turn mode.
    var TurnCount = DefaultTurnCount
    /// Seconds allowed in Timed mode.
    var TimeCount = DefaultTimeCount
    /// How many colors the board is dealt; 0 means whatever Settings says.
    var ColorCount = 0
    var ColorGoals: [ColorGoal] = []

    /// The level used on the Settings board: remove 45 red pieces, in 17 turns or 45 seconds.
    static func Default(Is3D: Bool, Size: SIMD3<Int>) -> LevelDefinition {
        let Level = LevelDefinition()
        Level.Is3D = Is3D
        Level.Dimensions = Is3D ? Size : SIMD3(Size.x, Size.y, 0)
        Level.ColorGoals = [ColorGoal(Kind: RedKind, Count: DefaultRedPieces)]
        return Level
    }
}
