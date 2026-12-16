//
//  GameController+Difficulty.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation

/// The difficulty test (Settings > Level Difficulty): plays every level with a simple bot and records how many turns it took.
extension GameController {
    private static let Trials = 30

    /// Plays every level many times with the bot and rates how hard each one is.
    func StartDifficultyTest() {
        guard !Difficulty.Running else { return }
        SettingsOpen = false
        Difficulty = DifficultyState(Visible: true, Running: true, Status: "Starting...", Done: 0,
                                     Total: max(Levels.Count * Self.Trials, 1))
        DifficultyTask = Task { [weak self] in
            await self?.RunDifficultyTest()
        }
    }

    /// The overlay's button: cancels a running test, or closes a finished one.
    func CloseDifficultyTest() {
        if Difficulty.Running {
            DifficultyTask?.cancel()
        } else {
            Difficulty.Visible = false
        }
    }

    /// One trial at a time, pausing between them so the screen can show the progress.
    private func RunDifficultyTest() async {
        for (Index, Level) in Levels.Levels.enumerated() {
            var Total = 0
            var Wins = 0
            for Trial in 1...Self.Trials {
                do {
                    try await Task.sleep(for: .milliseconds(1))
                } catch {
                    Difficulty.Running = false
                    Difficulty.Status = "Cancelled (finished levels were kept)."
                    return
                }
                let Turns = Level.PlayOnce()
                Total += Turns
                if Turns <= Level.TurnCount { Wins += 1 }
                let Mean = (Double(Total) / Double(Trial)).formatted(.number.precision(.fractionLength(1)))
                Difficulty.Status = "Level \(Index + 1) of \(Levels.Count) - trial \(Trial) of \(Self.Trials) - last game \(Turns) turns, mean so far \(Mean)"
                Difficulty.Done = Index * Self.Trials + Trial
            }
            let Mean = Double(Total) / Double(Self.Trials)
            let WinRate = Double(Wins) / Double(Self.Trials)
            Levels.Record(Index: Index, MeanTurns: Mean, WinRate: WinRate)
            let Shown = Mean.formatted(.number.precision(.fractionLength(1)))
            Difficulty.Lines.append("Level \(Index + 1)   mean \(Shown) turns of \(Level.TurnCount) allowed   won \(Int((WinRate * 100).rounded()))%   difficulty \(Level.Difficulty)")
        }
        Difficulty.Running = false
        Difficulty.Status = "Done - difficulties and mean turns saved."
    }
}
