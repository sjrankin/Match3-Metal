//
//  DifficultyState.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// What the difficulty test's screen shows.
struct DifficultyState {
    /// Whether the difficulty overlay shows.
    var Visible = false
    /// Whether the test is still running.
    var Running = false
    /// The line saying what it is doing.
    var Status = ""
    /// Games played so far.
    var Done = 0
    /// Games to play in all.
    var Total = 1
    /// The results, one line for each level.
    var Lines: [String] = []
}
