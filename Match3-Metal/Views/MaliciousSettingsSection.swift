//
//  MaliciousSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// Switches that make the game harder for the player.
struct MaliciousSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// A toggle for each Malicious switch.
    var body: some View {
        Section("Malicious") {
            ForEach(MaliciousSwitch.allCases) { Switch in
                Toggle(Switch.Title, isOn: Binding {
                    Controller.Malicious.contains(Switch)
                } set: {
                    Controller.SetMalicious(Switch, $0)
                })
            }
        }
    }
}
