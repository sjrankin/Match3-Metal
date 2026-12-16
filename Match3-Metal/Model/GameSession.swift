//
//  GameSession.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// One game in progress: the play mode, the level, and the turns and time used so far. A turn is a tap that removes a group. The goal
/// is color removal. The clock starts at the first removal and waits while Settings is open.
final class GameSession {
    enum State {
        case Playing, Won, Lost
    }

    /// How this game is won or lost.
    private(set) var Mode = GameMode.Default
    /// The level being played.
    private(set) var Level = LevelDefinition()
    /// Whether the game is being played, won or lost.
    private(set) var Current = State.Playing
    /// Moves made.
    private(set) var Turns = 0
    /// Seconds on the clock.
    private(set) var Elapsed = 0.0
    /// Goal color -> pieces still to remove. `GoalOrder` is the goal colors in the level's order.
    private(set) var Remaining: [Int: Int] = [:]
    /// The goal colors, in the order they are shown.
    private(set) var GoalOrder: [Int] = []
    /// True once the goal has been reached (in Zen play goes on after it).
    private(set) var GoalMet = false
    /// On while Attract Mode is on: turns are counted, but nothing ends the game.
    var Unlimited = false
    /// On while the Settings window is open: the clock waits.
    var Paused = false
    /// Whether the clock is running yet.
    private(set) var ClockStarted = false
    /// Called when the game is won or lost.
    var OnStateChanged: (State) -> Void = { _ in }

    /// Starts a new game of `Level` in `Mode`.
    ///
    /// - Parameters:
    ///   - Mode: How the game is won or lost.
    ///   - Level: The level to play.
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
    ///
    /// - Parameters:
    ///   - Kind: The color group removed.
    ///   - Size: How many pieces were removed.
    func RecordRemoval(Kind: Int, Size: Int) {
        guard CanPlay else { return }
        ClockStarted = true
        Turns += 1
        Subtract(Kind, Size)
        if !Unlimited { CheckGoal(ByTap: true) }
    }

    /// Pieces removed by their own countdown count toward the goal, but are not a turn and do not start the clock.
    ///
    /// - Parameters:
    ///   - Kind: The color group that expired.
    ///   - Size: How many pieces expired.
    func RecordExpired(Kind: Int, Size: Int) {
        guard CanPlay else { return }
        Subtract(Kind, Size)
        if !Unlimited { CheckGoal(ByTap: false) }
    }

    /// Takes `Size` pieces off the goal for group `Kind`.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - Size: How many pieces to take off its goal.
    private func Subtract(_ Kind: Int, _ Size: Int) {
        if let Left = Remaining[Kind] { Remaining[Kind] = max(Left - Size, 0) }
    }

    /// Wins or loses the game if this move settles it.
    ///
    /// - Parameter ByTap: Whether the pieces were removed by the player's tap.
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

    /// Whether every goal has been reached.
    var AllDone: Bool { Remaining.values.allSatisfy { $0 <= 0 } }

    /// The goal colors that still need pieces removed, in the level's order.
    var WantedKinds: [Int] { GoalOrder.filter { (Remaining[$0] ?? 0) > 0 } }

    /// Ends the game with `Result`.
    ///
    /// - Parameter Result: The final state.
    private func Finish(_ Result: State) {
        Current = Result
        OnStateChanged(Result)
    }

    /// Moves left in Turn mode.
    var TurnsLeft: Int { max(Level.TurnCount - Turns, 0) }
    /// Seconds left in Timed mode.
    var TimeLeft: Double { max(Level.TimeCount - Elapsed, 0) }

    /// Runs the clock forward, and ends a Timed game when time is up.
    ///
    /// - Parameter Delta: Seconds since the last step.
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

    /// The number shown on the clock.
    var ClockText: String {
        switch Mode {
        case .Timed: "\(Int(TimeLeft.rounded(.up)))"
        case .Turn: "\(TurnsLeft)"
        case .Zen: ""
        }
    }

    /// The message for a finished game.
    var StatusText: String {
        switch Current {
        case .Won: "Goal reached!"
        case .Lost: Mode == .Timed ? "Out of time" : "Out of turns"
        case .Playing: GoalMet ? "Goal reached - keep playing" : ""
        }
    }
}
