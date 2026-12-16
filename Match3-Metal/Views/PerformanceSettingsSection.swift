//
//  PerformanceSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct PerformanceSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The frame rate settings.
    var body: some View {
        @Bindable var Controller = Controller
        Section {
            Picker("Frame Rate Limit", selection: $Controller.FrameRate) {
                ForEach(GameController.FrameRateLimits, id: \.self) { Limit in
                    if Limit == 0 {
                        Text("No Limit").tag(Limit)
                    } else {
                        Text("\(Limit) per second").tag(Limit)
                    }
                }
            }
        } header: {
            Text("Performance")
        } footer: {
            Text("A lower limit keeps a phone or tablet cooler and saves battery.")
        }
    }
}
