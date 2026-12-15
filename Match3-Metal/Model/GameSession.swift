/// One game in progress: the play mode, the level, and the turns and time used so far. A turn is a tap that removes a group. The goal
/// is color removal. The clock starts at the first removal and waits while Settings is open.
final class GameSession {
    enum State {
        case Playing, Won, Lost
    }

    private(set) var Mode = GameMode.Default
    private(set) var Level = LevelDefinition()
    private(set) var Current = State.Playing
    private(set) var Turns = 0
    private(set) var Elapsed = 0.0
    /// Goal color -> pieces still to remove. `GoalOrder` is the goal colors in the level's order.
    private(set) var Remaining: [Int: Int] = [:]
    private(set) var GoalOrder: [Int] = []
    /// True once the goal has been reached (in Zen play goes on after it).
    private(set) var GoalMet = false
    /// On while Attract Mode is on: turns are counted, but nothing ends the game.
    var Unlimited = false
    /// On while the Settings window is open: the clock waits.
    var Paused = false
    private(set) var ClockStarted = false
    var OnStateChanged: (State) -> Void = { _ in }

    func Start(Mode: GameMode, Level: LevelDefinition) {
        self.Mode = Mode
        self.Level = Level
        Current = .Playing
        Turns = 0
        Elapsed = 0
        Remaining = [:]
        GoalOrder = []
        for Goal in Level.ColorGoals {
            if Remaining[Goal.Kind] == nil { GoalOrder.append(Goal.Kind) }
            Remaining[Goal.Kind, default: 0] += Goal.Count
        }
        GoalMet = false
        ClockStarted = false
        OnStateChanged(Current)
    }

    /// False once a Timed or Turn game is won or lost; Zen always plays.
    var CanPlay: Bool { Current == .Playing }

    /// A tap removed a group of `Size` pieces of color `Kind`.
    func RecordRemoval(Kind: Int, Size: Int) {
        guard CanPlay else { return }
        ClockStarted = true
        Turns += 1
        Subtract(Kind, Size)
        if !Unlimited { CheckGoal(ByTap: true) }
    }

    /// Pieces removed by their own countdown count toward the goal, but are not a turn and do not start the clock.
    func RecordExpired(Kind: Int, Size: Int) {
        guard CanPlay else { return }
        Subtract(Kind, Size)
        if !Unlimited { CheckGoal(ByTap: false) }
    }

    private func Subtract(_ Kind: Int, _ Size: Int) {
        if let Left = Remaining[Kind] { Remaining[Kind] = max(Left - Size, 0) }
    }

    private func CheckGoal(ByTap: Bool) {
        if AllDone {
            GoalMet = true
            if Mode != .Zen {
                Finish(.Won)
                return
            }
        }
        if ByTap && Mode == .Turn && Turns >= Level.TurnCount {
            Finish(.Lost)
        }
    }

    var AllDone: Bool { Remaining.values.allSatisfy { $0 <= 0 } }

    /// The goal colors that still need pieces removed, in the level's order.
    var WantedKinds: [Int] { GoalOrder.filter { (Remaining[$0] ?? 0) > 0 } }

    private func Finish(_ Result: State) {
        Current = Result
        OnStateChanged(Result)
    }

    var TurnsLeft: Int { max(Level.TurnCount - Turns, 0) }
    var TimeLeft: Double { max(Level.TimeCount - Elapsed, 0) }

    func Advance(_ Delta: Double) {
        guard ClockStarted, !Paused, CanPlay else { return }
        Elapsed += Delta
        if Mode == .Timed && Elapsed >= Level.TimeCount {
            Elapsed = Level.TimeCount
            Finish(.Lost)
        }
    }

    /// Time left in Timed, turns left in Turn, none (empty) in Zen.
    var ClockTitle: String {
        switch Mode {
        case .Timed: "Time"
        case .Turn: "Turns left"
        case .Zen: ""
        }
    }

    var ClockText: String {
        switch Mode {
        case .Timed: "\(Int(TimeLeft.rounded(.up)))"
        case .Turn: "\(TurnsLeft)"
        case .Zen: ""
        }
    }

    var StatusText: String {
        switch Current {
        case .Won: "Goal reached!"
        case .Lost: Mode == .Timed ? "Out of time" : "Out of turns"
        case .Playing: GoalMet ? "Goal reached - keep playing" : ""
        }
    }
}
