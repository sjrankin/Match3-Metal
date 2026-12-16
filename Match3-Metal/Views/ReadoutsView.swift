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
            if !State.ClockTitle.isEmpty {
                Text(State.ClockTitle)
                Text(State.ClockText)
                    .font(.largeTitle)
                    .monospacedDigit()
            }
            ForEach(State.Goals) { Goal in
                ColorGoalBadge(Goal: Goal)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
        .allowsHitTesting(false)
    }
}
