//
//  DifficultyOverlayView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The screen shown while the difficulty test runs: the level and trial, a progress bar and a line for every level finished. It
/// covers the window, so nothing under it can be tapped. The button cancels the test, then closes it.
struct DifficultyOverlayView: View {
    /// The game running the test.
    let Controller: GameController

    /// The test's progress and results.
    var body: some View {
        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()
            VStack(alignment: .leading) {
                Text("Level Difficulty Test")
                    .font(.title)
                Text(Controller.Difficulty.Status)
                ProgressView(value: Double(Controller.Difficulty.Done), total: Double(Controller.Difficulty.Total))
                ScrollView {
                    Text(Controller.Difficulty.Lines.joined(separator: "\n"))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.bottom)
                Button(Controller.Difficulty.Running ? "Cancel" : "Close", action: Controller.CloseDifficultyTest)
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: 900, maxHeight: 640)
            .background(Color(red: 0.13, green: 0.14, blue: 0.17), in: .rect(cornerRadius: 20))
            .padding()
        }
    }
}
