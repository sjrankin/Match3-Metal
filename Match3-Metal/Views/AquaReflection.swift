//
//  AquaReflection.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import SwiftUI

/// The bright reflection on an Aqua button: a narrower, flatter pill in the upper half, fading downward.
struct AquaReflection: View {
    /// The reflection, sized to the button it lies on.
    var body: some View {
        Canvas { Context, Size in
            let Shine = CGRect(x: Size.height * 0.22, y: Size.height * 0.05,
                               width: max(Size.width - Size.height * 0.44, 0), height: Size.height * 0.45)
            Context.fill(Path(roundedRect: Shine, cornerRadius: Shine.height / 2),
                         with: .linearGradient(Gradient(colors: [.white.opacity(0.92), .white.opacity(0.12)]),
                                               startPoint: CGPoint(x: Shine.midX, y: Shine.minY),
                                               endPoint: CGPoint(x: Shine.midX, y: Shine.maxY)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
