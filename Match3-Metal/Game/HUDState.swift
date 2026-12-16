//
//  HUDState.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// What the controls over the board show right now.
struct HUDState: Equatable {
    /// The label over the clock.
    var ClockTitle = ""
    /// The clock or turn count.
    var ClockText = ""
    /// The status message.
    var Status = ""
    /// The level's name.
    var LevelName = ""
    /// The goals still being tracked.
    var Goals: [GoalStatus] = []
    /// Whether the clock and goals show.
    var ShowReadouts = false
    /// Whether the Play button shows.
    var ShowPlay = false
    /// Whether the Next Level button shows.
    var ShowNext = false
    /// Frames drawn a second.
    var Fps = 0
}
