//
//  CornerButtonsView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The gear that opens Settings, on a Mac the screenshot button under it, and in Attract Mode the tour button under those. All
/// wait while "Replay?" is being asked.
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
            if Controller.Attract {
                Button(Controller.Touring ? "End Tour" : "Tour the Board", systemImage: "airplane") {
                    Controller.ToggleTour()
                }
                #if os(macOS)
                .help(Controller.Touring ? "Put the camera back" : "Fly the camera around and into the board")
                #endif
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.Aqua(.Clear))
        .font(.title)
        .disabled(Controller.ReplayPromptVisible)
    }
}
