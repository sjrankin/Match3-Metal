//
//  PiecesSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct PiecesSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The piece shape and surface settings.
    var body: some View {
        @Bindable var Controller = Controller
        Section("Pieces") {
            Picker("Block Shape", selection: $Controller.Shape) {
                ForEach(BlockShape.allCases) { Shape in
                    Text(Shape.Name).tag(Shape)
                }
            }
            Toggle("Colorblind-friendly colors", isOn: $Controller.ColorblindColors)
            Toggle("Color symbols on pieces", isOn: $Controller.PieceSymbols)
            Toggle("Specular (glossy pieces)", isOn: $Controller.Specular)
            Toggle("Metallic (pieces look like polished metal)", isOn: $Controller.Metallic)
        }
    }
}
