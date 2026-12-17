//
//  GameSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct GameSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The play mode, level and Attract Mode settings.
    var body: some View {
        @Bindable var Controller = Controller
        Section("Game") {
            Picker("Play Mode (starts a new game)", selection: Binding {
                Controller.PlayMode
            } set: {
                Controller.SettingsOpen = false
                Controller.SelectPlayMode($0)
            }) {
                ForEach(GameMode.allCases) { Mode in
                    Text(Mode.Name).tag(Mode)
                }
            }
            Picker("Level (2D board, starts a new game)", selection: Binding {
                Controller.LevelIndex
            } set: {
                Controller.SettingsOpen = false
                Controller.SelectLevel($0)
            }) {
                Text("None (Board settings)").tag(-1)
                ForEach(Controller.Levels.Levels.enumerated(), id: \.offset) { Index, Level in
                    Text(Level.Name).tag(Index)
                }
            }
            Toggle("Use my Block Shape, not the level's", isOn: $Controller.OverrideShape)
            Toggle("Use my Removal Effect, not the level's", isOn: $Controller.OverrideEffect)
            LabeledContent("Read the level files again (after editing them)") {
                Button("Reload Levels", action: Controller.ReloadLevels)
            }
            LabeledContent("Copy the built-in level files to the Levels folder so they can be edited") {
                Button("Copy Levels", action: Controller.CopyLevels)
            }
            Text(Controller.LevelFilesNote)
                .font(.footnote)
                .textSelection(.enabled)
            LabeledContent("Shuffle the pieces") {
                Button("Shuffle") {
                    Controller.SettingsOpen = false
                    Controller.Shuffle()
                }
            }
            Toggle("Show a hint after \(Int(IdleHint.Delay)) seconds without a move", isOn: $Controller.Hints)
            Toggle("Attract Mode (plays itself)", isOn: $Controller.Attract)
            if Controller.Is3D {
                Toggle("Random rotation in Attract Mode (3D)", isOn: $Controller.AttractSpin)
            }
            Toggle("Auto Rotate the board", isOn: $Controller.AutoRotate)
                .disabled(Controller.Malicious.contains(.Turn))
            LabeledContent("Turn the board back to face you") {
                Button("Recenter") {
                    Controller.SettingsOpen = false
                    Controller.Recenter()
                }
            }
        }
    }
}
