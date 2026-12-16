//
//  GoalStatus.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// One color of the goal and how many pieces of it are still to remove.
struct GoalStatus: Equatable, Identifiable {
    /// The color group.
    let Kind: Int
    /// How many of its pieces are still to be removed.
    let Remaining: Int

    /// Identifies the goal by its color group.
    var id: Int { Kind }
}
