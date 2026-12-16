//
//  SettingsOverlayView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The Settings window: a dimmed backdrop (a tap on it closes the window) with a centered panel of settings in groups.
struct SettingsOverlayView: View {
    /// The game being set up.
    let Controller: GameController

    /// The dimmed backdrop and the Settings form.
    var body: some View {
        ZStack {
            Button {
                Controller.SettingsOpen = false
            } label: {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Settings")

            VStack(spacing: 0) {
                HStack {
                    Text("Settings")
                        .font(.title)
                    Spacer()
                    Button("Done") {
                        Controller.SettingsOpen = false
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
                Form {
                    GameSettingsSection(Controller: Controller)
                    BoardSettingsSection(Controller: Controller)
                    PiecesSettingsSection(Controller: Controller)
                    SceneSettingsSection(Controller: Controller)
                    EffectsSettingsSection(Controller: Controller)
                    PerformanceSettingsSection(Controller: Controller)
                    MaliciousSettingsSection(Controller: Controller)
                    DifficultySettingsSection(Controller: Controller)
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            }
            .frame(maxWidth: 900, maxHeight: 900)
            .background(Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.98), in: .rect(cornerRadius: 20))
            .padding()
        }
    }
}
