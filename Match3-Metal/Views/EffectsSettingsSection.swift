//
//  EffectsSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct EffectsSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The removal, game over and lightning settings.
    var body: some View {
        @Bindable var Controller = Controller
        Section("Effects") {
            Picker("Removal Effect", selection: $Controller.Effect) {
                ForEach(RemovalEffect.allCases) { Effect in
                    Text(Effect.Name).tag(Effect)
                }
            }
            Picker("Game Over Effect", selection: $Controller.EndEffect) {
                ForEach(GameOverEffect.allCases) { Effect in
                    Text(Effect.Name).tag(Effect)
                }
            }
            Toggle("Lightning when a group clears", isOn: $Controller.Lightning)
            Toggle("Zaps on the Blockers", isOn: $Controller.BlockerZaps)
            LabeledContent("Removal Speed") {
                HStack {
                    Slider(value: $Controller.RemovalSpeed, in: GameController.RemovalSpeeds, step: 0.05) {
                        Text("Removal Speed")
                    }
                    .labelsHidden()
                    Text("\(Controller.RemovalSpeed, format: .number.precision(.fractionLength(2)))x")
                        .monospacedDigit()
                }
            }
        }
    }
}
