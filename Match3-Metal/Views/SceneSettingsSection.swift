//
//  SceneSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct SceneSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The background setting.
    var body: some View {
        @Bindable var Controller = Controller
        Section("Scene") {
            Picker("Background", selection: $Controller.Background) {
                ForEach(BackgroundKind.allCases) { Kind in
                    Text(Kind.Name).tag(Kind)
                }
            }
        }
    }
}
