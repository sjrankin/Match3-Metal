//
//  ColorGoalBadge.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// One color of the goal: a circle in that color with the number of pieces still to remove inside it, or a checkmark once there
/// are none left.
struct ColorGoalBadge: View {
    /// The goal shown.
    let Goal: GoalStatus
    @ScaledMetric(relativeTo: .largeTitle) private var FullDiameter = 72.0
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var VerticalSize
    #endif

    /// Smaller where the screen is short, so a column of badges fits.
    private var Diameter: Double {
        #if os(iOS)
        VerticalSize == .compact ? FullDiameter * 0.7 : FullDiameter
        #else
        FullDiameter
        #endif
    }

    /// A disc in the group's color with the count left.
    var body: some View {
        Circle()
            .fill(Color(Piece: Goal.Kind))
            .stroke(.black.opacity(0.55), lineWidth: 3)
            .frame(width: Diameter, height: Diameter)
            .overlay {
                if Goal.Remaining > 0 {
                    Text(Goal.Remaining, format: .number)
                        .font(.largeTitle)
                        .monospacedDigit()
                        .minimumScaleFactor(0.5)
                } else {
                    Image(systemName: "checkmark")
                        .font(.largeTitle)
                        .bold()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Color \(Goal.Kind + 1): \(Goal.Remaining) pieces to go")
    }
}
