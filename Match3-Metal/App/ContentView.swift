//
//  ContentView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import SwiftUI

/// The board with the controls over it.
struct ContentView: View {
    @State private var Controller = GameController()

    /// The board, with the HUD and any overlay stacked over it.
    var body: some View {
        ZStack {
            BoardAreaView(Controller: Controller)
            HUDView(Controller: Controller)
            if Controller.SettingsOpen {
                SettingsOverlayView(Controller: Controller)
            }
            if Controller.Difficulty.Visible {
                DifficultyOverlayView(Controller: Controller)
            }
        }
        .preferredColorScheme(.dark)
    }
}
