//
//  ReplayPromptView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// "Replay?  Yes  No", shown after a level is failed.
struct ReplayPromptView: View {
    /// The game the answer goes to.
    let Controller: GameController

    /// The question with its Yes and No buttons.
    var body: some View {
        HStack {
            Text("Replay?")
                .foregroundStyle(.white)
            Button("Yes") {
                Controller.AnswerReplay(true)
            }
            Button("No") {
                Controller.AnswerReplay(false)
            }
            .tint(Color(white: 0.35))
        }
        .padding()
        .background(Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.92), in: .rect(cornerRadius: 16))
    }
}
