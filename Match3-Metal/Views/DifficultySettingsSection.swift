//
//  DifficultySettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct DifficultySettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The buttons for testing difficulty and copying level files.
    var body: some View {
        Section {
            LabeledContent("Test every level 30 times") {
                Button("Start", action: Controller.StartDifficultyTest)
            }
        } header: {
            Text("Level Difficulty")
        } footer: {
            Text("A bot plays each level, always taking the largest group of a color the goal needs. Its mean turns are saved in the level table and set each level's difficulty (its turns against the turns the level allows).")
        }
    }
}
