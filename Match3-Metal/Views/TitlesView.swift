//
//  TitlesView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The level's name and the status line, centered at the top.
struct TitlesView: View {
    /// The level's name.
    let Level: String
    /// The status message.
    let Status: String

    /// The two lines of title text.
    var body: some View {
        VStack {
            Text(Level)
                .font(.title)
            Text(Status)
                .font(.largeTitle)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
        .allowsHitTesting(false)
    }
}
