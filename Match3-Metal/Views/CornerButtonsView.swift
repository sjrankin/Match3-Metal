//
//  CornerButtonsView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The gear that opens Settings, and on a Mac the screenshot button under it. Both wait while "Replay?" is being asked.
struct CornerButtonsView: View {
    /// The game the buttons act on.
    let Controller: GameController

    /// The column of buttons.
    var body: some View {
        VStack {
            Button("Settings", systemImage: "gearshape.fill") {
                Controller.SettingsOpen = true
            }
            #if os(macOS)
            Button("Save Screenshot", systemImage: "camera.fill") {
                Controller.ScreenshotWanted = true
            }
            .help("Save a screenshot to your Pictures folder")
            #endif
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderedProminent)
        .tint(Color(white: 0.15))
        .foregroundStyle(.white)
        .font(.title)
        .disabled(Controller.ReplayPromptVisible)
    }
}
