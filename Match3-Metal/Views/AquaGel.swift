//
//  AquaGel.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import SwiftUI

/// The colors of gel an Aqua button can be made of.
enum AquaGel {
    /// The blue of Aqua's default button.
    case Blue
    /// The colorless gel of the other buttons.
    case Clear

    /// The body's colors, from top to bottom.
    var Body: [Color] {
        switch self {
        case .Blue: [Color(red: 0.16, green: 0.40, blue: 0.82), Color(red: 0.36, green: 0.66, blue: 0.97), Color(red: 0.72, green: 0.93, blue: 1.0)]
        case .Clear: [Color(white: 0.66), Color(white: 0.86), Color(white: 0.99)]
        }
    }

    /// The color of the rim.
    var Rim: Color {
        switch self {
        case .Blue: Color(red: 0.07, green: 0.17, blue: 0.45)
        case .Clear: Color(white: 0.30)
        }
    }
}
