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
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - Colorblind: Whether the colorblind-friendly colors are in use.
    init(Piece Kind: Int, Colorblind: Bool) {
        let Value = Looks.Colors(Colorblind: Colorblind)[Kind]
        self.init(red: Double(Value.x), green: Double(Value.y), blue: Double(Value.z))
    }
}
