//
//  BottomBarView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// Play, Next Level, or the "Replay?" question: near the bottom of the window, or at the side of a wide screen.
struct BottomBarView: View {
    /// The game being shown.
    let Controller: GameController
    /// Whether it is in the narrow column at the side, where longer words wrap and the question stacks.
    let AtSide: Bool
    /// Called with where the Play button goes, in the screen's coordinates.
    let Placed: (CGRect) -> Void

    /// The Play, Next Level and Replay controls, laid over an unseen Play button that keeps their place when none is showing.
    var body: some View {
        Button("Play", action: {})
            .hidden()
            .onGeometryChange(for: CGRect.self) { Proxy in
                Proxy.frame(in: .global)
            } action: { Frame in
                Placed(Frame)
            }
            .overlay(alignment: .bottom) {
                VStack {
                    if Controller.ReplayPromptVisible {
                        ReplayPromptView(Controller: Controller, Stacked: AtSide)
                    } else if Controller.HUD.ShowPlay {
                        Button("Play", action: Controller.Play)
                    } else if Controller.HUD.ShowNext {
                        Button("Next Level", action: Controller.NextLevel)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: !AtSide, vertical: true)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .font(.largeTitle)
    }
}
