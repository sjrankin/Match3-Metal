//
//  ReadoutsView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The clock with the goal's color badges under it.
struct ReadoutsView: View {
    /// What to show.
    let State: HUDState

    /// The clock and goal badges.
    var body: some View {
        VStack(alignment: .leading) {
            // The shadow keeps the clock readable over the scene. The badges have their own outline, and a shadow would blur
            // the numbers and symbols inside them.
            if !State.ClockTitle.isEmpty {
                Group {
                    Text(State.ClockTitle)
                    Text(State.ClockText)
                        .font(.largeTitle)
                        .monospacedDigit()
                }
                .shadow(color: .black, radius: 2)
            }
            ForEach(State.Goals) { Goal in
                ColorGoalBadge(Goal: Goal)
            }
        }
        .foregroundStyle(.white)
        .allowsHitTesting(false)
    }
}
