//
//  AquaButtonBody.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import SwiftUI

/// What `AquaButtonStyle` draws. It is a view of its own so that it can tell whether the button is disabled.
struct AquaButtonBody: View {
    /// The label and whether the button is being pressed.
    let Configuration: ButtonStyleConfiguration
    /// Which gel the button is made of.
    let Gel: AquaGel
    @Environment(\.isEnabled) private var IsEnabled
    /// Room around the lettering, growing with the text size.
    @ScaledMetric private var Across = 22.0
    @ScaledMetric private var Down = 9.0

    /// The label on its gel.
    var body: some View {
        Configuration.label
            .foregroundStyle(.black)
            // Aqua's lettering sits on a faint light edge.
            .shadow(color: .white.opacity(0.55), radius: 0, y: 1)
            .padding(.horizontal, Across)
            .padding(.vertical, Down)
            .background {
                Capsule()
                    .fill(LinearGradient(colors: Gel.Body, startPoint: .top, endPoint: .bottom))
                    // The reflection across the top.
                    .overlay {
                        AquaReflection()
                    }
                    .overlay {
                        Capsule()
                            .strokeBorder(Gel.Rim.opacity(0.85), lineWidth: 1.5)
                    }
                    .shadow(color: .black.opacity(0.45), radius: 3, y: 3)
            }
            .brightness(Configuration.isPressed ? -0.18 : 0)
            .opacity(IsEnabled ? 1 : 0.5)
            .contentShape(.capsule)
    }
}
