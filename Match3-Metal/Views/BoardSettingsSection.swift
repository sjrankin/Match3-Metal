//
//  BoardSettingsSection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

struct BoardSettingsSection: View {
    /// The game being set up.
    let Controller: GameController

    /// The board type, layout, size and color settings.
    var body: some View {
        @Bindable var Controller = Controller
        Section("Board") {
            Picker("Board Type", selection: Binding {
                Controller.Kind
            } set: {
                Controller.SwitchBoardType(To: $0)
            }) {
                ForEach(BoardType.allCases) { Kind in
                    Text(Kind.Name).tag(Kind)
                }
            }
            if !Controller.Is3D {
                Picker("Layout (2D board, gaps in the board)", selection: Binding {
                    Controller.Layout
                } set: {
                    Controller.SelectLayout($0)
                }) {
                    ForEach(BoardLayout.Names.enumerated(), id: \.offset) { Index, Name in
                        Text(Name).tag(Index)
                    }
                }
            }
            // An irregular layout brings its own width and height.
            if Controller.Is3D || Controller.Layout == 0 {
                SizeFieldRow(Title: "Width", Value: $Controller.FieldWidth, Range: GameController.SideRange)
                SizeFieldRow(Title: "Height", Value: $Controller.FieldHeight, Range: GameController.SideRange)
            }
            if Controller.Is3D {
                SizeFieldRow(Title: "Depth", Value: $Controller.FieldDepth, Range: GameController.SideRange)
            }
            SizeFieldRow(Title: "Colors", Value: $Controller.FieldColors, Range: GameController.ColorsRange)
            if !Controller.Is3D {
                SizeFieldRow(Title: "Blockers", Value: $Controller.FieldBlockers, Range: GameController.BlockersRange)
            }
            LabeledContent("Start a new game with these") {
                Button("New Game", action: Controller.NewGameFromSettings)
            }
        }
    }
}
