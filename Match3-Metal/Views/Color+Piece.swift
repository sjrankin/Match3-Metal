//
//  Color+Piece.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

extension Color {
    /// The real color of a piece group. (The goal badges keep it even while the Malicious color switches are on.)
    ///
    /// - Parameter Kind: The color group.
    init(Piece Kind: Int) {
        let Value = Looks.Palette[Kind]
        self.init(red: Double(Value.x), green: Double(Value.y), blue: Double(Value.z))
    }
}
