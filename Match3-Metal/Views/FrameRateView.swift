//
//  FrameRateView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The frames drawn per second, on an opaque plate so it can be read over any background.
struct FrameRateView: View {
    /// Frames drawn a second.
    let Fps: Int

    /// The frame rate readout.
    var body: some View {
        Text("FPS \(Fps)")
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal)
            .background(Color(red: 0.1, green: 0.1, blue: 0.13), in: .rect(cornerRadius: 8))
            .allowsHitTesting(false)
    }
}
