//
//  TitlesView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The level's name and the status line, centered at the top or in the side column.
struct TitlesView: View {
    /// The level's name.
    let Level: String
    /// The status message.
    let Status: String
    /// Whether it is in a narrow column, so uses smaller type.
    let Compact: Bool

    /// The two lines of title text.
    var body: some View {
        VStack(alignment: Compact ? .trailing : .center) {
            Text(Level)
                .font(Compact ? .title3 : .title)
            Text(Status)
                .font(Compact ? .headline : .largeTitle)
                .multilineTextAlignment(Compact ? .trailing : .center)
        }
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
        .allowsHitTesting(false)
    }
}
