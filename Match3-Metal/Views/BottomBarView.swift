//
//  BottomBarView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// Play, Next Level, or the "Replay?" question, near the bottom of the window.
struct BottomBarView: View {
    /// The game being shown.
    let Controller: GameController

    /// The Play, Next Level and Replay controls.
    var body: some View {
        VStack {
            if Controller.ReplayPromptVisible {
                ReplayPromptView(Controller: Controller)
            } else if Controller.HUD.ShowPlay {
                Button("Play", action: Controller.Play)
            } else if Controller.HUD.ShowNext {
                Button("Next Level", action: Controller.NextLevel)
            }
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.extraLarge)
        .font(.largeTitle)
    }
}
