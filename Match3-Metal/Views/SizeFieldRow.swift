//
//  SizeFieldRow.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// A whole number with buttons to raise and lower it.
struct SizeFieldRow: View {
    /// The setting's name.
    let Title: String
    /// The number being edited.
    @Binding var Value: Int
    /// The values allowed.
    let Range: ClosedRange<Int>

    /// A labeled stepper.
    var body: some View {
        Stepper(value: $Value, in: Range) {
            LabeledContent(Title) {
                Text(Value, format: .number)
                    .monospacedDigit()
            }
        }
    }
}
