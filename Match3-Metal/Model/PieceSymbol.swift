//
//  PieceSymbol.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

/// The mark that stands for a color group, for players who want more than color to go by. There is one for each palette entry, in
/// the palette's order; the raw values are used by the shader.
enum PieceSymbol: Int, CaseIterable {
    case Circle, Triangle, Square, Star, Cross, Ring, Bars, Diamond

    /// The system image that draws the same mark in the controls.
    var SystemImage: String {
        switch self {
        case .Circle: "circle.fill"
        case .Triangle: "triangle.fill"
        case .Square: "square.fill"
        case .Star: "star.fill"
        case .Cross: "plus"
        case .Ring: "circle"
        case .Bars: "equal"
        case .Diamond: "diamond.fill"
        }
    }

    /// The name read out for the mark.
    var Name: String {
        switch self {
        case .Circle: "circle"
        case .Triangle: "triangle"
        case .Square: "square"
        case .Star: "star"
        case .Cross: "cross"
        case .Ring: "ring"
        case .Bars: "bars"
        case .Diamond: "diamond"
        }
    }
}
